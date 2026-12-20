import 'dart:async';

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
  }) : _repository = repository ?? LocalMusicRepository(),
       _importService =
           importService ??
           LocalMusicImportService(
             gateway: (repository ?? LocalMusicRepository()).gateway,
           );

  final LocalMusicRepository _repository;
  final LocalMusicImportService _importService;

  final List<LocalTrackModel> _tracks = <LocalTrackModel>[];
  final Map<String, List<String>> _playlistTrackLinks =
      <String, List<String>>{};
  final List<LocalPlaylistRecord> _localPlaylists = <LocalPlaylistRecord>[];

  LocalMusicSortOption _sortOption = LocalMusicSortOption.recentlyAdded;
  String _searchQuery = '';
  bool _isLoading = false;
  bool _isImporting = false;
  bool _hasLoaded = false;
  LocalScanProgress? _scanProgress;
  LocalImportResult? _lastImportResult;
  String? _statusMessage;
  String? _errorMessage;
  bool _isDisposed = false;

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

  /// Up to 8 most recently imported tracks.
  List<LocalTrackModel> get recentlyAddedTracks {
    if (_tracks.isEmpty) return const <LocalTrackModel>[];
    final sorted = List<LocalTrackModel>.from(_tracks)
      ..sort((a, b) => b.importedAt.compareTo(a.importedAt));
    return List<LocalTrackModel>.unmodifiable(sorted.take(8));
  }

  /// Tracks filtered by [searchQuery] and ordered by [sortOption].
  List<LocalTrackModel> get visibleTracks {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = query.isEmpty
        ? List<LocalTrackModel>.from(_tracks)
        : _tracks.where((track) {
            return track.title.toLowerCase().contains(query) ||
                track.artist.toLowerCase().contains(query) ||
                (track.album?.toLowerCase().contains(query) ?? false) ||
                track.fileName.toLowerCase().contains(query);
          }).toList();

    switch (_sortOption) {
      case LocalMusicSortOption.recentlyAdded:
        filtered.sort((a, b) => b.importedAt.compareTo(a.importedAt));
      case LocalMusicSortOption.title:
        filtered.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case LocalMusicSortOption.artist:
        filtered.sort((a, b) {
          final cmp = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
          return cmp != 0
              ? cmp
              : a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
      case LocalMusicSortOption.album:
        filtered.sort((a, b) {
          final albumA = (a.album ?? '').toLowerCase();
          final albumB = (b.album ?? '').toLowerCase();
          if (albumA.isEmpty && albumB.isNotEmpty) return 1;
          if (albumA.isNotEmpty && albumB.isEmpty) return -1;
          final cmp = albumA.compareTo(albumB);
          if (cmp != 0) return cmp;
          final trackA = a.trackNumber ?? 9999;
          final trackB = b.trackNumber ?? 9999;
          if (trackA != trackB) return trackA.compareTo(trackB);
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
    }

    return List<LocalTrackModel>.unmodifiable(filtered);
  }

  /// Playable [TrackModel] list for the current visible/sorted view.
  List<TrackModel> get playableTracks => visibleTracks
      .where((t) => t.isAccessible)
      .map((t) => t.toTrackModel())
      .toList(growable: false);

  /// Device-only playlists created for local music.
  List<LocalPlaylistRecord> get localPlaylists =>
      List<LocalPlaylistRecord>.unmodifiable(_localPlaylists);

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
      _hasLoaded = true;
    } catch (_) {
      _errorMessage = 'Unable to load your local music library.';
    } finally {
      _isLoading = false;
      _safeNotify();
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
    await _persist();
    _safeNotify();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _safeNotify();
  }

  void setSortOption(LocalMusicSortOption option) {
    if (_sortOption == option) return;
    _sortOption = option;
    _safeNotify();
  }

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
    return _repository.saveLibrary(
      LocalLibrarySnapshot(
        tracks: List<LocalTrackModel>.unmodifiable(_tracks),
        playlistTrackLinks: _playlistTrackLinks.map(
          (k, v) => MapEntry<String, List<String>>(
            k,
            List<String>.unmodifiable(v),
          ),
        ),
        localPlaylists: List<LocalPlaylistRecord>.unmodifiable(_localPlaylists),
      ),
    );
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
