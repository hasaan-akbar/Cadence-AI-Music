import 'dart:async';
import 'dart:io' show File;

import 'package:flutter/foundation.dart';

import '../../music_player/models/track_model.dart';
import '../../playlists/models/playlist_model.dart';
import '../models/local_track_model.dart';
import '../repositories/local_music_repository.dart';
import '../services/local_music_import_service.dart';
import '../services/local_music_platform_channel.dart';

/// Manages the on-device Local Music Library state, import lifecycle, search,
/// sorting, persistence, accessibility checks, and on-device playlist links.
class LocalMusicProvider extends ChangeNotifier {
  LocalMusicProvider({
    LocalMusicRepository? repository,
    LocalMusicImportService? importService,
    int maxRecentlyPlayedCount = 100,
  }) : this._internal(
         repository: repository ?? LocalMusicRepository(),
         importService: importService,
         maxRecentlyPlayedCount: maxRecentlyPlayedCount,
       );

  LocalMusicProvider._internal({
    required LocalMusicRepository repository,
    LocalMusicImportService? importService,
    required this.maxRecentlyPlayedCount,
  }) : _repository = repository,
       _importService =
           importService ??
           LocalMusicImportService(gateway: repository.gateway);

  static final RegExp _whitespaceRegex = RegExp(r'\s+');

  final LocalMusicRepository _repository;
  final LocalMusicImportService _importService;
  final int maxRecentlyPlayedCount;

  final List<LocalTrackModel> _tracks = <LocalTrackModel>[];
  final Map<String, List<String>> _playlistTrackLinks =
      <String, List<String>>{};
  final List<LocalPlaylistRecord> _localPlaylists = <LocalPlaylistRecord>[];
  final List<String> _favoriteTrackIds = <String>[];
  final List<LocalRecentlyPlayedEntry> _recentlyPlayed =
      <LocalRecentlyPlayedEntry>[];

  LocalMusicSortOption _sortOption = LocalMusicSortOption.title;
  String _searchQuery = '';
  List<LocalTrackModel>? _cachedVisibleTracks;
  List<LocalTrackModel>? _cachedVisibleRecentlyAddedTracks;
  List<LocalTrackModel>? _cachedRecentlyAddedTracks;
  List<LocalAlbumGroup>? _cachedAlbums;
  List<LocalArtistGroup>? _cachedArtists;
  List<LocalFolderGroup>? _cachedFolders;
  bool _isLoading = false;
  bool _isImporting = false;
  bool _isBackfillingArtwork = false;
  bool _hasLoaded = false;
  LocalScanProgress? _scanProgress;
  LocalImportResult? _lastImportResult;
  String? _statusMessage;
  String? _errorMessage;
  bool _isDisposed = false;
  Future<void> _persistChain = Future<void>.value();

  bool get isLoading => _isLoading;
  bool get isImporting => _isImporting;
  bool get hasLoaded => _hasLoaded;
  LocalScanProgress? get scanProgress => _scanProgress;
  LocalImportResult? get lastImportResult => _lastImportResult;
  LocalMusicSortOption get sortOption => _sortOption;
  String get searchQuery => _searchQuery;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;

  int get totalCount => _tracks.length;
  bool get isEmpty => _tracks.isEmpty;

  int get unavailableCount => _tracks.where((t) => !t.isAccessible).length;

  Duration get totalDuration => Duration(
    milliseconds: _tracks.fold<int>(0, (acc, t) => acc + t.durationMs),
  );

  /// All imported local tracks (unfiltered).
  List<LocalTrackModel> get allTracks => List<LocalTrackModel>.unmodifiable(_tracks);

  /// Up to 8 most recently imported tracks (cached until library changes).
  List<LocalTrackModel> get recentlyAddedTracks {
    final cached = _cachedRecentlyAddedTracks;
    if (cached != null) return cached;
    if (_tracks.isEmpty) {
      return _cachedRecentlyAddedTracks = const <LocalTrackModel>[];
    }
    final sorted = List<LocalTrackModel>.from(_tracks)
      ..sort((a, b) => b.importedAt.compareTo(a.importedAt));
    return _cachedRecentlyAddedTracks = List<LocalTrackModel>.unmodifiable(
      sorted.take(8),
    );
  }

  /// Tracks filtered by [searchQuery] and ordered by [sortOption] (cached).
  List<LocalTrackModel> get visibleTracks =>
      _cachedVisibleTracks ??= _buildVisibleTracks();

  List<LocalTrackModel> _buildVisibleTracks() {
    if (_tracks.isEmpty) return const <LocalTrackModel>[];
    final query = _searchQuery.trim().toLowerCase();
    final filtered = query.isEmpty
        ? List<LocalTrackModel>.from(_tracks)
        : _tracks.where((track) => _matchesQuery(track, query)).toList();
    if (filtered.length <= 1) {
      return List<LocalTrackModel>.unmodifiable(filtered);
    }

    // Pre-compute normalized sort keys once per track (O(N)) rather than
    // repeating string normalization inside O(N log N) comparator calls.
    final titleKeys = <String, String>{};
    final artistKeys = <String, String>{};
    final albumKeys = <String, String>{};
    for (final t in filtered) {
      titleKeys[t.id] = _normalizedSortKey(t.title);
      artistKeys[t.id] = _normalizedSortKey(t.artist);
      albumKeys[t.id] = _normalizedSortKey(t.album);
    }

    int compareTitleCached(LocalTrackModel a, LocalTrackModel b) {
      final titleA = titleKeys[a.id] ?? '';
      final titleB = titleKeys[b.id] ?? '';
      if (titleA.isEmpty && titleB.isNotEmpty) return 1;
      if (titleA.isNotEmpty && titleB.isEmpty) return -1;
      final titleCmp = titleA.compareTo(titleB);
      if (titleCmp != 0) return titleCmp;
      final artistCmp = (artistKeys[a.id] ?? '').compareTo(
        artistKeys[b.id] ?? '',
      );
      if (artistCmp != 0) return artistCmp;
      final albumCmp = (albumKeys[a.id] ?? '').compareTo(albumKeys[b.id] ?? '');
      if (albumCmp != 0) return albumCmp;
      return a.id.compareTo(b.id);
    }

    switch (_sortOption) {
      case LocalMusicSortOption.recentlyAdded:
        filtered.sort((a, b) {
          final cmp = b.importedAt.compareTo(a.importedAt);
          return cmp != 0 ? cmp : compareTitleCached(a, b);
        });
      case LocalMusicSortOption.title:
        filtered.sort(compareTitleCached);
      case LocalMusicSortOption.artist:
        filtered.sort((a, b) {
          final cmp = (artistKeys[a.id] ?? '').compareTo(
            artistKeys[b.id] ?? '',
          );
          return cmp != 0 ? cmp : compareTitleCached(a, b);
        });
      case LocalMusicSortOption.album:
        filtered.sort((a, b) {
          final albumA = albumKeys[a.id] ?? '';
          final albumB = albumKeys[b.id] ?? '';
          if (albumA.isEmpty && albumB.isNotEmpty) return 1;
          if (albumA.isNotEmpty && albumB.isEmpty) return -1;
          final cmp = albumA.compareTo(albumB);
          if (cmp != 0) return cmp;
          final trackA = a.trackNumber ?? 9999;
          final trackB = b.trackNumber ?? 9999;
          if (trackA != trackB) return trackA.compareTo(trackB);
          return compareTitleCached(a, b);
        });
    }

    return List<LocalTrackModel>.unmodifiable(filtered);
  }

  /// All tracks sorted by most recently added (filtered by [searchQuery], cached).
  List<LocalTrackModel> get visibleRecentlyAddedTracks {
    final cached = _cachedVisibleRecentlyAddedTracks;
    if (cached != null) return cached;
    if (_tracks.isEmpty) {
      return _cachedVisibleRecentlyAddedTracks = const <LocalTrackModel>[];
    }
    final query = _searchQuery.trim().toLowerCase();
    final filtered = query.isEmpty
        ? List<LocalTrackModel>.from(_tracks)
        : _tracks.where((track) => _matchesQuery(track, query)).toList();
    filtered.sort((a, b) {
      final cmp = b.importedAt.compareTo(a.importedAt);
      return cmp != 0 ? cmp : compareByTitle(a, b);
    });
    return _cachedVisibleRecentlyAddedTracks =
        List<LocalTrackModel>.unmodifiable(filtered);
  }

  /// Cached grouped albums sorted alphabetically by title.
  List<LocalAlbumGroup> get albums => _cachedAlbums ??= _buildAlbumGroups();

  /// Cached grouped artists sorted alphabetically by name.
  List<LocalArtistGroup> get artists => _cachedArtists ??= _buildArtistGroups();

  /// Cached grouped device folders sorted alphabetically by folder name.
  List<LocalFolderGroup> get folders => _cachedFolders ??= _buildFolderGroups();

  /// Albums filtered by [searchQuery].
  List<LocalAlbumGroup> get visibleAlbums {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return albums;
    return List<LocalAlbumGroup>.unmodifiable(
      albums.where(
        (g) =>
            g.title.toLowerCase().contains(query) ||
            g.artistDisplay.toLowerCase().contains(query) ||
            g.tracks.any((t) => _matchesQuery(t, query)),
      ),
    );
  }

  /// Artists filtered by [searchQuery].
  List<LocalArtistGroup> get visibleArtists {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return artists;
    return List<LocalArtistGroup>.unmodifiable(
      artists.where(
        (g) =>
            g.name.toLowerCase().contains(query) ||
            g.tracks.any((t) => _matchesQuery(t, query)),
      ),
    );
  }

  /// Folders filtered by [searchQuery].
  List<LocalFolderGroup> get visibleFolders {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return folders;
    return List<LocalFolderGroup>.unmodifiable(
      folders.where(
        (g) =>
            g.name.toLowerCase().contains(query) ||
            g.fullPath.toLowerCase().contains(query) ||
            g.tracks.any((t) => _matchesQuery(t, query)),
      ),
    );
  }

  /// Deterministic case-insensitive A–Z comparator with empty-title safety
  /// and stable secondary ordering: Title -> Artist -> Album -> Track ID.
  static int compareByTitle(LocalTrackModel a, LocalTrackModel b) {
    final titleA = _normalizedSortKey(a.title);
    final titleB = _normalizedSortKey(b.title);
    if (titleA.isEmpty && titleB.isNotEmpty) return 1;
    if (titleA.isNotEmpty && titleB.isEmpty) return -1;
    final titleCmp = titleA.compareTo(titleB);
    if (titleCmp != 0) return titleCmp;

    final artistCmp = _normalizedSortKey(a.artist).compareTo(
      _normalizedSortKey(b.artist),
    );
    if (artistCmp != 0) return artistCmp;

    final albumCmp = _normalizedSortKey(a.album).compareTo(
      _normalizedSortKey(b.album),
    );
    if (albumCmp != 0) return albumCmp;

    return a.id.compareTo(b.id);
  }

  static String _normalizedSortKey(String? raw) {
    if (raw == null) return '';
    return raw.trim().replaceAll(_whitespaceRegex, ' ').toLowerCase();
  }

  static bool _matchesQuery(LocalTrackModel track, String query) {
    return track.title.toLowerCase().contains(query) ||
        track.artist.toLowerCase().contains(query) ||
        (track.album?.toLowerCase().contains(query) ?? false) ||
        track.fileName.toLowerCase().contains(query) ||
        (track.relativePath?.toLowerCase().contains(query) ?? false);
  }

  void _invalidateViewCaches() {
    _cachedVisibleTracks = null;
    _cachedVisibleRecentlyAddedTracks = null;
  }

  void _invalidateGroupCaches() {
    _cachedVisibleTracks = null;
    _cachedVisibleRecentlyAddedTracks = null;
    _cachedRecentlyAddedTracks = null;
    _cachedAlbums = null;
    _cachedArtists = null;
    _cachedFolders = null;
  }

  List<LocalAlbumGroup> _buildAlbumGroups() {
    if (_tracks.isEmpty) return const <LocalAlbumGroup>[];
    final grouped = <String, List<LocalTrackModel>>{};
    for (final track in _tracks) {
      final normAlbum = _normalizedSortKey(track.album);
      final key = (track.albumId != null && track.albumId! > 0)
          ? 'id:${track.albumId}'
          : (normAlbum.isNotEmpty ? 'name:$normAlbum' : 'unknown_album');
      grouped.putIfAbsent(key, () => <LocalTrackModel>[]).add(track);
    }

    final result = <LocalAlbumGroup>[];
    for (final entry in grouped.entries) {
      final list = List<LocalTrackModel>.from(entry.value)
        ..sort((a, b) {
          final tnA = a.trackNumber ?? 9999;
          final tnB = b.trackNumber ?? 9999;
          if (tnA != tnB) return tnA.compareTo(tnB);
          return compareByTitle(a, b);
        });
      final first = list.first;
      final displayTitle = (first.album != null && first.album!.trim().isNotEmpty)
          ? first.album!.trim()
          : 'Unknown Album';
      final distinctArtists = list
          .map((t) => _normalizedSortKey(t.artist))
          .where((a) => a.isNotEmpty)
          .toSet();
      final artistDisplay = distinctArtists.length > 1
          ? 'Various Artists'
          : (first.artist.trim().isNotEmpty
                ? first.artist.trim()
                : 'Unknown Artist');
      String? art;
      for (final t in list) {
        if (t.artworkPath != null && t.artworkPath!.trim().isNotEmpty) {
          art = t.artworkPath;
          break;
        }
      }
      result.add(
        LocalAlbumGroup(
          id: entry.key,
          title: displayTitle,
          artistDisplay: artistDisplay,
          albumId: first.albumId,
          artworkPath: art,
          tracks: List<LocalTrackModel>.unmodifiable(list),
        ),
      );
    }

    result.sort((a, b) {
      if (a.id == 'unknown_album' && b.id != 'unknown_album') return 1;
      if (b.id == 'unknown_album' && a.id != 'unknown_album') return -1;
      final cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    return List<LocalAlbumGroup>.unmodifiable(result);
  }

  List<LocalArtistGroup> _buildArtistGroups() {
    if (_tracks.isEmpty) return const <LocalArtistGroup>[];
    final grouped = <String, List<LocalTrackModel>>{};
    for (final track in _tracks) {
      final norm = _normalizedSortKey(track.artist);
      final key = norm.isNotEmpty ? norm : 'unknown artist';
      grouped.putIfAbsent(key, () => <LocalTrackModel>[]).add(track);
    }

    final result = <LocalArtistGroup>[];
    for (final entry in grouped.entries) {
      final list = List<LocalTrackModel>.from(entry.value)
        ..sort(compareByTitle);
      final first = list.first;
      final displayName = first.artist.trim().isNotEmpty
          ? first.artist.trim()
          : 'Unknown Artist';
      final albumKeys = list
          .map((t) => t.albumId != null && t.albumId! > 0
              ? 'id:${t.albumId}'
              : _normalizedSortKey(t.album))
          .where((k) => k.isNotEmpty)
          .toSet();
      String? art;
      for (final t in list) {
        if (t.artworkPath != null && t.artworkPath!.trim().isNotEmpty) {
          art = t.artworkPath;
          break;
        }
      }
      result.add(
        LocalArtistGroup(
          id: entry.key,
          name: displayName,
          artworkPath: art,
          tracks: List<LocalTrackModel>.unmodifiable(list),
          albumCount: albumKeys.length,
        ),
      );
    }

    result.sort((a, b) {
      if (a.id == 'unknown artist' && b.id != 'unknown artist') return 1;
      if (b.id == 'unknown artist' && a.id != 'unknown artist') return -1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return List<LocalArtistGroup>.unmodifiable(result);
  }

  List<LocalFolderGroup> _buildFolderGroups() {
    if (_tracks.isEmpty) return const <LocalFolderGroup>[];
    final grouped = <String, List<LocalTrackModel>>{};
    final displayPaths = <String, String>{};
    for (final track in _tracks) {
      final normalized = _normalizeFolderPath(track.relativePath);
      final key = normalized.toLowerCase();
      grouped.putIfAbsent(key, () => <LocalTrackModel>[]).add(track);
      displayPaths.putIfAbsent(key, () => normalized);
    }

    final result = <LocalFolderGroup>[];
    for (final entry in grouped.entries) {
      final list = List<LocalTrackModel>.from(entry.value)
        ..sort(compareByTitle);
      final fullPath = displayPaths[entry.key] ?? 'Device Storage';
      final segments = fullPath
          .split('/')
          .where((s) => s.trim().isNotEmpty)
          .toList(growable: false);
      final folderName = segments.isNotEmpty ? segments.last : 'Device Storage';
      String? art;
      for (final t in list) {
        if (t.artworkPath != null && t.artworkPath!.trim().isNotEmpty) {
          art = t.artworkPath;
          break;
        }
      }
      result.add(
        LocalFolderGroup(
          id: entry.key,
          name: folderName,
          fullPath: fullPath,
          artworkPath: art,
          tracks: List<LocalTrackModel>.unmodifiable(list),
        ),
      );
    }

    result.sort((a, b) {
      final cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return cmp != 0 ? cmp : a.fullPath.toLowerCase().compareTo(b.fullPath.toLowerCase());
    });
    return List<LocalFolderGroup>.unmodifiable(result);
  }

  static String _normalizeFolderPath(String? rawPath) {
    if (rawPath == null || rawPath.trim().isEmpty) return 'Device Storage';
    var cleaned = rawPath.trim().replaceAll('\\', '/');
    while (cleaned.startsWith('/')) {
      cleaned = cleaned.substring(1);
    }
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    return cleaned.isEmpty ? 'Device Storage' : cleaned;
  }

  /// Playable [TrackModel] list for the current visible/sorted view.
  List<TrackModel> get playableTracks => visibleTracks
      .where((t) => t.isAccessible)
      .map((t) => t.toTrackModel())
      .toList(growable: false);

  /// Device-only playlists created for local music.
  List<LocalPlaylistRecord> get localPlaylists =>
      List<LocalPlaylistRecord>.unmodifiable(_localPlaylists);

  /// Ordered, deduplicated favorited local track IDs.
  List<String> get favoriteTrackIds =>
      List<String>.unmodifiable(_favoriteTrackIds);

  /// Immutable favorited local tracks sorted deterministically A–Z.
  /// Preserves temporarily inaccessible tracks so user favorites are never lost.
  List<LocalTrackModel> get favoriteTracks {
    if (_favoriteTrackIds.isEmpty || _tracks.isEmpty) {
      return const <LocalTrackModel>[];
    }
    final favSet = _favoriteTrackIds.toSet();
    final matched = _tracks.where((t) => favSet.contains(t.id)).toList()
      ..sort(compareByTitle);
    return List<LocalTrackModel>.unmodifiable(matched);
  }

  /// Favorited local tracks filtered by [searchQuery].
  List<LocalTrackModel> get visibleFavoriteTracks {
    final query = _searchQuery.trim().toLowerCase();
    final favs = favoriteTracks;
    if (query.isEmpty) return favs;
    return List<LocalTrackModel>.unmodifiable(
      favs.where((t) => _matchesQuery(t, query)),
    );
  }

  /// Immutable newest-first recently played history entries.
  List<LocalRecentlyPlayedEntry> get recentlyPlayedEntries =>
      List<LocalRecentlyPlayedEntry>.unmodifiable(_recentlyPlayed);

  /// Immutable newest-first recently played local tracks (resolved from library).
  List<LocalTrackModel> get recentlyPlayedTracks {
    if (_recentlyPlayed.isEmpty || _tracks.isEmpty) {
      return const <LocalTrackModel>[];
    }
    final byId = <String, LocalTrackModel>{
      for (final track in _tracks) track.id: track,
    };
    final result = <LocalTrackModel>[];
    for (final entry in _recentlyPlayed) {
      final track = byId[entry.trackId];
      if (track != null) {
        result.add(track);
      }
    }
    return List<LocalTrackModel>.unmodifiable(result);
  }

  /// Recently played local tracks filtered by [searchQuery].
  List<LocalTrackModel> get visibleRecentlyPlayedTracks {
    final query = _searchQuery.trim().toLowerCase();
    final recent = recentlyPlayedTracks;
    if (query.isEmpty) return recent;
    return List<LocalTrackModel>.unmodifiable(
      recent.where((t) => _matchesQuery(t, query)),
    );
  }

  /// Returns whether [trackId] is currently marked as a local favorite.
  bool isFavorite(String trackId) {
    final cleaned = trackId.trim();
    if (cleaned.isEmpty) return false;
    return _favoriteTrackIds.contains(cleaned);
  }

  /// Adds [trackId] to local favorites (deduplicated) and persists atomically.
  Future<bool> addFavorite(String trackId) async {
    final cleaned = trackId.trim();
    if (cleaned.isEmpty) return false;
    if (_favoriteTrackIds.contains(cleaned)) return false;
    _favoriteTrackIds.add(cleaned);
    _safeNotify();
    await _persist();
    return true;
  }

  /// Removes [trackId] from local favorites and persists atomically.
  Future<bool> removeFavorite(String trackId) async {
    final cleaned = trackId.trim();
    if (cleaned.isEmpty) return false;
    final removed = _favoriteTrackIds.remove(cleaned);
    if (!removed) return false;
    _safeNotify();
    await _persist();
    return true;
  }

  /// Toggles favorite status for [trackId] and returns the new favorite state.
  Future<bool> toggleFavorite(String trackId) async {
    if (isFavorite(trackId)) {
      await removeFavorite(trackId);
      return false;
    } else {
      await addFavorite(trackId);
      return true;
    }
  }

  /// Records a genuine local playback event for [trackId], deduplicating by
  /// track ID, updating the latest timestamp, enforcing [maxRecentlyPlayedCount],
  /// and persisting asynchronously.
  Future<void> recordRecentlyPlayed(
    String trackId, {
    DateTime? playedAt,
  }) async {
    final cleaned = trackId.trim();
    if (cleaned.isEmpty || _isDisposed) return;
    // Only track local songs known to the local library.
    if (findById(cleaned) == null) return;

    final now = (playedAt ?? DateTime.now()).toUtc();
    if (_recentlyPlayed.isNotEmpty &&
        _recentlyPlayed.first.trackId == cleaned &&
        now.difference(_recentlyPlayed.first.playedAt).abs() <
            const Duration(seconds: 2)) {
      // Ignore duplicate consecutive emissions for the same playback start.
      return;
    }

    _recentlyPlayed.removeWhere((e) => e.trackId == cleaned);
    _recentlyPlayed.insert(
      0,
      LocalRecentlyPlayedEntry(trackId: cleaned, playedAt: now),
    );
    final limit = maxRecentlyPlayedCount.clamp(1, 500);
    if (_recentlyPlayed.length > limit) {
      _recentlyPlayed.removeRange(limit, _recentlyPlayed.length);
    }
    _safeNotify();
    await _persist();
  }

  /// Finds an imported local track by [trackId].
  LocalTrackModel? findById(String trackId) {
    for (final track in _tracks) {
      if (track.id == trackId) return track;
    }
    return null;
  }

  /// Loads the persisted local library from device storage.
  Future<void> loadLibrary({bool verifyAccessibility = true}) async {
    if (_isLoading) return;
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final snapshot = await _repository.loadLibrary(
        verifyAccessibility: verifyAccessibility,
      );
      _tracks
        ..clear()
        ..addAll(snapshot.tracks);
      _playlistTrackLinks
        ..clear()
        ..addAll(
          snapshot.playlistTrackLinks.map(
            (key, value) => MapEntry<String, List<String>>(
              key,
              List<String>.from(value),
            ),
          ),
        );
      _localPlaylists
        ..clear()
        ..addAll(snapshot.localPlaylists);
      _favoriteTrackIds
        ..clear()
        ..addAll(snapshot.favoriteTrackIds);
      _recentlyPlayed
        ..clear()
        ..addAll(snapshot.recentlyPlayed);
      _sortOption = snapshot.preferredSortOption;
      _invalidateGroupCaches();
      _hasLoaded = true;
    } catch (_) {
      _errorMessage = 'Unable to load your local music library.';
    } finally {
      _isLoading = false;
      _safeNotify();
    }

    // Lazily backfill missing/broken local artwork in small off-UI-thread
    // batches without blocking initial library rendering or playback.
    if (_hasLoaded && _tracks.isNotEmpty) {
      unawaited(backfillMissingArtwork());
    }
  }

  /// Lazily extracts and caches missing or missing-on-disk local track artwork
  /// in small batches (`batchSize = 20`) so existing libraries gain covers
  /// without triggering a full device rescan.
  Future<int> backfillMissingArtwork({int batchSize = 20}) async {
    if (_isBackfillingArtwork || _isDisposed || _tracks.isEmpty) return 0;
    _isBackfillingArtwork = true;
    var updatedCount = 0;

    try {
      final candidates = <LocalTrackModel>[];
      for (final track in _tracks) {
        if (!track.isAccessible) continue;
        final path = track.artworkPath?.trim();
        final hasValidFile =
            path != null &&
            path.isNotEmpty &&
            !kIsWeb &&
            await _isNonEmptyFile(path);
        if (!hasValidFile) {
          candidates.add(track);
        }
      }

      if (candidates.isEmpty) return 0;

      final safeBatch = batchSize.clamp(1, 50);
      for (var i = 0; i < candidates.length; i += safeBatch) {
        if (_isDisposed) break;
        final end = (i + safeBatch < candidates.length)
            ? i + safeBatch
            : candidates.length;
        final chunk = candidates.sublist(i, end);
        final resolved = await _repository.gateway.extractArtworkBatch(
          chunk
              .map(
                (t) => ArtworkExtractionRequest(uri: t.uri, albumId: t.albumId),
              )
              .toList(growable: false),
        );
        if (_isDisposed || resolved.isEmpty) continue;

        var chunkChanged = false;
        for (var idx = 0; idx < _tracks.length; idx++) {
          final current = _tracks[idx];
          final newPath = resolved[current.uri]?.trim();
          if (newPath != null &&
              newPath.isNotEmpty &&
              LocalAudioFormats.isSafeLocalUri(newPath) &&
              newPath != current.artworkPath) {
            _tracks[idx] = current.copyWith(artworkPath: newPath);
            updatedCount++;
            chunkChanged = true;
          }
        }
        if (chunkChanged) {
          _invalidateGroupCaches();
          _safeNotify();
        }
      }

      if (updatedCount > 0 && !_isDisposed) {
        await _persist();
      }
      return updatedCount;
    } catch (_) {
      return updatedCount;
    } finally {
      _isBackfillingArtwork = false;
    }
  }

  static Future<bool> _isNonEmptyFile(String path) async {
    try {
      final file = File(path);
      return await file.exists() && await file.length() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Automatically scans the device's Android MediaStore audio library and
  /// imports all newly discovered supported audio tracks without opening a
  /// manual file picker.
  ///
  /// Preserves existing tracks, playlists, and favorites while deduplicating
  /// by MediaStore ID, content URI, and file signature, and marks removed
  /// MediaStore files as inaccessible gracefully.
  Future<LocalImportResult> importSongs() async {
    if (!_hasLoaded) {
      await loadLibrary(verifyAccessibility: false);
    }
    if (_isImporting) {
      return const LocalImportResult(cancelled: true);
    }

    _isImporting = true;
    _errorMessage = null;
    _statusMessage = null;
    _scanProgress = const LocalScanProgress(
      phaseMessage: 'Scanning device audio...',
    );
    _safeNotify();

    try {
      final outcome = await _importService.scanAndImportDeviceAudio(
        existingTracks: List<LocalTrackModel>.unmodifiable(_tracks),
        onProgress: (progress) {
          _scanProgress = progress;
          _safeNotify();
        },
      );
      final result = outcome.result;
      _lastImportResult = result;

      var libraryChanged = false;

      if (outcome.reconciledExistingTracks.isNotEmpty) {
        for (var i = 0; i < _tracks.length; i++) {
          final updated = outcome.reconciledExistingTracks[_tracks[i].id];
          if (updated != null) {
            _tracks[i] = updated;
            libraryChanged = true;
          }
        }
      }

      // Mark previously imported MediaStore tracks that are no longer present
      // in MediaStore as inaccessible without deleting playlists or unrelated tracks.
      if (outcome.scanCompleted) {
        for (var i = 0; i < _tracks.length; i++) {
          final track = _tracks[i];
          if (track.mediaStoreId != null &&
              track.mediaStoreId! > 0 &&
              !outcome.discoveredMediaStoreIds.contains(track.mediaStoreId) &&
              !outcome.discoveredUris.contains(track.uri) &&
              track.isAccessible) {
            _tracks[i] = track.copyWith(isAccessible: false);
            libraryChanged = true;
          }
        }
      }

      if (result.importedTracks.isNotEmpty) {
        _tracks.insertAll(0, result.importedTracks);
        libraryChanged = true;
      }

      if (libraryChanged) {
        _invalidateGroupCaches();
        await _persist();
      }

      if (result.hasErrors) {
        _errorMessage = result.buildSummaryMessage();
      } else if (!result.cancelled) {
        _statusMessage = result.buildSummaryMessage();
      }
      return result;
    } finally {
      _isImporting = false;
      _safeNotify();
    }
  }

  /// Imports already-selected files (used for unit tests or external pickers).
  Future<LocalImportResult> importPickedFiles(
    List<PickedAudioFile> files, {
    DateTime? importedAt,
  }) async {
    final existingUris = _tracks.map((t) => t.uri).toSet();
    final existingSignatures = _tracks
        .where((t) => t.sizeBytes > 0)
        .map(
          (t) => LocalMusicImportService.buildFileSignature(
            fileName: t.fileName,
            sizeBytes: t.sizeBytes,
          ),
        )
        .toSet();

    final result = await _importService.processPickedFiles(
      pickedFiles: files,
      existingUris: existingUris,
      existingFileSignatures: existingSignatures,
      importedAt: importedAt,
    );

    if (result.importedTracks.isNotEmpty) {
      _tracks.insertAll(0, result.importedTracks);
      _invalidateGroupCaches();
      await _persist();
    }
    _hasLoaded = true;
    _safeNotify();
    return result;
  }

  /// Removes a song from the Cadence AI local library and from any local
  /// playlist references.
  ///
  /// IMPORTANT: Never deletes the original audio file from the user's device.
  Future<bool> removeTrack(String trackId) async {
    final index = _tracks.indexWhere((t) => t.id == trackId);
    if (index == -1) return false;

    final removed = _tracks.removeAt(index);
    _invalidateGroupCaches();
    for (final list in _playlistTrackLinks.values) {
      list.removeWhere((id) => id == trackId);
    }
    for (var i = 0; i < _localPlaylists.length; i++) {
      final pl = _localPlaylists[i];
      if (pl.trackIds.contains(trackId)) {
        _localPlaylists[i] = pl.copyWith(
          trackIds: pl.trackIds.where((id) => id != trackId).toList(),
          updatedAt: DateTime.now().toUtc(),
        );
      }
    }

    await _persist();

    // Release persistable URI permission & cached thumbnail only if no other
    // entry references the same URI/artwork.
    final stillReferencedUri = _tracks.any((t) => t.uri == removed.uri);
    final stillReferencedArt =
        removed.artworkPath != null &&
        _tracks.any((t) => t.artworkPath == removed.artworkPath);
    if (!stillReferencedUri || !stillReferencedArt) {
      unawaited(
        _repository.releaseRemovedTrackResources(
          uri: stillReferencedUri ? '' : removed.uri,
          artworkPath: stillReferencedArt ? null : removed.artworkPath,
        ),
      );
    }

    _safeNotify();
    return true;
  }

  /// Re-checks accessibility for all imported local files/URIs.
  Future<void> verifyAllTracksAccessible() async {
    if (_tracks.isEmpty) return;
    final accessibility = await _repository.checkAccessibilityBatch(
      _tracks.map((t) => t.uri).toList(growable: false),
    );
    var changed = false;
    for (var i = 0; i < _tracks.length; i++) {
      final current = _tracks[i];
      final next = accessibility[current.uri];
      if (next != null && next != current.isAccessible) {
        _tracks[i] = current.copyWith(isAccessible: next);
        changed = true;
      }
    }
    if (changed) {
      _invalidateGroupCaches();
      _safeNotify();
    }
  }

  /// Verifies a single track's readability right before starting playback,
  /// updating its in-memory status if the file was moved or deleted.
  Future<bool> ensureTrackAccessible(String trackId) async {
    final index = _tracks.indexWhere((t) => t.id == trackId);
    if (index == -1) return false;
    final track = _tracks[index];
    final readable = await _repository.isUriAccessible(track.uri);
    if (readable != track.isAccessible) {
      _tracks[index] = track.copyWith(isAccessible: readable);
      _invalidateGroupCaches();
      _safeNotify();
    }
    return readable;
  }

  /// Updates the cached duration of a local track once `just_audio` decodes
  /// exact duration (useful for formats whose container lacked duration tags).
  Future<void> syncDecodedDuration(String trackId, Duration duration) async {
    final ms = duration.inMilliseconds;
    if (ms <= 0) return;
    final index = _tracks.indexWhere((t) => t.id == trackId);
    if (index == -1) return;
    if ((_tracks[index].durationMs - ms).abs() < 1000) return;
    _tracks[index] = _tracks[index].copyWith(durationMs: ms);
    _invalidateGroupCaches();
    await _persist();
    _safeNotify();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _invalidateViewCaches();
    _safeNotify();
  }

  void setSortOption(LocalMusicSortOption option) {
    if (_sortOption == option) return;
    _sortOption = option;
    _invalidateViewCaches();
    _safeNotify();
    unawaited(_persist());
  }

  /// Waits for any in-flight persistence writes to finish cleanly.
  Future<void> flushPersistence() => _persistChain;

  void clearStatusBanner() {
    if (_statusMessage == null && _errorMessage == null) return;
    _statusMessage = null;
    _errorMessage = null;
    _safeNotify();
  }

  // ---------------------------------------------------------------------------
  // On-Device Playlist Integration (Local tracks are NEVER uploaded to MongoDB)
  // ---------------------------------------------------------------------------

  /// Returns all local tracks attached to [playlistId] (works for both
  /// backend-synced playlists and local-only playlists).
  List<LocalTrackModel> localTracksForPlaylist(String playlistId) {
    final localPlaylist = _findLocalPlaylist(playlistId);
    final ids = localPlaylist?.trackIds ??
        _playlistTrackLinks[playlistId] ??
        const <String>[];
    if (ids.isEmpty) return const <LocalTrackModel>[];

    final resolved = <LocalTrackModel>[];
    for (final id in ids) {
      final track = findById(id);
      if (track != null) {
        resolved.add(track);
      }
    }
    return List<LocalTrackModel>.unmodifiable(resolved);
  }

  /// Returns local tracks converted to [PlaylistTrackItem] for [playlistId].
  List<PlaylistTrackItem> localPlaylistTrackItems(String playlistId) {
    return localTracksForPlaylist(playlistId)
        .map((t) => t.toPlaylistTrackItem())
        .toList(growable: false);
  }

  /// Attaches a local track to any user playlist (stored strictly on-device).
  Future<bool> addLocalTrackToPlaylist({
    required String playlistId,
    required String localTrackId,
  }) async {
    if (findById(localTrackId) == null) return false;

    final localIdx = _localPlaylists.indexWhere((p) => p.id == playlistId);
    if (localIdx != -1) {
      final pl = _localPlaylists[localIdx];
      if (pl.trackIds.contains(localTrackId)) return true;
      _localPlaylists[localIdx] = pl.copyWith(
        trackIds: <String>[...pl.trackIds, localTrackId],
        updatedAt: DateTime.now().toUtc(),
      );
      await _persist();
      _safeNotify();
      return true;
    }

    final existing = _playlistTrackLinks.putIfAbsent(
      playlistId,
      () => <String>[],
    );
    if (existing.contains(localTrackId)) return true;
    existing.add(localTrackId);
    await _persist();
    _safeNotify();
    return true;
  }

  /// Removes a local track from a playlist's on-device link list.
  Future<bool> removeLocalTrackFromPlaylist({
    required String playlistId,
    required String localTrackId,
  }) async {
    final localIdx = _localPlaylists.indexWhere((p) => p.id == playlistId);
    if (localIdx != -1) {
      final pl = _localPlaylists[localIdx];
      if (!pl.trackIds.contains(localTrackId)) return false;
      _localPlaylists[localIdx] = pl.copyWith(
        trackIds: pl.trackIds.where((id) => id != localTrackId).toList(),
        updatedAt: DateTime.now().toUtc(),
      );
      await _persist();
      _safeNotify();
      return true;
    }

    final list = _playlistTrackLinks[playlistId];
    if (list == null || !list.remove(localTrackId)) return false;
    if (list.isEmpty) {
      _playlistTrackLinks.remove(playlistId);
    }
    await _persist();
    _safeNotify();
    return true;
  }

  /// Creates an on-device local playlist (works offline and without sign-in).
  Future<LocalPlaylistRecord> createLocalPlaylist({
    required String name,
    String? description,
    List<String> initialTrackIds = const <String>[],
  }) async {
    final now = DateTime.now().toUtc();
    final id = 'local_pl_${now.microsecondsSinceEpoch}';
    final validTrackIds = initialTrackIds
        .where((tid) => findById(tid) != null)
        .toList(growable: false);
    final record = LocalPlaylistRecord(
      id: id,
      name: name.trim().isNotEmpty ? name.trim() : 'Local Playlist',
      description: description?.trim(),
      trackIds: validTrackIds,
      createdAt: now,
      updatedAt: now,
    );
    _localPlaylists.insert(0, record);
    await _persist();
    _safeNotify();
    return record;
  }

  /// Deletes an on-device local playlist (never deletes original audio files).
  Future<bool> deleteLocalPlaylist(String playlistId) async {
    final removed = _localPlaylists.indexWhere((p) => p.id == playlistId);
    if (removed == -1) return false;
    _localPlaylists.removeAt(removed);
    await _persist();
    _safeNotify();
    return true;
  }

  bool isLocalPlaylistId(String playlistId) =>
      _findLocalPlaylist(playlistId) != null;

  PlaylistDetailsPayload? buildLocalPlaylistDetails(String playlistId) {
    final record = _findLocalPlaylist(playlistId);
    if (record == null) return null;
    final items = localPlaylistTrackItems(playlistId);
    final totalDuration = items.fold<int>(
      0,
      (sum, t) => sum + t.durationSeconds,
    );
    return PlaylistDetailsPayload(
      playlist: record.toPlaylistModel(totalDurationSeconds: totalDuration),
      tracks: items,
      canEdit: true,
      totalDurationSeconds: totalDuration,
    );
  }

  LocalPlaylistRecord? _findLocalPlaylist(String playlistId) {
    for (final pl in _localPlaylists) {
      if (pl.id == playlistId) return pl;
    }
    return null;
  }

  Future<void> _persist() {
    final snapshot = LocalLibrarySnapshot(
      tracks: List<LocalTrackModel>.unmodifiable(_tracks),
      playlistTrackLinks: _playlistTrackLinks.map(
        (k, v) => MapEntry<String, List<String>>(
          k,
          List<String>.unmodifiable(v),
        ),
      ),
      localPlaylists: List<LocalPlaylistRecord>.unmodifiable(_localPlaylists),
      preferredSortOption: _sortOption,
      favoriteTrackIds: List<String>.unmodifiable(_favoriteTrackIds),
      recentlyPlayed: List<LocalRecentlyPlayedEntry>.unmodifiable(
        _recentlyPlayed,
      ),
    );
    _persistChain = _persistChain
        .catchError((_) {})
        .then((_) => _repository.saveLibrary(snapshot));
    return _persistChain;
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
