import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../../music_player/models/track_model.dart';
import '../models/download_model.dart';
import '../services/download_service.dart';

/// Aggregated offline vault state returned by [DownloadRepository.loadVault].
class DownloadVaultLoadResult {
  const DownloadVaultLoadResult({
    required this.downloads,
    this.availableTracks = const <DownloadableTrackOption>[],
    this.offlineOnlyMode = false,
    this.wifiOnlyDownloads = true,
    this.cacheLimitMb = LocalVaultManifest.defaultCacheLimitMb,
    this.isOfflineFallback = false,
    this.warningMessage,
  });

  final List<DownloadModel> downloads;
  final List<DownloadableTrackOption> availableTracks;
  final bool offlineOnlyMode;
  final bool wifiOnlyDownloads;
  final int cacheLimitMb;
  final bool isOfflineFallback;
  final String? warningMessage;
}

/// Repository coordinating local device offline storage with optional
/// authenticated Dart backend metadata & FR-DL-01 eligibility sync.
class DownloadRepository {
  DownloadRepository({DownloadService? service})
    : _service = service ?? DownloadService();

  final DownloadService _service;

  DownloadService get service => _service;

  /// Backwards-compatible accessor returning locally verified downloads.
  Future<List<DownloadModel>> getDownloadedTracks({String? accessToken}) async {
    final result = await loadVault(accessToken: accessToken);
    return result.downloads;
  }

  /// Loads locally stored offline downloads, verifies real files on disk, and
  /// (when signed in and not in Offline-Only Mode) merges synced metadata and
  /// downloadable catalog tracks from `GET /api/v1/downloads`.
  Future<DownloadVaultLoadResult> loadVault({
    String? accessToken,
    bool? overrideOfflineOnlyMode,
  }) async {
    final manifest = await _service.readLocalManifest();
    final offlineOnly = overrideOfflineOnlyMode ?? manifest.offlineOnlyMode;

    // Verify every local item against actual device storage so the UI never
    // reports missing files as ready offline (SRS §7.1, NFR-REL-03).
    final reconciledLocal = <String, DownloadModel>{};
    for (final item in manifest.items) {
      if (item.trackId.isEmpty) continue;
      final verified = await _reconcileLocalItem(item);
      reconciledLocal[verified.trackId] = verified;
    }

    var availableTracks = const <DownloadableTrackOption>[];
    var isOfflineFallback = false;
    String? warningMessage;

    final hasToken = accessToken != null && accessToken.trim().isNotEmpty;
    if (hasToken && !offlineOnly) {
      try {
        final remote = await _service.fetchRemoteDownloads(
          accessToken: accessToken,
        );
        availableTracks = remote.availableTracks;

        for (final remoteItem in remote.items) {
          if (remoteItem.trackId.isEmpty) continue;
          final local = reconciledLocal[remoteItem.trackId];
          if (local == null) {
            // Synced metadata from another session whose audio binary has not
            // yet been downloaded onto this device.
            reconciledLocal[remoteItem.trackId] = remoteItem.copyWith(
              localPath: '',
              status: DownloadStatus.queued,
              progress: 0.0,
              downloadedBytes: 0,
              isVerifiedLocally: false,
            );
          } else {
            // Preserve local file verification/progress while refreshing metadata.
            reconciledLocal[remoteItem.trackId] = local.copyWith(
              title: remoteItem.title.isNotEmpty ? remoteItem.title : null,
              artistName: remoteItem.artistName.isNotEmpty
                  ? remoteItem.artistName
                  : null,
              albumTitle: remoteItem.albumTitle ?? local.albumTitle,
              artworkUrl: remoteItem.artworkUrl ?? local.artworkUrl,
              remoteAudioUrl: remoteItem.remoteAudioUrl.isNotEmpty
                  ? remoteItem.remoteAudioUrl
                  : null,
              durationSeconds: remoteItem.durationSeconds > 0
                  ? remoteItem.durationSeconds
                  : null,
            );
          }
        }
      } on UnauthorizedNetworkException {
        warningMessage =
            'Session expired. Showing locally stored downloads only.';
      } on NetworkException catch (e) {
        isOfflineFallback = true;
        warningMessage =
            'Offline mode active: showing verified local files (${e.message}).';
      } catch (e) {
        isOfflineFallback = true;
        AppLogger.warning(
          'Remote download sync unavailable, falling back to local vault: $e',
          tag: 'DownloadRepository',
        );
      }
    }

    final mergedList = reconciledLocal.values.toList();
    mergedList.sort((a, b) {
      final bTime = b.updatedAt ?? b.downloadedAt ?? DateTime(1970);
      final aTime = a.updatedAt ?? a.downloadedAt ?? DateTime(1970);
      return bTime.compareTo(aTime);
    });

    await _service.writeLocalManifest(
      LocalVaultManifest(
        items: mergedList,
        offlineOnlyMode: offlineOnly,
        wifiOnlyDownloads: manifest.wifiOnlyDownloads,
        cacheLimitMb: manifest.cacheLimitMb,
      ),
    );

    return DownloadVaultLoadResult(
      downloads: mergedList,
      availableTracks: availableTracks,
      offlineOnlyMode: offlineOnly,
      wifiOnlyDownloads: manifest.wifiOnlyDownloads,
      cacheLimitMb: manifest.cacheLimitMb,
      isOfflineFallback: isOfflineFallback,
      warningMessage: warningMessage,
    );
  }

  /// Registers eligibility with backend (when signed in, enforcing FR-DL-01)
  /// and resolves the canonical download URL before streaming audio locally.
  Future<DownloadModel> prepareDownload({
    required TrackModel track,
    required String quality,
    required DownloadCategory category,
    String? accessToken,
  }) async {
    final now = DateTime.now().toUtc();
    if (accessToken != null && accessToken.trim().isNotEmpty) {
      final registered = await _service.registerRemoteDownload(
        accessToken: accessToken,
        trackId: track.id,
        quality: quality,
        category: category,
      );
      return registered.copyWith(
        remoteAudioUrl: registered.remoteAudioUrl.isNotEmpty
            ? registered.remoteAudioUrl
            : track.audioUrl,
        status: DownloadStatus.downloading,
        progress: 0.0,
        downloadedBytes: 0,
        clearErrorMessage: true,
        updatedAt: now,
      );
    }

    if (track.audioUrl.trim().isEmpty) {
      throw const NetworkException(
        'This track does not have a downloadable audio stream.',
        code: 'download_not_permitted',
        statusCode: 403,
      );
    }

    return DownloadModel(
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
      quality: quality,
      category: category,
      status: DownloadStatus.downloading,
      progress: 0.0,
      downloadedBytes: 0,
      sizeBytes: 0,
      updatedAt: now,
      isVerifiedLocally: false,
    );
  }

  Future<LocalDownloadFileResult> executeLocalDownload({
    required DownloadModel item,
    String? accessToken,
    DownloadProgressCallback? onProgress,
  }) {
    return _service.downloadAudioToLocal(
      trackId: item.trackId,
      audioUrl: item.remoteAudioUrl,
      accessToken: accessToken,
      onProgress: onProgress,
    );
  }

  Future<void> syncStatusBestEffort({
    required String? accessToken,
    required String trackId,
    required DownloadStatus status,
    required int sizeBytes,
    required String quality,
  }) async {
    if (accessToken == null || accessToken.trim().isEmpty) return;
    try {
      await _service.syncRemoteDownloadStatus(
        accessToken: accessToken,
        trackId: trackId,
        status: status,
        sizeBytes: sizeBytes,
        quality: quality,
      );
    } catch (e) {
      AppLogger.warning(
        'Deferred download metadata sync for $trackId: $e',
        tag: 'DownloadRepository',
      );
    }
  }

  Future<bool> cancelActiveDownload(String trackId) {
    return _service.cancelActiveDownload(trackId);
  }

  Future<void> removeDownload({
    required DownloadModel item,
    String? accessToken,
  }) async {
    await _service.cancelActiveDownload(item.trackId);
    await _service.deleteLocalFile(item.localPath);
    if (accessToken != null && accessToken.trim().isNotEmpty) {
      try {
        await _service.deleteRemoteDownload(
          accessToken: accessToken,
          trackId: item.trackId,
        );
      } catch (e) {
        AppLogger.warning(
          'Local file removed, backend metadata delete deferred: $e',
          tag: 'DownloadRepository',
        );
      }
    }
  }

  Future<void> clearLocalFilesOnly() => _service.clearAllLocalFiles();

  Future<void> clearRemoteMetadataBestEffort({String? accessToken}) async {
    if (accessToken == null || accessToken.trim().isEmpty) return;
    try {
      await _service.clearRemoteDownloads(accessToken: accessToken);
    } catch (e) {
      AppLogger.warning(
        'Local downloads cleared, backend metadata clear deferred: $e',
        tag: 'DownloadRepository',
      );
    }
  }

  Future<void> clearAllDownloads({String? accessToken}) async {
    await clearLocalFilesOnly();
    await clearRemoteMetadataBestEffort(accessToken: accessToken);
  }

  Future<void> persistManifest({
    required List<DownloadModel> items,
    required bool offlineOnlyMode,
    required bool wifiOnlyDownloads,
    int cacheLimitMb = LocalVaultManifest.defaultCacheLimitMb,
  }) {
    return _service.writeLocalManifest(
      LocalVaultManifest(
        items: items,
        offlineOnlyMode: offlineOnlyMode,
        wifiOnlyDownloads: wifiOnlyDownloads,
        cacheLimitMb: cacheLimitMb,
      ),
    );
  }

  Future<DownloadModel> verifySingleItem(DownloadModel item) {
    return _reconcileLocalItem(item);
  }

  Future<VaultStorageSnapshot> computeStorageSnapshot(
    List<DownloadModel> items, {
    DateTime? verifiedAt,
  }) async {
    var verifiedAudioBytes = 0;
    var verifiedStemBytes = 0;
    var verifiedFileCount = 0;
    var verifiedAudioCount = 0;
    var verifiedStemCount = 0;
    var corruptedFileCount = 0;

    for (final item in items) {
      if (item.canPlayOffline) {
        verifiedFileCount++;
        if (item.category == DownloadCategory.stem) {
          verifiedStemCount++;
          verifiedStemBytes += item.sizeBytes;
        } else {
          verifiedAudioCount++;
          verifiedAudioBytes += item.sizeBytes;
        }
      } else if (item.isFailed && item.localPath.isNotEmpty) {
        corruptedFileCount++;
      }
    }

    final scan = await _service.scanVaultDiskUsage(items);
    return VaultStorageSnapshot(
      verifiedAudioBytes: verifiedAudioBytes,
      verifiedStemBytes: verifiedStemBytes,
      tempOrOrphanBytes: scan.tempOrOrphanBytes,
      appCacheBytes: scan.appCacheBytes,
      manifestBytes: scan.manifestBytes,
      verifiedFileCount: verifiedFileCount,
      verifiedAudioCount: verifiedAudioCount,
      verifiedStemCount: verifiedStemCount,
      orphanFileCount: scan.orphanFileCount,
      corruptedFileCount: corruptedFileCount,
      lastVerifiedAt: verifiedAt,
    );
  }

  Future<int> purgeOrphanedFiles(List<DownloadModel> items) {
    return _service.purgeOrphanedAndTempFiles(items);
  }

  Future<DownloadModel> _reconcileLocalItem(DownloadModel item) async {
    if (item.localPath.isNotEmpty) {
      final verification = await _service.verifyLocalFileIntegrity(
        item.localPath,
        expectedSha256: item.sha256Checksum,
      );
      if (verification.isValid) {
        return item.copyWith(
          status: DownloadStatus.completed,
          progress: 1.0,
          downloadedBytes: verification.sizeBytes,
          sizeBytes: verification.sizeBytes,
          sha256Checksum: item.sha256Checksum ?? verification.actualSha256,
          isVerifiedLocally: true,
          clearErrorMessage: true,
        );
      }
      if (!verification.isInsideVault) {
        return item.copyWith(
          status: DownloadStatus.failed,
          progress: 0.0,
          downloadedBytes: 0,
          sizeBytes: 0,
          isVerifiedLocally: false,
          errorMessage: 'Blocked file outside app-private offline vault. Re-download safely.',
        );
      }
      if (verification.exists && !verification.isIntegrityValid) {
        return item.copyWith(
          status: DownloadStatus.failed,
          progress: 0.0,
          downloadedBytes: 0,
          sizeBytes: 0,
          isVerifiedLocally: false,
          errorMessage: 'SHA-256 integrity mismatch detected on local file. Re-download required.',
        );
      }
      if (item.status == DownloadStatus.completed) {
        return item.copyWith(
          status: DownloadStatus.failed,
          progress: 0.0,
          downloadedBytes: 0,
          sizeBytes: 0,
          isVerifiedLocally: false,
          errorMessage: 'Local file missing from device storage. Re-download.',
        );
      }
    }

    // Any stale in-flight status persisted from a killed app session resets cleanly.
    if (item.status == DownloadStatus.downloading &&
        !_service.isDownloadInFlight(item.trackId)) {
      return item.copyWith(
        status: DownloadStatus.cancelled,
        isVerifiedLocally: false,
        errorMessage: 'Download interrupted before completion.',
      );
    }

    return item.copyWith(isVerifiedLocally: false);
  }
}
