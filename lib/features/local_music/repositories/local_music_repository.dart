import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../../core/utils/logger.dart';
import '../models/local_track_model.dart';
import '../services/local_music_platform_channel.dart';

/// Persisted snapshot stored on-device in app-private storage
/// (`<filesDir>/cadence_local_music_library.json`).
///
/// Strictly device-local: NEVER uploaded to MongoDB Atlas or any remote server.
class LocalLibrarySnapshot {
  const LocalLibrarySnapshot({
    this.tracks = const <LocalTrackModel>[],
    this.playlistTrackLinks = const <String, List<String>>{},
    this.localPlaylists = const <LocalPlaylistRecord>[],
    this.preferredSortOption = LocalMusicSortOption.title,
    this.favoriteTrackIds = const <String>[],
    this.recentlyPlayed = const <LocalRecentlyPlayedEntry>[],
  });

  final List<LocalTrackModel> tracks;

  /// Maps any `playlistId` (online-owned or local-only) to an ordered list of
  /// attached local track IDs stored purely on device.
  final Map<String, List<String>> playlistTrackLinks;

  /// Device-only playlists created for local music (works even when offline or
  /// signed out).
  final List<LocalPlaylistRecord> localPlaylists;

  /// Persisted user sort preference (defaults to A–Z [LocalMusicSortOption.title]).
  final LocalMusicSortOption preferredSortOption;

  /// Ordered, deduplicated list of favorited local track IDs.
  final List<String> favoriteTrackIds;

  /// Newest-first, deduplicated list of recently played local tracks with timestamps.
  final List<LocalRecentlyPlayedEntry> recentlyPlayed;

  /// Convenience list of recently played track IDs (newest first).
  List<String> get recentlyPlayedTrackIds =>
      recentlyPlayed.map((e) => e.trackId).toList(growable: false);
}

/// On-device repository managing persistent JSON storage for imported local
/// tracks, local playlist associations, and URI accessibility verification.
class LocalMusicRepository {
  LocalMusicRepository({
    LocalMusicPlatformGateway? gateway,
    String? storageFilePath,
  }) : _gateway = gateway ?? LocalMusicPlatformChannel(),
       _explicitStorageFilePath = storageFilePath;

  static const String _libraryFileName = 'cadence_local_music_library.json';
  static const int _schemaVersion = 1;

  final LocalMusicPlatformGateway _gateway;
  final String? _explicitStorageFilePath;
  String? _cachedFilePath;

  LocalMusicPlatformGateway get gateway => _gateway;

  /// Loads persisted local tracks and playlist associations from device storage
  /// and optionally validates whether each stored URI/file is still accessible.
  Future<LocalLibrarySnapshot> loadLibrary({
    bool verifyAccessibility = true,
  }) async {
    final file = await _resolveStorageFile();
    if (file == null || !await file.exists()) {
      return const LocalLibrarySnapshot();
    }

    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        return const LocalLibrarySnapshot();
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const LocalLibrarySnapshot();
      }

      final rawTracks = decoded['tracks'];
      var tracks = rawTracks is List
          ? rawTracks
                .whereType<Map<dynamic, dynamic>>()
                .map(
                  (e) => LocalTrackModel.fromMap(Map<String, dynamic>.from(e)),
                )
                .where((t) => t.id.isNotEmpty && t.uri.isNotEmpty)
                .toList(growable: false)
          : const <LocalTrackModel>[];

      if (verifyAccessibility && tracks.isNotEmpty) {
        final accessibility = await _gateway.checkUrisAccessible(
          tracks.map((t) => t.uri).toList(growable: false),
        );
        tracks = tracks
            .map(
              (t) => t.copyWith(
                isAccessible: accessibility[t.uri] ?? t.isAccessible,
              ),
            )
            .toList(growable: false);
      }

      final links = <String, List<String>>{};
      final rawLinks = decoded['playlistTrackLinks'];
      if (rawLinks is Map) {
        for (final entry in rawLinks.entries) {
          final key = entry.key?.toString().trim() ?? '';
          final val = entry.value;
          if (key.isNotEmpty && val is List) {
            links[key] = val
                .whereType<String>()
                .where((id) => id.isNotEmpty)
                .toList(growable: false);
          }
        }
      }

      final rawLocalPlaylists = decoded['localPlaylists'];
      final localPlaylists = rawLocalPlaylists is List
          ? rawLocalPlaylists
                .whereType<Map<dynamic, dynamic>>()
                .map(
                  (e) =>
                      LocalPlaylistRecord.fromMap(Map<String, dynamic>.from(e)),
                )
                .where((p) => p.id.isNotEmpty)
                .toList(growable: false)
          : const <LocalPlaylistRecord>[];

      final preferredSort = LocalMusicSortOption.fromId(
        decoded['preferredSortOption'] as String?,
      );

      final seenFavorites = <String>{};
      final rawFavorites = decoded['favoriteTrackIds'];
      final favoriteTrackIds = rawFavorites is List
          ? rawFavorites
                .whereType<String>()
                .map((id) => id.trim())
                .where((id) => id.isNotEmpty && seenFavorites.add(id))
                .toList(growable: false)
          : const <String>[];

      final seenRecent = <String>{};
      final rawRecent = decoded['recentlyPlayed'];
      final recentlyPlayed = <LocalRecentlyPlayedEntry>[];
      if (rawRecent is List) {
        for (final item in rawRecent) {
          if (item is Map<dynamic, dynamic>) {
            final entry = LocalRecentlyPlayedEntry.fromMap(
              Map<String, dynamic>.from(item),
            );
            if (entry.trackId.isNotEmpty && seenRecent.add(entry.trackId)) {
              recentlyPlayed.add(entry);
            }
          }
        }
        recentlyPlayed.sort((a, b) => b.playedAt.compareTo(a.playedAt));
      } else if (decoded['recentlyPlayedTrackIds'] is List) {
        // Fallback support if a legacy snapshot only stored IDs.
        final now = DateTime.now().toUtc();
        for (final rawId in (decoded['recentlyPlayedTrackIds'] as List)) {
          if (rawId is String) {
            final id = rawId.trim();
            if (id.isNotEmpty && seenRecent.add(id)) {
              recentlyPlayed.add(
                LocalRecentlyPlayedEntry(trackId: id, playedAt: now),
              );
            }
          }
        }
      }

      return LocalLibrarySnapshot(
        tracks: tracks,
        playlistTrackLinks: links,
        localPlaylists: localPlaylists,
        preferredSortOption: preferredSort,
        favoriteTrackIds: List<String>.unmodifiable(favoriteTrackIds),
        recentlyPlayed: List<LocalRecentlyPlayedEntry>.unmodifiable(
          recentlyPlayed,
        ),
      );
    } catch (e) {
      AppLogger.warning(
        'Failed to parse persisted local music library; starting clean.',
        tag: 'LocalMusicRepository',
      );
      return const LocalLibrarySnapshot();
    }
  }

  /// Atomically persists [snapshot] to app-private JSON storage on device.
  Future<void> saveLibrary(LocalLibrarySnapshot snapshot) async {
    final file = await _resolveStorageFile();
    if (file == null) return;

    final payload = <String, Object?>{
      'schemaVersion': _schemaVersion,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'tracks': snapshot.tracks.map((t) => t.toMap()).toList(growable: false),
      'playlistTrackLinks': snapshot.playlistTrackLinks,
      'localPlaylists': snapshot.localPlaylists
          .map((p) => p.toMap())
          .toList(growable: false),
      'preferredSortOption': snapshot.preferredSortOption.id,
      'favoriteTrackIds': snapshot.favoriteTrackIds,
      'recentlyPlayed': snapshot.recentlyPlayed
          .map((e) => e.toMap())
          .toList(growable: false),
    };

    try {
      final parent = file.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      final tempFile = File('${file.path}.tmp');
      await tempFile.writeAsString(jsonEncode(payload), flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await tempFile.rename(file.path);
    } catch (e) {
      AppLogger.error(
        'Failed to save local music library metadata',
        tag: 'LocalMusicRepository',
        error: e,
      );
    }
  }

  /// Checks whether a single local URI/path is still readable right before
  /// playback.
  Future<bool> isUriAccessible(String uri) async {
    if (uri.trim().isEmpty) return false;
    final map = await _gateway.checkUrisAccessible(<String>[uri]);
    return map[uri] ?? false;
  }

  /// Re-checks accessibility for all [uris] in one background batch.
  Future<Map<String, bool>> checkAccessibilityBatch(List<String> uris) {
    return _gateway.checkUrisAccessible(uris);
  }

  /// Releases persistable URI read permission and cleans up app-private cached
  /// artwork thumbnail when a song is removed from the library.
  ///
  /// NEVER deletes the user's original audio file on the device.
  Future<void> releaseRemovedTrackResources({
    required String uri,
    String? artworkPath,
  }) {
    return _gateway.releaseUriPermission(uri: uri, artworkPath: artworkPath);
  }

  Future<File?> _resolveStorageFile() async {
    if (kIsWeb) return null;
    if (_explicitStorageFilePath != null &&
        _explicitStorageFilePath.trim().isNotEmpty) {
      return File(_explicitStorageFilePath);
    }
    if (_cachedFilePath != null) {
      return File(_cachedFilePath!);
    }
    final dirPath = await _gateway.getStorageDirectory();
    if (dirPath == null || dirPath.trim().isEmpty) {
      return null;
    }
    final sep = Platform.pathSeparator;
    final resolved = dirPath.endsWith(sep)
        ? '$dirPath$_libraryFileName'
        : '$dirPath$sep$_libraryFileName';
    _cachedFilePath = resolved;
    return File(resolved);
  }
}
