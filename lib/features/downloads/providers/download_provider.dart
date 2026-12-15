import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../../music_player/models/track_model.dart';
import '../models/download_model.dart';
import '../repositories/download_repository.dart';
import '../services/download_service.dart';

/// Manages real offline audio downloads, local device storage accounting,
/// progress tracking, cancellation, retry, removal, filtering, and backend
/// metadata synchronization (SRS FR-DL-01, FR-DL-02, NFR-REL-03).
class DownloadProvider extends ChangeNotifier {
  DownloadProvider({
    DownloadRepository? repository,
    this.readAccessToken,
    this.readDefaultQuality,
  }) : _repository = repository ?? DownloadRepository();

  final DownloadRepository _repository;
  final Future<String?> Function()? readAccessToken;
  final String Function()? readDefaultQuality;

  List<DownloadModel> _downloads = const <DownloadModel>[];
  List<DownloadableTrackOption> _availableTracks =
      const <DownloadableTrackOption>[];
  DownloadCategory? _selectedCategory;
  DownloadSortOrder _sortOrder = DownloadSortOrder.size;
  String _searchQuery = '';
  bool _offlineOnlyMode = false;
  bool _wifiOnlyDownloads = true;
  int _cacheLimitMb = LocalVaultManifest.defaultCacheLimitMb;
  bool _isLoading = false;
  bool _isVerifying = false;
  bool _hasLoadedOnce = false;
  bool _isOfflineFallback = false;
  String? _errorMessage;
  String? _statusMessage;
  VaultStorageSnapshot _storageSnapshot = const VaultStorageSnapshot();
  bool _isDisposed = false;

  List<DownloadModel> get downloads =>
      List<DownloadModel>.unmodifiable(_downloads);
  List<DownloadableTrackOption> get availableTracks {
    final downloadedIds = _downloads
        .where((item) => item.isCompleted || item.isActive)
        .map((item) => item.trackId)
        .toSet();
    return _availableTracks
        .where((track) => !downloadedIds.contains(track.trackId))
        .toList(growable: false);
  }

  DownloadCategory? get selectedCategory => _selectedCategory;
  DownloadSortOrder get sortOrder => _sortOrder;
  String get searchQuery => _searchQuery;
  bool get offlineOnlyMode => _offlineOnlyMode;
  bool get wifiOnlyDownloads => _wifiOnlyDownloads;
  int get cacheLimitMb => _cacheLimitMb;
  int get cacheLimitBytes => _cacheLimitMb * 1024 * 1024;
  bool get isLoading => _isLoading;
  bool get isVerifying => _isVerifying;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isOfflineFallback => _isOfflineFallback;
  String? get errorMessage => _errorMessage;
  String? get statusMessage => _statusMessage;
  VaultStorageSnapshot get storageSnapshot => _storageSnapshot;
  int get tempOrOrphanBytes => _storageSnapshot.tempOrOrphanBytes;
  int get appCacheBytes => _storageSnapshot.appCacheBytes;
  int get totalCacheBytes => _storageSnapshot.totalCacheBytes;
  int get manifestBytes => _storageSnapshot.manifestBytes;
  int get verifiedAudioCount => _storageSnapshot.verifiedAudioCount;
  int get verifiedStemCount => _storageSnapshot.verifiedStemCount;
  int get orphanFileCount => _storageSnapshot.orphanFileCount;
  int get corruptedCount => _storageSnapshot.corruptedFileCount;
  int get totalVaultDiskBytes => _storageSnapshot.totalVaultDiskBytes;
  DateTime? get lastVerifiedAt => _storageSnapshot.lastVerifiedAt;

  /// Verified completed local downloads ready for offline playback.
  List<DownloadModel> get completedDownloads =>
      _downloads.where((item) => item.canPlayOffline).toList(growable: false);

  /// In-progress, queued, failed, or cancelled download tasks.
  List<DownloadModel> get activeDownloads =>
      _downloads.where((item) => !item.canPlayOffline).toList(growable: false);

  int get completedCount => completedDownloads.length;
  int get activeTransferCount =>
      _downloads.where((item) => item.isActive).length;
  int get failedCount => _downloads.where((item) => item.isFailed).length;

  /// Total real bytes stored on device across verified completed downloads.
  int get totalStorageBytes =>
      completedDownloads.fold<int>(0, (sum, item) => sum + item.sizeBytes);

  /// Real bytes occupied by downloaded tracks, playlists, and albums.
  int get audioStorageBytes => completedDownloads
      .where((item) => item.category != DownloadCategory.stem)
      .fold<int>(0, (sum, item) => sum + item.sizeBytes);

  /// Real bytes occupied by downloaded AI Studio stems.
  int get stemStorageBytes => completedDownloads
      .where((item) => item.category == DownloadCategory.stem)
      .fold<int>(0, (sum, item) => sum + item.sizeBytes);

  Map<DownloadCategory, int> get categoryCounts {
    final counts = <DownloadCategory, int>{
      for (final category in DownloadCategory.values) category: 0,
    };
    for (final item in _downloads) {
      counts[item.category] = (counts[item.category] ?? 0) + 1;
    }
    return counts;
  }

  /// Filtered and sorted downloads for the main list view.
  List<DownloadModel> get filteredCompletedDownloads =>
      _applyFilterAndSort(completedDownloads);

  List<DownloadModel> get filteredActiveDownloads =>
      _applyFilterAndSort(activeDownloads);

  List<DownloadModel> _applyFilterAndSort(List<DownloadModel> source) {
    final needle = _searchQuery.trim().toLowerCase();
    final filtered = source.where((item) {
      if (_selectedCategory != null && item.category != _selectedCategory) {
        return false;
      }
      if (needle.isNotEmpty) {
        final inTitle = item.title.toLowerCase().contains(needle);
        final inArtist = item.artistName.toLowerCase().contains(needle);
        final inAlbum =
            item.albumTitle?.toLowerCase().contains(needle) ?? false;
        if (!inTitle && !inArtist && !inAlbum) return false;
      }
      return true;
    }).toList();

    switch (_sortOrder) {
      case DownloadSortOrder.size:
        filtered.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
      case DownloadSortOrder.title:
        filtered.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case DownloadSortOrder.recent:
        filtered.sort((a, b) {
          final bDate = b.downloadedAt ?? b.updatedAt ?? DateTime(1970);
          final aDate = a.downloadedAt ?? a.updatedAt ?? DateTime(1970);
          return bDate.compareTo(aDate);
        });
    }
    return filtered;
  }

  bool isTrackDownloaded(String trackId) {
    return _downloads.any(
      (item) => item.trackId == trackId && item.canPlayOffline,
    );
  }

  DownloadModel? findByTrackId(String trackId) {
    for (final item in _downloads) {
      if (item.trackId == trackId) return item;
    }
    return null;
  }

  /// Returns an offline `file://` [TrackModel] when [trackId] is verified on
  /// local storage, or `null` otherwise.
  TrackModel? getLocalTrackIfReady(String trackId) {
    final item = findByTrackId(trackId);
    if (item == null || !item.canPlayOffline) return null;
    return item.toOfflineTrackModel();
  }

  Future<String?> _getToken() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  /// Loads local verified downloads and optionally merges synced metadata from
  /// `GET /api/v1/downloads`.
  Future<void> loadDownloads() async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final token = await _getToken();
      final result = await _repository.loadVault(accessToken: token);
      _downloads = result.downloads;
      _availableTracks = result.availableTracks;
      _offlineOnlyMode = result.offlineOnlyMode;
      _wifiOnlyDownloads = result.wifiOnlyDownloads;
      _cacheLimitMb = result.cacheLimitMb;
      _isOfflineFallback = result.isOfflineFallback;
      if (result.warningMessage != null && result.warningMessage!.isNotEmpty) {
        _statusMessage = result.warningMessage;
      }
      _storageSnapshot = await _repository.computeStorageSnapshot(
        _downloads,
        verifiedAt: DateTime.now().toUtc(),
      );
      _hasLoadedOnce = true;
    } catch (e) {
      _errorMessage = 'Failed to load offline downloads: $e';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  /// Starts a real HTTP streaming download to local device storage, enforcing
  /// FR-DL-01 eligibility on the backend when signed in and updating live
  /// byte-level progress (`0.0..1.0`).
  Future<bool> startDownload(
    TrackModel track, {
    String? quality,
    DownloadCategory category = DownloadCategory.track,
  }) async {
    if (_offlineOnlyMode) {
      _errorMessage =
          'Offline-Only Mode is enabled. Turn it off to download new audio.';
      _safeNotify();
      return false;
    }

    _errorMessage = null;
    _statusMessage = null;
    final resolvedQuality = quality ?? readDefaultQuality?.call() ?? 'lossless';
    final token = await _getToken();

    DownloadModel prepared;
    try {
      prepared = await _repository.prepareDownload(
        track: track,
        quality: resolvedQuality,
        category: category,
        accessToken: token,
      );
    } on NetworkException catch (e) {
      _errorMessage = e.code == 'download_not_permitted'
          ? e.message
          : 'Could not start download for "${track.title}": ${e.message}';
      _upsertInMemory(
        DownloadModel(
          trackId: track.id,
          title: track.title,
          artistId: track.artistId,
          artistName: track.artistName,
          albumId: track.albumId,
          albumTitle: track.albumTitle,
          artworkUrl: track.artworkUrl,
          remoteAudioUrl: track.audioUrl,
          localPath: '',
          durationSeconds: track.durationSeconds,
          language: track.language,
          quality: resolvedQuality,
          category: category,
          status: DownloadStatus.failed,
          errorMessage: e.message,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      await _persistState();
      _safeNotify();
      return false;
    } catch (e) {
      _errorMessage = 'Could not start download for "${track.title}": $e';
      _safeNotify();
      return false;
    }

    _upsertInMemory(prepared);
    await _persistState();
    _safeNotify();

    var lastProgressNotifyMs = 0;
    try {
      final localResult = await _repository.executeLocalDownload(
        item: prepared,
        accessToken: token,
        onProgress: (downloadedBytes, totalBytes, progress) {
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          if (progress < 1.0 && nowMs - lastProgressNotifyMs < 60) {
            return;
          }
          lastProgressNotifyMs = nowMs;
          final current = findByTrackId(track.id);
          if (current == null || current.status == DownloadStatus.cancelled) {
            return;
          }
          _upsertInMemory(
            current.copyWith(
              status: DownloadStatus.downloading,
              progress: progress,
              downloadedBytes: downloadedBytes,
              sizeBytes: totalBytes > 0 ? totalBytes : downloadedBytes,
              clearErrorMessage: true,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
          _safeNotify();
        },
      );

      final now = DateTime.now().toUtc();
      final completed = prepared.copyWith(
        localPath: localResult.localPath,
        status: DownloadStatus.completed,
        progress: 1.0,
        downloadedBytes: localResult.sizeBytes,
        sizeBytes: localResult.sizeBytes,
        sha256Checksum: localResult.sha256Checksum,
        downloadedAt: now,
        updatedAt: now,
        isVerifiedLocally: true,
        clearErrorMessage: true,
      );
      _upsertInMemory(completed);
      await _persistState();
      _storageSnapshot = await _repository.computeStorageSnapshot(
        _downloads,
        verifiedAt: now,
      );
      await _repository.syncStatusBestEffort(
        accessToken: token,
        trackId: track.id,
        status: DownloadStatus.completed,
        sizeBytes: localResult.sizeBytes,
        quality: resolvedQuality,
      );
      _statusMessage = 'Downloaded "${track.title}" for offline playback.';
      _safeNotify();
      return true;
    } on DownloadCancelledException {
      final current = findByTrackId(track.id);
      if (current != null) {
        _upsertInMemory(
          current.copyWith(
            status: DownloadStatus.cancelled,
            progress: 0.0,
            downloadedBytes: 0,
            isVerifiedLocally: false,
            errorMessage: 'Download cancelled.',
            updatedAt: DateTime.now().toUtc(),
          ),
        );
        await _persistState();
        await _repository.syncStatusBestEffort(
          accessToken: token,
          trackId: track.id,
          status: DownloadStatus.cancelled,
          sizeBytes: 0,
          quality: resolvedQuality,
        );
      }
      _statusMessage = 'Cancelled download for "${track.title}".';
      _safeNotify();
      return false;
    } catch (e) {
      final message = e is NetworkException ? e.message : e.toString();
      final current = findByTrackId(track.id);
      if (current != null) {
        _upsertInMemory(
          current.copyWith(
            status: DownloadStatus.failed,
            isVerifiedLocally: false,
            errorMessage: message,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
        await _persistState();
        await _repository.syncStatusBestEffort(
          accessToken: token,
          trackId: track.id,
          status: DownloadStatus.failed,
          sizeBytes: 0,
          quality: resolvedQuality,
        );
      }
      _errorMessage = 'Download failed for "${track.title}": $message';
      _safeNotify();
      return false;
    }
  }

  /// Cancels an active in-flight download task and deletes any partial file.
  Future<void> cancelDownload(String trackId) async {
    await _repository.cancelActiveDownload(trackId);
    final existing = findByTrackId(trackId);
    if (existing != null) {
      _upsertInMemory(
        existing.copyWith(
          status: DownloadStatus.cancelled,
          progress: 0.0,
          downloadedBytes: 0,
          isVerifiedLocally: false,
          errorMessage: 'Download cancelled.',
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      await _persistState();
      final token = await _getToken();
      await _repository.syncStatusBestEffort(
        accessToken: token,
        trackId: trackId,
        status: DownloadStatus.cancelled,
        sizeBytes: 0,
        quality: existing.quality,
      );
      _statusMessage = 'Cancelled "${existing.title}".';
      _safeNotify();
    }
  }

  /// Retries a queued, failed, or cancelled download task.
  Future<bool> retryDownload(String trackId) async {
    final existing = findByTrackId(trackId);
    if (existing == null) return false;
    final track = TrackModel(
      id: existing.trackId,
      title: existing.title,
      artistId: existing.artistId,
      artistName: existing.artistName,
      albumId: existing.albumId,
      albumTitle: existing.albumTitle,
      audioUrl: existing.remoteAudioUrl,
      artworkUrl: existing.artworkUrl,
      durationSeconds: existing.durationSeconds,
      language: existing.language,
    );
    return startDownload(
      track,
      quality: existing.quality,
      category: existing.category,
    );
  }

  /// Removes a single download from local device storage and syncs deletion.
  Future<void> removeDownload(String trackId) async {
    final existing = findByTrackId(trackId);
    if (existing == null) return;
    _errorMessage = null;
    final token = await _getToken();
    await _repository.removeDownload(item: existing, accessToken: token);
    _downloads = _downloads
        .where((item) => item.trackId != trackId)
        .toList(growable: false);
    await _persistState();
    _storageSnapshot = await _repository.computeStorageSnapshot(
      _downloads,
      verifiedAt: _storageSnapshot.lastVerifiedAt,
    );
    _statusMessage = 'Removed "${existing.title}" from local storage.';
    _safeNotify();
  }

  /// Deletes all locally stored offline files and clears remote download
  /// metadata records. Callers MUST show explicit confirmation first (SRS BR).
  Future<void> clearAllDownloads() async {
    _errorMessage = null;
    await _repository.clearLocalFilesOnly();
    _downloads = const <DownloadModel>[];
    await _persistState();
    _storageSnapshot = await _repository.computeStorageSnapshot(
      _downloads,
      verifiedAt: DateTime.now().toUtc(),
    );
    _statusMessage = 'Cleared all offline downloads from this device.';
    _safeNotify();

    if (!_offlineOnlyMode) {
      final token = await _getToken();
      await _repository.clearRemoteMetadataBestEffort(accessToken: token);
    }
  }

  /// Re-checks every downloaded file on disk (path confinement + byte length +
  /// SHA-256 digest) and refreshes real vault storage telemetry.
  Future<void> verifyLocalVault() async {
    _isVerifying = true;
    _errorMessage = null;
    _safeNotify();
    try {
      final verified = <DownloadModel>[];
      var issuesCount = 0;
      for (final item in _downloads) {
        final checked = await _repository.verifySingleItem(item);
        if (item.isCompleted && !checked.canPlayOffline) {
          issuesCount++;
        }
        verified.add(checked);
      }
      _downloads = verified;
      await _persistState();
      _storageSnapshot = await _repository.computeStorageSnapshot(
        _downloads,
        verifiedAt: DateTime.now().toUtc(),
      );
      _statusMessage = issuesCount == 0
          ? 'SHA-256 verified $completedCount local ${completedCount == 1 ? 'file' : 'files'} on device storage.'
          : '$issuesCount ${issuesCount == 1 ? 'file failed' : 'files failed'} local integrity checks and need re-downloading.';
    } finally {
      _isVerifying = false;
      _safeNotify();
    }
  }

  /// Deletes stale partial (`.part`) or untracked orphaned files inside the
  /// app-private offline vault and updates real storage accounting.
  Future<int> purgeTempAndOrphanedFiles() async {
    final reclaimed = await _repository.purgeOrphanedFiles(_downloads);
    _storageSnapshot = await _repository.computeStorageSnapshot(
      _downloads,
      verifiedAt: DateTime.now().toUtc(),
    );
    _statusMessage = reclaimed > 0
        ? 'Cleaned stale temporary files from local vault.'
        : 'No stale temporary or orphaned files found in vault.';
    _safeNotify();
    return reclaimed;
  }

  Future<void> setOfflineOnlyMode(bool enabled) async {
    if (_offlineOnlyMode == enabled) return;
    _offlineOnlyMode = enabled;
    _statusMessage = enabled
        ? 'Offline-Only Mode enabled. Playback will use verified local files.'
        : 'Offline-Only Mode disabled. Network streaming & sync restored.';
    await _persistState();
    _safeNotify();
  }

  /// Deletes ONLY downloaded AI Studio stems from local device storage and
  /// syncs removals best-effort without affecting music tracks/albums.
  Future<int> clearStemsOnly() async {
    final stems = _downloads
        .where((item) => item.category == DownloadCategory.stem)
        .toList(growable: false);
    if (stems.isEmpty) {
      _statusMessage = 'No downloaded AI stems found on this device.';
      _safeNotify();
      return 0;
    }

    _errorMessage = null;
    final token = _offlineOnlyMode ? null : await _getToken();
    for (final stem in stems) {
      await _repository.removeDownload(item: stem, accessToken: token);
    }
    _downloads = _downloads
        .where((item) => item.category != DownloadCategory.stem)
        .toList(growable: false);
    await _persistState();
    _storageSnapshot = await _repository.computeStorageSnapshot(
      _downloads,
      verifiedAt: DateTime.now().toUtc(),
    );
    _statusMessage =
        'Removed ${stems.length} downloaded AI ${stems.length == 1 ? 'stem' : 'stems'} from local storage.';
    _safeNotify();
    return stems.length;
  }

  /// Updates the user-configured local offline storage budget (256 MB – 20 GB).
  Future<void> setCacheLimitMb(int limitMb) async {
    final clamped = limitMb.clamp(
      LocalVaultManifest.minCacheLimitMb,
      LocalVaultManifest.maxCacheLimitMb,
    );
    if (_cacheLimitMb == clamped) return;
    _cacheLimitMb = clamped;
    await _persistState();
    _safeNotify();
  }

  /// Resets local storage policy controls (Wi-Fi Only, Offline-Only Mode,
  /// storage budget) back to safe defaults without deleting downloaded files.
  Future<void> resetStoragePreferences() async {
    _offlineOnlyMode = false;
    _wifiOnlyDownloads = true;
    _cacheLimitMb = LocalVaultManifest.defaultCacheLimitMb;
    await _persistState();
    _statusMessage = 'Reset offline & storage preferences to defaults.';
    _safeNotify();
  }

  Future<void> setWifiOnlyDownloads(bool enabled) async {
    if (_wifiOnlyDownloads == enabled) return;
    _wifiOnlyDownloads = enabled;
    await _persistState();
    _safeNotify();
  }

  void setSelectedCategory(DownloadCategory? category) {
    if (_selectedCategory == category) return;
    _selectedCategory = category;
    _safeNotify();
  }

  void setSortOrder(DownloadSortOrder order) {
    if (_sortOrder == order) return;
    _sortOrder = order;
    _safeNotify();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _safeNotify();
  }

  void clearMessages() {
    if (_errorMessage == null && _statusMessage == null) return;
    _errorMessage = null;
    _statusMessage = null;
    _safeNotify();
  }

  void _upsertInMemory(DownloadModel item) {
    final next = List<DownloadModel>.from(_downloads);
    final idx = next.indexWhere((existing) => existing.trackId == item.trackId);
    if (idx >= 0) {
      next[idx] = item;
    } else {
      next.insert(0, item);
    }
    _downloads = next;
  }

  Future<void> _persistState() async {
    try {
      await _repository.persistManifest(
        items: _downloads,
        offlineOnlyMode: _offlineOnlyMode,
        wifiOnlyDownloads: _wifiOnlyDownloads,
        cacheLimitMb: _cacheLimitMb,
      );
    } catch (_) {
      // Avoid crashing UI on transient storage errors.
    }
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
