import 'dart:math';

import '../../../shared/exceptions/api_exception.dart';
import '../../media/repositories/media_repository.dart';
import '../dto/playlists_query_dto.dart';
import '../models/playlist_record_model.dart';
import '../repositories/playlists_repository.dart';

/// Business logic for Cadence AI Playlists Hub (`GET/POST/DELETE /api/v1/playlists`).
class PlaylistsService {
  PlaylistsService(this._repository, {this.mediaRepository, Random? random})
    : _random = random ?? Random.secure();

  final PlaylistsRepository _repository;
  final MediaRepository? mediaRepository;
  final Random _random;

  /// Returns playlists accessible to the caller (user's own + public/curated
  /// playlists), category counts, featured highlight, and filtered/sorted items.
  ///
  /// Strictly read-only and never leaks another user's private playlists.
  Future<Map<String, Object?>> getPlaylistsHub({
    required PlaylistsHubQueryDto query,
    String? userId,
  }) async {
    final raw = await _repository.fetchAccessiblePlaylists(userId: userId);
    final isAuthenticated = userId != null && userId.isNotEmpty;

    // Defensive service-layer visibility & ownership boundary (SRS BR-001/002).
    final accessible = raw
        .where(
          (playlist) =>
              playlist.isPublic ||
              (isAuthenticated && playlist.ownerId == userId),
        )
        .toList(growable: false);

    final ownedCount = isAuthenticated
        ? accessible.where((p) => p.ownerId == userId).length
        : 0;
    final aiCount = accessible.where((p) => p.isAiGenerated).length;
    final curatedCount = accessible
        .where((p) => p.isPublic && (!isAuthenticated || p.ownerId != userId))
        .length;

    final featured = _selectFeaturedPlaylist(accessible, userId: userId);

    var filtered = accessible.where((playlist) {
      switch (query.filter) {
        case PlaylistsHubFilter.all:
          return true;
        case PlaylistsHubFilter.owned:
          return isAuthenticated && playlist.ownerId == userId;
        case PlaylistsHubFilter.ai:
          return playlist.isAiGenerated;
        case PlaylistsHubFilter.curated:
          return playlist.isPublic &&
              (!isAuthenticated || playlist.ownerId != userId);
      }
    }).toList();

    if (query.query.isNotEmpty) {
      final needle = query.query.toLowerCase();
      filtered = filtered.where((playlist) {
        final nameMatch = playlist.name.toLowerCase().contains(needle);
        final descMatch =
            playlist.description?.toLowerCase().contains(needle) ?? false;
        return nameMatch || descMatch;
      }).toList();
    }

    _sortPlaylists(filtered, query.sort);

    if (filtered.length > query.limit) {
      filtered = filtered.sublist(0, query.limit);
    }

    return <String, Object?>{
      'isAuthenticated': isAuthenticated,
      'activeFilter': query.filter.apiValue,
      'activeSort': query.sort.apiValue,
      'query': query.query,
      'counts': <String, int>{
        'all': accessible.length,
        'owned': ownedCount,
        'ai': aiCount,
        'curated': curatedCount,
      },
      'featured': featured?.toApiJson(currentUserId: userId),
      'playlists': filtered
          .map((playlist) => playlist.toApiJson(currentUserId: userId))
          .toList(growable: false),
    };
  }

  /// Creates a new playlist owned by the authenticated user (SRS FR-PL-01, FR-PL-03).
  Future<Map<String, Object?>> createPlaylist({
    required String userId,
    required CreatePlaylistDto dto,
  }) async {
    var resolvedArtworkUrl = dto.artworkUrl;
    final artworkMediaId = dto.artworkMediaId;
    if (artworkMediaId != null) {
      final mediaRepo = mediaRepository;
      if (mediaRepo != null) {
        final media = await mediaRepo.findMediaById(artworkMediaId);
        if (media == null) {
          throw const NotFoundException('Uploaded cover media was not found.');
        }
        if (media.ownerId != userId) {
          throw const ForbiddenException(
            'You can only attach cover media uploaded by your account.',
          );
        }
        resolvedArtworkUrl = media.streamUrl;
      } else {
        resolvedArtworkUrl ??= '/api/v1/media/$artworkMediaId/stream';
      }
    }

    var totalDurationSeconds = 0;
    if (dto.trackIds.isNotEmpty) {
      final resolvedTracks = await _repository.findTracksByIds(dto.trackIds);
      totalDurationSeconds = resolvedTracks.fold<int>(
        0,
        (sum, track) =>
            sum + (track.durationSeconds > 0 ? track.durationSeconds : 0),
      );
      if (resolvedArtworkUrl == null) {
        for (final track in resolvedTracks) {
          final art = track.artworkUrl?.trim();
          if (art != null && art.isNotEmpty) {
            resolvedArtworkUrl = art;
            break;
          }
        }
      }
    }

    final now = DateTime.now().toUtc();
    final record = PlaylistRecord(
      playlistId: _generatePlaylistId(),
      ownerId: userId,
      name: dto.name,
      description: dto.description,
      artworkUrl: resolvedArtworkUrl,
      artworkMediaId: artworkMediaId,
      visibility: dto.visibility,
      trackIds: dto.trackIds,
      totalDurationSeconds: totalDurationSeconds,
      isAiGenerated: dto.isAiGenerated,
      createdAt: now,
      updatedAt: now,
    );

    final created = await _repository.createPlaylist(record);
    return created.toApiJson(currentUserId: userId);
  }

  /// Retrieves a single playlist with its ordered catalogue tracks and per-track
  /// liked state (SRS FR-PL-01..03, BR-001, BR-002).
  ///
  /// Strictly enforces visibility & ownership boundaries:
  /// - Public playlists are readable by guests and all signed-in users.
  /// - Private playlists are readable ONLY by their owner (`401` for guests,
  ///   `403` for other signed-in users).
  Future<Map<String, Object?>> getPlaylistDetails({
    required String playlistId,
    String? userId,
  }) async {
    final normalizedId = playlistId.trim();
    if (normalizedId.isEmpty) {
      throw const BadRequestException('playlistId is required.');
    }

    final playlist = await _repository.findPlaylistById(normalizedId);
    if (playlist == null) {
      throw const NotFoundException('Playlist not found.');
    }

    final isAuthenticated = userId != null && userId.isNotEmpty;
    final isOwner = isAuthenticated && playlist.ownerId == userId;
    if (!playlist.isPublic && !isOwner) {
      if (!isAuthenticated) {
        throw const UnauthorizedException(
          'Sign in to view this private playlist.',
        );
      }
      throw const ForbiddenException(
        'You do not have permission to view this private playlist.',
      );
    }

    return _buildDetailsPayload(playlist: playlist, userId: userId);
  }

  /// Updates playlist metadata and/or track order for the playlist owner
  /// (SRS FR-PL-01, FR-PL-02, FR-PL-03, BR-002).
  Future<Map<String, Object?>> updatePlaylist({
    required String userId,
    required String playlistId,
    required UpdatePlaylistDto dto,
  }) async {
    final existing = await _requireOwnedPlaylist(
      userId: userId,
      playlistId: playlistId,
    );

    var resolvedArtworkUrl = dto.hasArtworkUrl
        ? dto.artworkUrl
        : existing.artworkUrl;
    var resolvedArtworkMediaId = dto.hasArtworkUrl
        ? null
        : existing.artworkMediaId;

    final incomingMediaId = dto.artworkMediaId;
    if (incomingMediaId != null) {
      final mediaRepo = mediaRepository;
      if (mediaRepo != null) {
        final media = await mediaRepo.findMediaById(incomingMediaId);
        if (media == null) {
          throw const NotFoundException('Uploaded cover media was not found.');
        }
        if (media.ownerId != userId) {
          throw const ForbiddenException(
            'You can only attach cover media uploaded by your account.',
          );
        }
        resolvedArtworkUrl = media.streamUrl;
      } else {
        resolvedArtworkUrl = '/api/v1/media/$incomingMediaId/stream';
      }
      resolvedArtworkMediaId = incomingMediaId;
    }

    final updatedTrackIds = dto.trackIds ?? existing.trackIds;
    var totalDuration = existing.totalDurationSeconds;
    if (dto.trackIds != null) {
      final resolvedTracks = await _repository.findTracksByIds(updatedTrackIds);
      totalDuration = resolvedTracks.fold<int>(
        0,
        (sum, track) => sum + track.durationSeconds,
      );
    }

    final updated = PlaylistRecord(
      playlistId: existing.playlistId,
      ownerId: existing.ownerId,
      name: dto.name ?? existing.name,
      description: dto.hasDescription ? dto.description : existing.description,
      artworkUrl: resolvedArtworkUrl,
      artworkMediaId: resolvedArtworkMediaId,
      visibility: dto.visibility ?? existing.visibility,
      trackIds: updatedTrackIds,
      totalDurationSeconds: totalDuration,
      isAiGenerated: existing.isAiGenerated,
      createdAt: existing.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );

    final saved = await _repository.updatePlaylist(updated);
    return _buildDetailsPayload(playlist: saved, userId: userId);
  }

  /// Adds a canonical catalogue track to an owned playlist (SRS FR-PL-02, BR-002).
  Future<Map<String, Object?>> addTrackToPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  }) async {
    final normalizedTrackId = trackId.trim();
    if (normalizedTrackId.isEmpty) {
      throw const BadRequestException('trackId is required.');
    }

    final existing = await _requireOwnedPlaylist(
      userId: userId,
      playlistId: playlistId,
    );

    final track = await _repository.findTrackById(normalizedTrackId);
    if (track == null) {
      throw const NotFoundException('Track not found in catalogue.');
    }

    if (existing.trackIds.contains(normalizedTrackId)) {
      return _buildDetailsPayload(playlist: existing, userId: userId);
    }

    final nextTrackIds = <String>[...existing.trackIds, normalizedTrackId];
    final resolvedTracks = await _repository.findTracksByIds(nextTrackIds);
    final totalDuration = resolvedTracks.fold<int>(
      0,
      (sum, item) => sum + item.durationSeconds,
    );

    final updated = PlaylistRecord(
      playlistId: existing.playlistId,
      ownerId: existing.ownerId,
      name: existing.name,
      description: existing.description,
      artworkUrl: existing.artworkUrl,
      artworkMediaId: existing.artworkMediaId,
      visibility: existing.visibility,
      trackIds: nextTrackIds,
      totalDurationSeconds: totalDuration,
      isAiGenerated: existing.isAiGenerated,
      createdAt: existing.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );

    final saved = await _repository.updatePlaylist(updated);
    return _buildDetailsPayload(playlist: saved, userId: userId);
  }

  /// Removes a track from an owned playlist (SRS FR-PL-02, BR-002).
  Future<Map<String, Object?>> removeTrackFromPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  }) async {
    final normalizedTrackId = trackId.trim();
    if (normalizedTrackId.isEmpty) {
      throw const BadRequestException('trackId is required.');
    }

    final existing = await _requireOwnedPlaylist(
      userId: userId,
      playlistId: playlistId,
    );

    if (!existing.trackIds.contains(normalizedTrackId)) {
      return _buildDetailsPayload(playlist: existing, userId: userId);
    }

    final nextTrackIds = existing.trackIds
        .where((id) => id != normalizedTrackId)
        .toList(growable: false);
    final resolvedTracks = await _repository.findTracksByIds(nextTrackIds);
    final totalDuration = resolvedTracks.fold<int>(
      0,
      (sum, item) => sum + item.durationSeconds,
    );

    final updated = PlaylistRecord(
      playlistId: existing.playlistId,
      ownerId: existing.ownerId,
      name: existing.name,
      description: existing.description,
      artworkUrl: existing.artworkUrl,
      artworkMediaId: existing.artworkMediaId,
      visibility: existing.visibility,
      trackIds: nextTrackIds,
      totalDurationSeconds: totalDuration,
      isAiGenerated: existing.isAiGenerated,
      createdAt: existing.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );

    final saved = await _repository.updatePlaylist(updated);
    return _buildDetailsPayload(playlist: saved, userId: userId);
  }

  /// Deletes a playlist if and only if it belongs to [userId] (SRS FR-PL-01, BR-002).
  Future<Map<String, Object?>> deletePlaylist({
    required String userId,
    required String playlistId,
  }) async {
    final existing = await _requireOwnedPlaylist(
      userId: userId,
      playlistId: playlistId,
    );

    await _repository.deletePlaylist(
      playlistId: existing.playlistId,
      ownerId: userId,
    );
    return <String, Object?>{
      'deleted': true,
      'playlistId': existing.playlistId,
    };
  }

  Future<PlaylistRecord> _requireOwnedPlaylist({
    required String userId,
    required String playlistId,
  }) async {
    final normalizedId = playlistId.trim();
    if (normalizedId.isEmpty) {
      throw const BadRequestException('playlistId is required.');
    }
    final existing = await _repository.findPlaylistById(normalizedId);
    if (existing == null) {
      throw const NotFoundException('Playlist not found.');
    }
    if (existing.ownerId != userId) {
      throw const ForbiddenException(
        'Only the playlist owner can modify this playlist.',
      );
    }
    return existing;
  }

  Future<Map<String, Object?>> _buildDetailsPayload({
    required PlaylistRecord playlist,
    String? userId,
  }) async {
    final tracks = await _repository.findTracksByIds(playlist.trackIds);
    final isAuthenticated = userId != null && userId.isNotEmpty;
    final likedIds = isAuthenticated
        ? await _repository.findLikedTrackIds(
            userId: userId,
            trackIds: tracks.map((t) => t.trackId).toList(growable: false),
          )
        : const <String>{};

    final computedDuration = tracks.fold<int>(
      0,
      (sum, track) => sum + track.durationSeconds,
    );
    final totalDuration = tracks.isNotEmpty
        ? computedDuration
        : playlist.totalDurationSeconds;
    final canEdit = isAuthenticated && playlist.ownerId == userId;

    final playlistJson = playlist.toApiJson(currentUserId: userId)
      ..['trackCount'] = tracks.isNotEmpty
          ? tracks.length
          : playlist.trackIds.length
      ..['totalDurationSeconds'] = totalDuration;

    return <String, Object?>{
      'playlist': playlistJson,
      'tracks': tracks
          .map(
            (track) =>
                track.toApiJson(isLiked: likedIds.contains(track.trackId)),
          )
          .toList(growable: false),
      'totalDurationSeconds': totalDuration,
      'canEdit': canEdit,
    };
  }

  PlaylistRecord? _selectFeaturedPlaylist(
    List<PlaylistRecord> playlists, {
    String? userId,
  }) {
    if (playlists.isEmpty) return null;

    final sorted = List<PlaylistRecord>.from(playlists);
    _sortPlaylists(sorted, PlaylistsSortOrder.recent);

    // Prioritize an AI-generated or public curated highlight, falling back to
    // the most recently updated accessible playlist.
    for (final playlist in sorted) {
      if (playlist.isAiGenerated) return playlist;
    }
    for (final playlist in sorted) {
      if (playlist.isPublic && (userId == null || playlist.ownerId != userId)) {
        return playlist;
      }
    }
    return sorted.first;
  }

  void _sortPlaylists(
    List<PlaylistRecord> items,
    PlaylistsSortOrder sortOrder,
  ) {
    items.sort((a, b) {
      switch (sortOrder) {
        case PlaylistsSortOrder.recent:
          final aEpoch = a.effectiveDate?.millisecondsSinceEpoch ?? 0;
          final bEpoch = b.effectiveDate?.millisecondsSinceEpoch ?? 0;
          final byDate = bEpoch.compareTo(aEpoch);
          if (byDate != 0) return byDate;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case PlaylistsSortOrder.alphabetical:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case PlaylistsSortOrder.mostTracks:
          final byCount = b.trackIds.length.compareTo(a.trackIds.length);
          if (byCount != 0) return byCount;
          final aEpoch = a.effectiveDate?.millisecondsSinceEpoch ?? 0;
          final bEpoch = b.effectiveDate?.millisecondsSinceEpoch ?? 0;
          return bEpoch.compareTo(aEpoch);
      }
    });
  }

  String _generatePlaylistId() {
    final buffer = StringBuffer('pl_');
    for (var i = 0; i < 8; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
