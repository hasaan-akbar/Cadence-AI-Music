import '../../../shared/exceptions/api_exception.dart';
import '../dto/library_query_dto.dart';
import '../models/library_models.dart';
import '../repositories/library_repository.dart';

/// Business logic for aggregating, filtering, sorting, and mutating a user's
/// strictly private personal music library (SRS Screen 23, FR-LIB-01..04,
/// BR-001, BR-002).
class LibraryService {
  const LibraryService(this._repository);

  final LibraryRepository _repository;

  /// Composes the authenticated user's personal library across playlists,
  /// liked tracks, AI syntheses, saved albums, followed artists, and recent
  /// listening activity.
  Future<Map<String, Object?>> getUserLibrary({
    required String userId,
    required LibraryQueryDto query,
  }) async {
    final playlists = await _repository.fetchOwnedPlaylists(userId);
    final likedTracks = await _repository.fetchLikedTracks(userId);
    final savedAlbums = await _repository.fetchSavedAlbums(userId);
    final followedArtists = await _repository.fetchFollowedArtists(userId);
    final recentActivity = await _repository.fetchRecentActivity(
      userId,
      limit: 20,
    );

    final aiPlaylists = playlists
        .where((p) => p.isAiGenerated)
        .toList(growable: false);
    final aiTracks = likedTracks
        .where((l) => l.track.isAiSynthesized)
        .toList(growable: false);
    final aiSynthesesCount = aiPlaylists.length + aiTracks.length;

    final needle = query.query?.toLowerCase();

    final filteredPlaylists = _sortPlaylists(
      needle == null
          ? playlists
          : playlists
                .where(
                  (p) =>
                      p.name.toLowerCase().contains(needle) ||
                      (p.description?.toLowerCase().contains(needle) ?? false),
                )
                .toList(growable: false),
      query.sort,
    );

    final filteredLiked = _sortLikedTracks(
      needle == null
          ? likedTracks
          : likedTracks
                .where(
                  (l) =>
                      l.track.title.toLowerCase().contains(needle) ||
                      l.track.artistName.toLowerCase().contains(needle) ||
                      l.track.genres.any(
                        (g) => g.toLowerCase().contains(needle),
                      ),
                )
                .toList(growable: false),
      query.sort,
    );

    final filteredAlbums = _sortAlbums(
      needle == null
          ? savedAlbums
          : savedAlbums
                .where(
                  (a) =>
                      a.title.toLowerCase().contains(needle) ||
                      a.artistName.toLowerCase().contains(needle),
                )
                .toList(growable: false),
      query.sort,
    );

    final filteredArtists = _sortArtists(
      needle == null
          ? followedArtists
          : followedArtists
                .where(
                  (a) =>
                      a.name.toLowerCase().contains(needle) ||
                      a.genres.any((g) => g.toLowerCase().contains(needle)),
                )
                .toList(growable: false),
      query.sort,
    );

    final filteredRecent = needle == null
        ? recentActivity
        : recentActivity
              .where(
                (r) =>
                    r.track.title.toLowerCase().contains(needle) ||
                    r.track.artistName.toLowerCase().contains(needle),
              )
              .toList(growable: false);

    final filteredAiTracks = filteredLiked
        .where((l) => l.track.isAiSynthesized)
        .toList(growable: false);
    final filteredAiPlaylists = filteredPlaylists
        .where((p) => p.isAiGenerated)
        .toList(growable: false);

    // Build unified items list tailored to the active tab and sort order.
    final items = _buildUnifiedItems(
      tab: query.tab,
      sort: query.sort,
      playlists: filteredPlaylists,
      likedTracks: filteredLiked,
      aiPlaylists: filteredAiPlaylists,
      aiTracks: filteredAiTracks,
      albums: filteredAlbums,
      artists: filteredArtists,
      recent: filteredRecent,
    ).take(query.limit).toList(growable: false);

    final totalSavedRecords =
        playlists.length +
        likedTracks.length +
        savedAlbums.length +
        followedArtists.length;

    return <String, Object?>{
      'activeTab': query.tab.id,
      'activeSort': query.sort.id,
      'query': query.query,
      'counts': <String, Object?>{
        'playlists': playlists.length,
        'likedTracks': likedTracks.length,
        'aiSyntheses': aiSynthesesCount,
        'savedAlbums': savedAlbums.length,
        'followedArtists': followedArtists.length,
        'recentActivity': recentActivity.length,
        'downloads': 0,
        'totalSaved': totalSavedRecords,
      },
      'items': items,
      'playlists': filteredPlaylists
          .take(query.limit)
          .map((p) => p.toApiJson())
          .toList(growable: false),
      'likedTracks': filteredLiked
          .take(query.limit)
          .map((l) => l.toApiJson())
          .toList(growable: false),
      'aiSyntheses': <Map<String, Object?>>[
        ...filteredAiPlaylists.map((p) => p.toApiJson()),
        ...filteredAiTracks.map((t) => t.toApiJson()),
      ].take(query.limit).toList(growable: false),
      'savedAlbums': filteredAlbums
          .take(query.limit)
          .map((a) => a.toApiJson())
          .toList(growable: false),
      'followedArtists': filteredArtists
          .take(query.limit)
          .map((a) => a.toApiJson())
          .toList(growable: false),
      'recentActivity': filteredRecent
          .take(query.limit)
          .map((r) => r.toApiJson())
          .toList(growable: false),
    };
  }

  /// Returns the authenticated user's liked songs with real catalog metadata,
  /// aggregate duration, genre summary, filtering, and sorting
  /// (SRS Screen 21, FR-LIB-01, FR-LIB-02, BR-001, BR-002).
  Future<Map<String, Object?>> getLikedSongs({
    required String userId,
    required LikedSongsQueryDto query,
  }) async {
    final allLiked = await _repository.fetchLikedTracks(userId);

    var totalDurationSeconds = 0;
    var aiCount = 0;
    final genreCounts = <String, int>{};

    for (final entry in allLiked) {
      totalDurationSeconds += entry.track.durationSeconds;
      if (entry.track.isAiSynthesized) {
        aiCount++;
      }
      for (final genre in entry.track.genres) {
        final trimmed = genre.trim();
        if (trimmed.isNotEmpty) {
          genreCounts[trimmed] = (genreCounts[trimmed] ?? 0) + 1;
        }
      }
    }

    final rankedGenres = genreCounts.entries.toList()
      ..sort((a, b) {
        final countCmp = b.value.compareTo(a.value);
        return countCmp != 0
            ? countCmp
            : a.key.toLowerCase().compareTo(b.key.toLowerCase());
      });
    final availableGenres = rankedGenres
        .map((e) => e.key)
        .toList(growable: false);
    final topGenres = availableGenres.take(3).toList(growable: false);

    Iterable<LibraryLikedTrackRecord> filtered = allLiked;
    switch (query.filter) {
      case LikedSongsFilter.aiSynthesized:
        filtered = filtered.where((l) => l.track.isAiSynthesized);
      case LikedSongsFilter.genre:
        final targetGenre = query.genre?.toLowerCase();
        if (targetGenre != null && targetGenre.isNotEmpty) {
          filtered = filtered.where(
            (l) =>
                l.track.genres.any((g) => g.toLowerCase() == targetGenre) ||
                l.track.tags.any((t) => t.toLowerCase() == targetGenre),
          );
        }
      case LikedSongsFilter.all:
        break;
    }

    final needle = query.query?.toLowerCase();
    if (needle != null && needle.isNotEmpty) {
      filtered = filtered.where(
        (l) =>
            l.track.title.toLowerCase().contains(needle) ||
            l.track.artistName.toLowerCase().contains(needle) ||
            (l.track.albumTitle?.toLowerCase().contains(needle) ?? false) ||
            l.track.genres.any((g) => g.toLowerCase().contains(needle)) ||
            l.track.tags.any((t) => t.toLowerCase().contains(needle)),
      );
    }

    final sorted = _sortLikedSongsList(
      filtered.toList(growable: false),
      query.sort,
    );

    final filteredDurationSeconds = sorted.fold<int>(
      0,
      (sum, entry) => sum + entry.track.durationSeconds,
    );

    return <String, Object?>{
      'activeSort': query.sort.id,
      'activeFilter': query.filter.id,
      'activeGenre': query.genre,
      'query': query.query,
      'totalCount': allLiked.length,
      'filteredCount': sorted.length,
      'totalDurationSeconds': totalDurationSeconds,
      'filteredDurationSeconds': filteredDurationSeconds,
      'aiCount': aiCount,
      'topGenres': topGenres,
      'availableGenres': availableGenres,
      'tracks': sorted
          .take(query.limit)
          .map((l) => l.toApiJson())
          .toList(growable: false),
    };
  }

  /// Idempotently adds a catalog track to the authenticated user's
  /// `liked_tracks` collection (SRS FR-LIB-02).
  Future<Map<String, Object?>> likeTrack({
    required String userId,
    required String trackId,
  }) async {
    final trimmed = trackId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'trackId is required.',
        code: 'invalid_track_id',
      );
    }
    if (!await _repository.trackExists(trimmed)) {
      throw const NotFoundException('Track not found.');
    }
    final added = await _repository.addLikedTrack(
      userId: userId,
      trackId: trimmed,
    );
    return <String, Object?>{
      'trackId': trimmed,
      'isLiked': true,
      'added': added,
    };
  }

  /// Removes a track from the authenticated user's `liked_tracks` collection.
  Future<Map<String, Object?>> unlikeTrack({
    required String userId,
    required String trackId,
  }) async {
    final trimmed = trackId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'trackId is required.',
        code: 'invalid_track_id',
      );
    }
    final removed = await _repository.removeLikedTrack(
      userId: userId,
      trackId: trimmed,
    );
    return <String, Object?>{
      'trackId': trimmed,
      'isLiked': false,
      'removed': removed,
    };
  }

  /// Returns the authenticated user's saved albums joined from `saved_albums`
  /// and `albums` with real aggregate counts, genre filters, and sorting
  /// (SRS FR-LIB-01, FR-ALB-01, BR-001, BR-002).
  Future<Map<String, Object?>> getSavedAlbums({
    required String userId,
    required SavedAlbumsQueryDto query,
  }) async {
    final allSaved = await _repository.fetchSavedAlbums(userId);

    var totalTracks = 0;
    final genreCounts = <String, int>{};
    for (final album in allSaved) {
      totalTracks += album.trackIds.length;
      for (final genre in album.genres) {
        final trimmed = genre.trim();
        if (trimmed.isNotEmpty) {
          genreCounts[trimmed] = (genreCounts[trimmed] ?? 0) + 1;
        }
      }
    }

    final rankedGenres = genreCounts.entries.toList()
      ..sort((a, b) {
        final countCmp = b.value.compareTo(a.value);
        return countCmp != 0
            ? countCmp
            : a.key.toLowerCase().compareTo(b.key.toLowerCase());
      });
    final availableGenres = rankedGenres
        .map((e) => e.key)
        .toList(growable: false);

    Iterable<LibrarySavedAlbumRecord> filtered = allSaved;
    final targetGenre = query.genre?.toLowerCase();
    if (targetGenre != null && targetGenre.isNotEmpty) {
      filtered = filtered.where(
        (a) => a.genres.any((g) => g.toLowerCase() == targetGenre),
      );
    }

    final needle = query.query?.toLowerCase();
    if (needle != null && needle.isNotEmpty) {
      filtered = filtered.where(
        (a) =>
            a.title.toLowerCase().contains(needle) ||
            a.artistName.toLowerCase().contains(needle) ||
            a.genres.any((g) => g.toLowerCase().contains(needle)) ||
            (a.releaseYear?.toString().contains(needle) ?? false),
      );
    }

    final sorted = _sortSavedAlbumsList(
      filtered.toList(growable: false),
      query.sort,
    );

    return <String, Object?>{
      'activeSort': query.sort.id,
      'activeGenre': query.genre,
      'query': query.query,
      'totalCount': allSaved.length,
      'filteredCount': sorted.length,
      'totalTracks': totalTracks,
      'availableGenres': availableGenres,
      'albums': sorted
          .take(query.limit)
          .map((a) => a.toApiJson())
          .toList(growable: false),
    };
  }

  /// Idempotently saves an existing catalog album to the authenticated user's
  /// `saved_albums` collection.
  Future<Map<String, Object?>> saveAlbum({
    required String userId,
    required String albumId,
  }) async {
    final trimmed = albumId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'albumId is required.',
        code: 'invalid_album_id',
      );
    }
    if (!await _repository.albumExists(trimmed)) {
      throw const NotFoundException('Album not found.');
    }
    final added = await _repository.saveAlbum(userId: userId, albumId: trimmed);
    return <String, Object?>{
      'albumId': trimmed,
      'isSaved': true,
      'added': added,
    };
  }

  /// Removes an album from the authenticated user's `saved_albums` collection.
  Future<Map<String, Object?>> unsaveAlbum({
    required String userId,
    required String albumId,
  }) async {
    final trimmed = albumId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'albumId is required.',
        code: 'invalid_album_id',
      );
    }
    final removed = await _repository.removeSavedAlbum(
      userId: userId,
      albumId: trimmed,
    );
    return <String, Object?>{
      'albumId': trimmed,
      'isSaved': false,
      'removed': removed,
    };
  }

  Future<bool> toggleSavedAlbum({
    required String userId,
    required String albumId,
  }) async {
    final trimmed = albumId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'albumId is required.',
        code: 'invalid_album_id',
      );
    }
    if (!await _repository.albumExists(trimmed)) {
      throw const NotFoundException('Album not found.');
    }
    return _repository.toggleSavedAlbum(userId: userId, albumId: trimmed);
  }

  Future<bool> toggleFollowedArtist({
    required String userId,
    required String artistId,
  }) async {
    final trimmed = artistId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'artistId is required.',
        code: 'invalid_artist_id',
      );
    }
    if (!await _repository.artistExists(trimmed)) {
      throw const NotFoundException('Artist not found.');
    }
    return _repository.toggleFollowedArtist(userId: userId, artistId: trimmed);
  }

  static List<LibraryPlaylistRecord> _sortPlaylists(
    List<LibraryPlaylistRecord> list,
    LibrarySortOrder sort,
  ) {
    final copy = List<LibraryPlaylistRecord>.of(list);
    switch (sort) {
      case LibrarySortOrder.alphabetical:
        copy.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case LibrarySortOrder.mostTracks:
        copy.sort((a, b) => b.trackIds.length.compareTo(a.trackIds.length));
      case LibrarySortOrder.recent:
        copy.sort(
          (a, b) => _compareDatesDesc(a.effectiveDate, b.effectiveDate),
        );
    }
    return copy;
  }

  static List<LibraryLikedTrackRecord> _sortLikedSongsList(
    List<LibraryLikedTrackRecord> list,
    LikedSongsSortOrder sort,
  ) {
    final copy = List<LibraryLikedTrackRecord>.of(list);
    switch (sort) {
      case LikedSongsSortOrder.alphabetical:
        copy.sort(
          (a, b) => a.track.title.toLowerCase().compareTo(
            b.track.title.toLowerCase(),
          ),
        );
      case LikedSongsSortOrder.artist:
        copy.sort((a, b) {
          final artistCmp = a.track.artistName.toLowerCase().compareTo(
            b.track.artistName.toLowerCase(),
          );
          if (artistCmp != 0) return artistCmp;
          return a.track.title.toLowerCase().compareTo(
            b.track.title.toLowerCase(),
          );
        });
      case LikedSongsSortOrder.duration:
        copy.sort(
          (a, b) => b.track.durationSeconds.compareTo(a.track.durationSeconds),
        );
      case LikedSongsSortOrder.recent:
        copy.sort((a, b) => _compareDatesDesc(a.likedAt, b.likedAt));
    }
    return copy;
  }

  static List<LibraryLikedTrackRecord> _sortLikedTracks(
    List<LibraryLikedTrackRecord> list,
    LibrarySortOrder sort,
  ) {
    final copy = List<LibraryLikedTrackRecord>.of(list);
    switch (sort) {
      case LibrarySortOrder.alphabetical:
        copy.sort(
          (a, b) => a.track.title.toLowerCase().compareTo(
            b.track.title.toLowerCase(),
          ),
        );
      case LibrarySortOrder.mostTracks:
        copy.sort((a, b) => b.track.playCount.compareTo(a.track.playCount));
      case LibrarySortOrder.recent:
        copy.sort((a, b) => _compareDatesDesc(a.likedAt, b.likedAt));
    }
    return copy;
  }

  static List<LibrarySavedAlbumRecord> _sortSavedAlbumsList(
    List<LibrarySavedAlbumRecord> list,
    SavedAlbumsSortOrder sort,
  ) {
    final copy = List<LibrarySavedAlbumRecord>.of(list);
    switch (sort) {
      case SavedAlbumsSortOrder.alphabetical:
        copy.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case SavedAlbumsSortOrder.artist:
        copy.sort((a, b) {
          final artistCmp = a.artistName.toLowerCase().compareTo(
            b.artistName.toLowerCase(),
          );
          if (artistCmp != 0) return artistCmp;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
      case SavedAlbumsSortOrder.releaseYear:
        copy.sort((a, b) {
          final yearCmp = (b.releaseYear ?? 0).compareTo(a.releaseYear ?? 0);
          if (yearCmp != 0) return yearCmp;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
      case SavedAlbumsSortOrder.recent:
        copy.sort((a, b) => _compareDatesDesc(a.savedAt, b.savedAt));
    }
    return copy;
  }

  static List<LibrarySavedAlbumRecord> _sortAlbums(
    List<LibrarySavedAlbumRecord> list,
    LibrarySortOrder sort,
  ) {
    final copy = List<LibrarySavedAlbumRecord>.of(list);
    switch (sort) {
      case LibrarySortOrder.alphabetical:
        copy.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case LibrarySortOrder.mostTracks:
        copy.sort((a, b) => b.trackIds.length.compareTo(a.trackIds.length));
      case LibrarySortOrder.recent:
        copy.sort((a, b) => _compareDatesDesc(a.savedAt, b.savedAt));
    }
    return copy;
  }

  static List<LibraryFollowedArtistRecord> _sortArtists(
    List<LibraryFollowedArtistRecord> list,
    LibrarySortOrder sort,
  ) {
    final copy = List<LibraryFollowedArtistRecord>.of(list);
    switch (sort) {
      case LibrarySortOrder.alphabetical:
        copy.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case LibrarySortOrder.mostTracks:
      case LibrarySortOrder.recent:
        copy.sort((a, b) => _compareDatesDesc(a.followedAt, b.followedAt));
    }
    return copy;
  }

  static List<Map<String, Object?>> _buildUnifiedItems({
    required LibraryTabFilter tab,
    required LibrarySortOrder sort,
    required List<LibraryPlaylistRecord> playlists,
    required List<LibraryLikedTrackRecord> likedTracks,
    required List<LibraryPlaylistRecord> aiPlaylists,
    required List<LibraryLikedTrackRecord> aiTracks,
    required List<LibrarySavedAlbumRecord> albums,
    required List<LibraryFollowedArtistRecord> artists,
    required List<LibraryRecentTrackRecord> recent,
  }) {
    switch (tab) {
      case LibraryTabFilter.playlists:
        return playlists.map(_playlistToUnified).toList(growable: false);
      case LibraryTabFilter.liked:
        return likedTracks.map(_likedToUnified).toList(growable: false);
      case LibraryTabFilter.downloads:
        return const <Map<String, Object?>>[];
      case LibraryTabFilter.aiSyntheses:
        return <Map<String, Object?>>[
          ...aiPlaylists.map(_playlistToUnified),
          ...aiTracks.map(_likedToUnified),
        ];
      case LibraryTabFilter.albums:
        return albums.map(_albumToUnified).toList(growable: false);
      case LibraryTabFilter.artists:
        return artists.map(_artistToUnified).toList(growable: false);
      case LibraryTabFilter.recent:
        return recent.map(_recentToUnified).toList(growable: false);
      case LibraryTabFilter.all:
        final merged = <Map<String, Object?>>[
          ...playlists.map(_playlistToUnified),
          ...albums.map(_albumToUnified),
          ...likedTracks.map(_likedToUnified),
          ...artists.map(_artistToUnified),
        ];
        if (sort == LibrarySortOrder.alphabetical) {
          merged.sort(
            (a, b) => ((a['title'] as String?) ?? '').toLowerCase().compareTo(
              ((b['title'] as String?) ?? '').toLowerCase(),
            ),
          );
        } else if (sort == LibrarySortOrder.mostTracks) {
          merged.sort(
            (a, b) => ((b['trackCount'] as int?) ?? 0).compareTo(
              (a['trackCount'] as int?) ?? 0,
            ),
          );
        }
        return merged;
    }
  }

  static Map<String, Object?> _playlistToUnified(
    LibraryPlaylistRecord p,
  ) => <String, Object?>{
    'id': p.playlistId,
    'title': p.name,
    'subtitle':
        '${p.trackIds.length} ${p.trackIds.length == 1 ? 'track' : 'tracks'}'
        '${p.isAiGenerated ? ' • AI Curated' : ''}',
    'category': 'playlist',
    'artworkUrl': p.artworkUrl,
    'trackCount': p.trackIds.length,
    'totalDurationSeconds': p.totalDurationSeconds,
    'isAiGenerated': p.isAiGenerated,
    'visibility': p.visibility,
    if (p.effectiveDate != null)
      'savedAt': p.effectiveDate!.toUtc().toIso8601String(),
  };

  static Map<String, Object?> _likedToUnified(LibraryLikedTrackRecord l) =>
      <String, Object?>{
        'id': l.track.trackId,
        'title': l.track.title,
        'subtitle': l.track.artistName,
        'category': l.track.isAiSynthesized ? 'ai_synthesis' : 'song',
        'artworkUrl': l.track.artworkUrl,
        'artistId': l.track.artistId,
        'albumId': l.track.albumId,
        'audioUrl': l.track.audioUrl,
        'durationSeconds': l.track.durationSeconds,
        'genres': l.track.genres,
        'bpm': ?l.track.bpm,
        'isAiSynthesized': l.track.isAiSynthesized,
        'isLiked': true,
        if (l.likedAt != null) 'savedAt': l.likedAt!.toUtc().toIso8601String(),
      };

  static Map<String, Object?> _albumToUnified(LibrarySavedAlbumRecord a) =>
      <String, Object?>{
        'id': a.albumId,
        'title': a.title,
        'subtitle': a.artistName,
        'category': 'album',
        'artworkUrl': a.artworkUrl,
        'artistId': a.artistId,
        'trackCount': a.trackIds.length,
        'releaseYear': ?a.releaseYear,
        if (a.savedAt != null) 'savedAt': a.savedAt!.toUtc().toIso8601String(),
      };

  static Map<String, Object?> _artistToUnified(LibraryFollowedArtistRecord a) =>
      <String, Object?>{
        'id': a.artistId,
        'title': a.name,
        'subtitle': a.genres.isNotEmpty ? a.genres.first : 'Artist',
        'category': 'artist',
        'artworkUrl': a.imageUrl,
        if (a.followedAt != null)
          'savedAt': a.followedAt!.toUtc().toIso8601String(),
      };

  static Map<String, Object?> _recentToUnified(LibraryRecentTrackRecord r) =>
      <String, Object?>{
        'id': r.track.trackId,
        'title': r.track.title,
        'subtitle': r.track.artistName,
        'category': 'recent',
        'artworkUrl': r.track.artworkUrl,
        'artistId': r.track.artistId,
        'albumId': r.track.albumId,
        'audioUrl': r.track.audioUrl,
        'durationSeconds': r.track.durationSeconds,
        'bpm': ?r.track.bpm,
        'isAiSynthesized': r.track.isAiSynthesized,
        'isLiked': r.isLiked,
        'savedAt': r.playedAt.toUtc().toIso8601String(),
      };

  static int _compareDatesDesc(DateTime? a, DateTime? b) {
    final aMs = a?.millisecondsSinceEpoch ?? 0;
    final bMs = b?.millisecondsSinceEpoch ?? 0;
    return bMs.compareTo(aMs);
  }
}
