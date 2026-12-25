import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute, visibleForTesting;

import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../models/download_model.dart';
import 'vault_checksum.dart';

/// Thrown when an active download task is explicitly cancelled by the user.
class DownloadCancelledException implements Exception {
  const DownloadCancelledException([
    this.message = 'Download cancelled by user.',
  ]);

  final String message;

  @override
  String toString() => message;
}

/// Progress callback invoked as real HTTP chunks are written to local storage.
typedef DownloadProgressCallback = void Function(
  int downloadedBytes,
  int totalBytes,
  double progress,
);

/// Result of writing a downloaded audio stream to local device storage.
class LocalDownloadFileResult {
  const LocalDownloadFileResult({
    required this.localPath,
    required this.sizeBytes,
    required this.sha256Checksum,
  });

  final String localPath;
  final int sizeBytes;
  final String sha256Checksum;
}

/// Result of inspecting a single local offline audio file for path confinement,
/// existence, byte size, and SHA-256 bit integrity.
class LocalFileVerificationResult {
  const LocalFileVerificationResult({
    required this.exists,
    required this.isInsideVault,
    required this.sizeBytes,
    required this.isIntegrityValid,
    this.actualSha256,
  });

  final bool exists;
  final bool isInsideVault;
  final int sizeBytes;
  final bool isIntegrityValid;
  final String? actualSha256;

  bool get isValid =>
      exists && isInsideVault && sizeBytes > 0 && isIntegrityValid;
}

/// Real on-disk breakdown of untracked/partial files inside the local vault
/// and app-private cache directory.
class VaultDiskScanResult {
  const VaultDiskScanResult({
    this.tempOrOrphanBytes = 0,
    this.appCacheBytes = 0,
    this.orphanFileCount = 0,
    this.manifestBytes = 0,
  });

  final int tempOrOrphanBytes;
  final int appCacheBytes;
  final int orphanFileCount;
  final int manifestBytes;
}

/// Snapshot persisted locally in `downloads_manifest.json` so offline playback
/// and vault state survive restarts even without network access (SRS NFR-REL-03).
class LocalVaultManifest {
  const LocalVaultManifest({
    this.items = const <DownloadModel>[],
    this.offlineOnlyMode = false,
    this.wifiOnlyDownloads = true,
    this.cacheLimitMb = defaultCacheLimitMb,
  });

  static const int defaultCacheLimitMb = 2048;
  static const int minCacheLimitMb = 256;
  static const int maxCacheLimitMb = 20480;

  final List<DownloadModel> items;
  final bool offlineOnlyMode;
  final bool wifiOnlyDownloads;
  final int cacheLimitMb;
}

/// Remote metadata payload returned by `GET /api/v1/downloads`.
class RemoteDownloadsSnapshot {
  const RemoteDownloadsSnapshot({
    this.items = const <DownloadModel>[],
    this.availableTracks = const <DownloadableTrackOption>[],
  });

  final List<DownloadModel> items;
  final List<DownloadableTrackOption> availableTracks;
}

class _ActiveDownloadHandle {
  _ActiveDownloadHandle({required this.partFile});

  final File partFile;
  HttpClientRequest? request;
  StreamSubscription<List<int>>? subscription;
  bool cancelled = false;

  Future<void> cancel() async {
    cancelled = true;
    try {
      request?.abort();
    } catch (_) {
      // Ignore abort races if headers already completed.
    }
    try {
      await subscription?.cancel();
    } catch (_) {
      // Ignore cancellation cleanup errors.
    }
  }
}

/// Manages real HTTP streaming downloads into local device storage, local file
/// integrity verification, local vault manifest persistence, and backend
/// metadata/eligibility sync via `/api/v1/downloads` (SRS FR-DL-01, FR-DL-02,
/// NFR-REL-03).
class DownloadService {
  DownloadService({
    ApiClient? apiClient,
    HttpClient? httpClient,
    Directory? storageDirectory,
    Directory? cacheDirectory,
    @visibleForTesting bool? forceIsolateHashing,
  }) : _apiClient = apiClient ?? ApiClient(),
       _httpClient = httpClient ?? HttpClient(),
       _customStorageDirectory = storageDirectory,
       _customCacheDirectory = cacheDirectory,
       _forceIsolateHashing = forceIsolateHashing;

  final ApiClient _apiClient;
  final HttpClient _httpClient;
  final Directory? _customStorageDirectory;
  final Directory? _customCacheDirectory;
  final bool? _forceIsolateHashing;

  /// True outside `flutter test` (or when explicitly enabled in tests).
  /// `testWidgets` runs inside `FakeAsync`, which does not pump microtasks
  /// between chained `dart:io` threadpool futures during `tester.runAsync`.
  bool get _useBackgroundIo =>
      _forceIsolateHashing ?? !Platform.environment.containsKey('FLUTTER_TEST');

  Future<String> _hashFileOffMainThread(String filePath) async {
    if (_useBackgroundIo) {
      return compute(_computeFileSha256InIsolate, filePath);
    }
    return _computeFileSha256InIsolate(filePath);
  }
  final Map<String, _ActiveDownloadHandle> _activeHandles =
      <String, _ActiveDownloadHandle>{};

  static const String _manifestFileName = 'downloads_manifest.json';

  /// Resolves the app-private local directory where offline audio files and
  /// the vault manifest are stored.
  Future<Directory> resolveStorageDirectory() async {
    final dir = _customStorageDirectory ?? _defaultStorageDirectory();
    if (_useBackgroundIo) {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
    } else if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  /// Resolves the app-private temporary cache directory managed by Cadence AI.
  Future<Directory> resolveCacheDirectory() async {
    final dir = _customCacheDirectory ?? _defaultCacheDirectory();
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  static Directory _defaultStorageDirectory() {
    final env = Platform.environment;
    final baseRoot =
        env['LOCALAPPDATA'] ??
        env['APPDATA'] ??
        env['XDG_DATA_HOME'] ??
        env['HOME'] ??
        Directory.systemTemp.path;
    final sep = Platform.pathSeparator;
    return Directory('$baseRoot${sep}cadence_ai${sep}downloads');
  }

  static Directory _defaultCacheDirectory() {
    final env = Platform.environment;
    final baseRoot =
        env['LOCALAPPDATA'] ??
        env['APPDATA'] ??
        env['XDG_CACHE_HOME'] ??
        env['HOME'] ??
        Directory.systemTemp.path;
    final sep = Platform.pathSeparator;
    return Directory('$baseRoot${sep}cadence_ai${sep}cache');
  }

  /// Resolves a backend relative path (e.g. `/api/v1/media/<id>/stream`) or
  /// absolute `http(s)://` URL into a concrete download URL.
  Future<String> resolveTrackDownloadUrl(String rawUrl) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Track does not have a downloadable URL.');
    }
    if (trimmed.startsWith('/')) {
      return '${ApiConstants.baseUrl}$trimmed';
    }
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null ||
        !(parsed.scheme == 'http' || parsed.scheme == 'https')) {
      throw FormatException('Unsupported download URL scheme: $trimmed');
    }
    return parsed.toString();
  }

  // ---------------------------------------------------------------------------
  // Backend metadata & FR-DL-01 licensing sync (`/api/v1/downloads`)
  // ---------------------------------------------------------------------------

  Future<RemoteDownloadsSnapshot> fetchRemoteDownloads({
    required String accessToken,
    String sort = 'recent',
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.downloads,
      queryParameters: <String, String>{
        'sort': sort,
        'includeAvailable': 'true',
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      return const RemoteDownloadsSnapshot();
    }

    final rawItems = data['items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(DownloadModel.fromMap)
              .toList(growable: false)
        : const <DownloadModel>[];

    final rawAvailable = data['availableTracks'];
    final availableTracks = rawAvailable is List
        ? rawAvailable
              .whereType<Map<String, dynamic>>()
              .map(DownloadableTrackOption.fromMap)
              .toList(growable: false)
        : const <DownloadableTrackOption>[];

    return RemoteDownloadsSnapshot(
      items: items,
      availableTracks: availableTracks,
    );
  }

  /// Registers a download request with the Dart backend, which verifies track
  /// existence and FR-DL-01 offline licensing eligibility before returning the
  /// canonical download metadata and stream URL.
  Future<DownloadModel> registerRemoteDownload({
    required String accessToken,
    required String trackId,
    required String quality,
    required DownloadCategory category,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.downloads,
      headers: ApiClient.bearerHeaders(accessToken),
      body: <String, dynamic>{
        'trackId': trackId,
        'quality': quality,
        'category': category.apiValue,
      },
    );
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      throw const NetworkException(
        'Unexpected download registration response from server.',
      );
    }
    return DownloadModel.fromMap(data);
  }

  Future<void> syncRemoteDownloadStatus({
    required String accessToken,
    required String trackId,
    required DownloadStatus status,
    required int sizeBytes,
    required String quality,
  }) async {
    await _apiClient.patch(
      ApiEndpoints.downloadItem(trackId),
      headers: ApiClient.bearerHeaders(accessToken),
      body: <String, dynamic>{
        'status': status.apiValue,
        'sizeBytes': sizeBytes,
        'quality': quality,
      },
    );
  }

  Future<void> deleteRemoteDownload({
    required String accessToken,
    required String trackId,
  }) async {
    await _apiClient.delete(
      ApiEndpoints.downloadItem(trackId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  Future<void> clearRemoteDownloads({required String accessToken}) async {
    await _apiClient.delete(
      ApiEndpoints.downloads,
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  // ---------------------------------------------------------------------------
  // Real local HTTP streaming download & cancellation
  // ---------------------------------------------------------------------------

  /// Streams an audio file over HTTP directly into the local app-private
  /// downloads directory, reporting real byte progress and supporting live
  /// cancellation.
  Future<LocalDownloadFileResult> downloadAudioToLocal({
    required String trackId,
    required String audioUrl,
    String? accessToken,
    DownloadProgressCallback? onProgress,
  }) async {
    final resolvedUrl = await resolveTrackDownloadUrl(audioUrl);
    final uri = Uri.parse(resolvedUrl);
    final dir = await resolveStorageDirectory();
    final safeName = _sanitizeFileName(trackId);
    final sep = Platform.pathSeparator;
    final partFile = File('${dir.path}$sep$safeName.part');

    // Cancel any previous in-flight transfer for this trackId before starting.
    await cancelActiveDownload(trackId);

    final handle = _ActiveDownloadHandle(partFile: partFile);
    _activeHandles[trackId] = handle;

    IOSink? sink;
    try {
      final request = await _httpClient
          .getUrl(uri)
          .timeout(ApiConstants.connectTimeout);
      handle.request = request;

      if (handle.cancelled) {
        request.abort();
        throw const DownloadCancelledException();
      }

      if (accessToken != null &&
          accessToken.isNotEmpty &&
          _shouldAttachAuthHeader(audioUrl, uri)) {
        request.headers.set(
          ApiConstants.authorizationHeader,
          'Bearer $accessToken',
        );
      }

      final response = await request.close().timeout(
        ApiConstants.receiveTimeout,
      );

      if (handle.cancelled) {
        throw const DownloadCancelledException();
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw NetworkException(
          'Audio download failed with HTTP ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }

      final totalBytes = response.contentLength > 0
          ? response.contentLength
          : 0;
      final extension = _resolveExtension(
        uri,
        response.headers.contentType?.mimeType,
      );
      final targetFile = File('${dir.path}$sep$safeName$extension');

      if (await partFile.exists()) {
        await partFile.delete();
      }
      sink = partFile.openWrite();

      var downloadedBytes = 0;
      final completer = Completer<void>();

      handle.subscription = response.listen(
        (chunk) {
          if (handle.cancelled) {
            if (!completer.isCompleted) {
              completer.completeError(const DownloadCancelledException());
            }
            return;
          }
          sink?.add(chunk);
          downloadedBytes += chunk.length;
          final progress = totalBytes > 0
              ? (downloadedBytes / totalBytes).clamp(0.0, 1.0)
              : 0.0;
          onProgress?.call(downloadedBytes, totalBytes, progress);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!completer.isCompleted) {
            completer.completeError(
              handle.cancelled ? const DownloadCancelledException() : error,
              stackTrace,
            );
          }
        },
        onDone: () {
          if (!completer.isCompleted) {
            if (handle.cancelled) {
              completer.completeError(const DownloadCancelledException());
            } else {
              completer.complete();
            }
          }
        },
        cancelOnError: true,
      );

      await completer.future;

      await sink.flush();
      await sink.close();
      sink = null;

      if (handle.cancelled) {
        throw const DownloadCancelledException();
      }

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetFile.path);

      final verifiedBytes = await targetFile.length();
      if (verifiedBytes <= 0) {
        await targetFile.delete();
        throw const NetworkException('Downloaded audio file was empty.');
      }

      final sha256Checksum = await _hashFileOffMainThread(targetFile.path);

      onProgress?.call(verifiedBytes, verifiedBytes, 1.0);
      AppLogger.info(
        'Saved offline audio for $trackId ($verifiedBytes bytes, sha256=${sha256Checksum.substring(0, 12)})',
        tag: 'DownloadService',
      );
      return LocalDownloadFileResult(
        localPath: targetFile.path,
        sizeBytes: verifiedBytes,
        sha256Checksum: sha256Checksum,
      );
    } on DownloadCancelledException {
      await _cleanupSinkAndPart(sink, partFile);
      rethrow;
    } on TimeoutException {
      await _cleanupSinkAndPart(sink, partFile);
      throw const TimeoutNetworkException(
        'Audio download timed out. Please retry when your connection stabilizes.',
      );
    } on SocketException catch (e) {
      await _cleanupSinkAndPart(sink, partFile);
      throw NetworkException(
        'Connection lost while downloading audio.',
        cause: e,
      );
    } catch (e) {
      await _cleanupSinkAndPart(sink, partFile);
      if (handle.cancelled) {
        throw const DownloadCancelledException();
      }
      rethrow;
    } finally {
      if (identical(_activeHandles[trackId], handle)) {
        _activeHandles.remove(trackId);
      }
    }
  }

  /// Cancels an active download stream for [trackId] and deletes partial data.
  Future<bool> cancelActiveDownload(String trackId) async {
    final handle = _activeHandles.remove(trackId);
    if (handle == null) return false;
    await handle.cancel();
    if (await handle.partFile.exists()) {
      try {
        await handle.partFile.delete();
      } catch (_) {
        // Ignore transient lock while stream closes.
      }
    }
    return true;
  }

  bool isDownloadInFlight(String trackId) =>
      _activeHandles.containsKey(trackId);

  // ---------------------------------------------------------------------------
  // Local device file inspection, cleanup & manifest persistence
  // ---------------------------------------------------------------------------

  /// Ensures [candidatePath] resolves strictly inside Cadence AI's app-private
  /// local downloads vault directory (prevents path traversal or deleting
  /// arbitrary external files).
  Future<bool> isPathInsideVault(String candidatePath) async {
    if (candidatePath.trim().isEmpty) return false;
    try {
      final vaultDir = await resolveStorageDirectory();
      final vaultRoot = _normalizePath(vaultDir.absolute.path);
      final targetPath = _normalizePath(File(candidatePath).absolute.path);
      if (targetPath == vaultRoot) return false;
      final prefix = vaultRoot.endsWith('/') ? vaultRoot : '$vaultRoot/';
      if (Platform.isWindows) {
        return targetPath.toLowerCase().startsWith(prefix.toLowerCase());
      }
      return targetPath.startsWith(prefix);
    } catch (_) {
      return false;
    }
  }

  /// Verifies that [localPath] is confined to the local vault, exists on device
  /// storage, has non-zero byte length, and (when [expectedSha256] is provided)
  /// matches its stored SHA-256 digest bit-for-bit.
  Future<LocalFileVerificationResult> verifyLocalFileIntegrity(
    String localPath, {
    String? expectedSha256,
  }) async {
    if (localPath.trim().isEmpty) {
      return const LocalFileVerificationResult(
        exists: false,
        isInsideVault: false,
        sizeBytes: 0,
        isIntegrityValid: false,
      );
    }
    final insideVault = await isPathInsideVault(localPath);
    if (!insideVault) {
      return const LocalFileVerificationResult(
        exists: false,
        isInsideVault: false,
        sizeBytes: 0,
        isIntegrityValid: false,
      );
    }
    try {
      final file = File(localPath);
      if (!await file.exists()) {
        return const LocalFileVerificationResult(
          exists: false,
          isInsideVault: true,
          sizeBytes: 0,
          isIntegrityValid: false,
        );
      }
      final size = await file.length();
      if (size <= 0) {
        return const LocalFileVerificationResult(
          exists: true,
          isInsideVault: true,
          sizeBytes: 0,
          isIntegrityValid: false,
        );
      }
      final actualHash = await _hashFileOffMainThread(file.path);
      final expected = expectedSha256?.trim().toLowerCase();
      final integrityMatches =
          expected == null || expected.isEmpty || actualHash == expected;
      return LocalFileVerificationResult(
        exists: true,
        isInsideVault: true,
        sizeBytes: size,
        isIntegrityValid: integrityMatches,
        actualSha256: actualHash,
      );
    } catch (_) {
      return const LocalFileVerificationResult(
        exists: false,
        isInsideVault: true,
        sizeBytes: 0,
        isIntegrityValid: false,
      );
    }
  }

  /// Verifies that [localPath] exists inside the local vault and returns its
  /// actual non-zero byte length, or `null` if missing/corrupt.
  Future<int?> verifyLocalFile(String localPath) async {
    final result = await verifyLocalFileIntegrity(localPath);
    return result.isValid ? result.sizeBytes : null;
  }

  Future<void> deleteLocalFile(String localPath) async {
    if (localPath.trim().isEmpty) return;
    if (!await isPathInsideVault(localPath)) {
      AppLogger.warning(
        'Blocked delete outside app-private offline vault.',
        tag: 'DownloadService',
      );
      return;
    }
    try {
      final file = File(localPath);
      if (_useBackgroundIo) {
        if (await file.exists()) {
          await file.delete();
        }
      } else if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (e) {
      AppLogger.warning(
        'Failed to remove local download file: $e',
        tag: 'DownloadService',
      );
    }
  }

  /// Scans the local vault directory to measure real manifest bytes and any
  /// orphaned or stale partial (`.part`) files on disk.
  Future<VaultDiskScanResult> scanVaultDiskUsage(
    List<DownloadModel> knownItems,
  ) async {
    final dir = await resolveStorageDirectory();
    if (_useBackgroundIo) {
      if (!await dir.exists()) return const VaultDiskScanResult();
    } else if (!dir.existsSync()) {
      return const VaultDiskScanResult();
    }

    final trackedPaths = knownItems
        .where((item) => item.localPath.trim().isNotEmpty)
        .map((item) => _normalizeKey(File(item.localPath).absolute.path))
        .toSet();
    final activePartPaths = _activeHandles.values
        .map((handle) => _normalizeKey(handle.partFile.absolute.path))
        .toSet();

    var manifestBytes = 0;
    var tempOrOrphanBytes = 0;
    var orphanCount = 0;

    final vaultEntities = _useBackgroundIo
        ? await dir.list(followLinks: false).toList()
        : dir.listSync(followLinks: false);
    for (final entity in vaultEntities) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.isNotEmpty
          ? entity.uri.pathSegments.last
          : '';
      int length;
      try {
        length = _useBackgroundIo ? await entity.length() : entity.lengthSync();
      } catch (_) {
        continue;
      }
      if (name == _manifestFileName || name == '$_manifestFileName.tmp') {
        manifestBytes += length;
        continue;
      }
      final key = _normalizeKey(entity.absolute.path);
      if (trackedPaths.contains(key) || activePartPaths.contains(key)) {
        continue;
      }
      tempOrOrphanBytes += length;
      orphanCount++;
    }

    var appCacheBytes = 0;
    final cacheDir = _customCacheDirectory ?? _defaultCacheDirectory();
    final cacheExists = _useBackgroundIo
        ? await cacheDir.exists()
        : cacheDir.existsSync();
    if (cacheExists) {
      final cacheEntities = _useBackgroundIo
          ? await cacheDir.list(recursive: true, followLinks: false).toList()
          : cacheDir.listSync(recursive: true, followLinks: false);
      for (final entity in cacheEntities) {
        if (entity is File) {
          try {
            appCacheBytes += _useBackgroundIo
                ? await entity.length()
                : entity.lengthSync();
          } catch (_) {
            // Skip unreadable transient cache entry.
          }
        }
      }
    }

    return VaultDiskScanResult(
      tempOrOrphanBytes: tempOrOrphanBytes,
      appCacheBytes: appCacheBytes,
      orphanFileCount: orphanCount,
      manifestBytes: manifestBytes,
    );
  }

  /// Securely removes stale `.part` / untracked orphaned files inside the
  /// local vault directory AND cached files inside the app-private cache
  /// directory without touching verified downloads or active transfers.
  Future<int> purgeOrphanedAndTempFiles(List<DownloadModel> knownItems) async {
    final dir = await resolveStorageDirectory();
    var reclaimedBytes = 0;

    final dirExists = _useBackgroundIo ? await dir.exists() : dir.existsSync();
    if (dirExists) {
      final trackedPaths = knownItems
          .where((item) => item.localPath.trim().isNotEmpty)
          .map((item) => _normalizeKey(File(item.localPath).absolute.path))
          .toSet();
      final activePartPaths = _activeHandles.values
          .map((handle) => _normalizeKey(handle.partFile.absolute.path))
          .toSet();

      final vaultEntities = _useBackgroundIo
          ? await dir.list(followLinks: false).toList()
          : dir.listSync(followLinks: false);
      for (final entity in vaultEntities) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isNotEmpty
            ? entity.uri.pathSegments.last
            : '';
        if (name == _manifestFileName || name == '$_manifestFileName.tmp') {
          continue;
        }
        final key = _normalizeKey(entity.absolute.path);
        if (trackedPaths.contains(key) || activePartPaths.contains(key)) {
          continue;
        }
        try {
          if (_useBackgroundIo) {
            final size = await entity.length();
            await entity.delete();
            reclaimedBytes += size;
          } else {
            final size = entity.lengthSync();
            entity.deleteSync();
            reclaimedBytes += size;
          }
        } catch (_) {
          // Skip locked file safely.
        }
      }
    }

    final cacheDir = _customCacheDirectory ?? _defaultCacheDirectory();
    final cacheExists = _useBackgroundIo
        ? await cacheDir.exists()
        : cacheDir.existsSync();
    if (cacheExists) {
      final cacheEntities = _useBackgroundIo
          ? await cacheDir.list(recursive: true, followLinks: false).toList()
          : cacheDir.listSync(recursive: true, followLinks: false);
      for (final entity in cacheEntities) {
        if (entity is! File) continue;
        try {
          if (_useBackgroundIo) {
            final size = await entity.length();
            await entity.delete();
            reclaimedBytes += size;
          } else {
            final size = entity.lengthSync();
            entity.deleteSync();
            reclaimedBytes += size;
          }
        } catch (_) {
          // Skip locked cache entry safely.
        }
      }
    }
    return reclaimedBytes;
  }

  static String _normalizePath(String path) {
    final segments = Uri.file(path).pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();
    final resolved = <String>[];
    for (final segment in segments) {
      if (segment == '.') continue;
      if (segment == '..') {
        if (resolved.isNotEmpty) resolved.removeLast();
        continue;
      }
      resolved.add(segment);
    }
    return '/${resolved.join('/')}';
  }

  static String _normalizeKey(String path) {
    final normalized = _normalizePath(path);
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  /// Deletes all downloaded audio files and resets the local manifest.
  Future<void> clearAllLocalFiles() async {
    final activeIds = _activeHandles.keys.toList(growable: false);
    for (final id in activeIds) {
      await cancelActiveDownload(id);
    }
    final dir = await resolveStorageDirectory();
    if (_useBackgroundIo) {
      if (!await dir.exists()) return;
      final entities = await dir.list(followLinks: false).toList();
      for (final entity in entities) {
        if (entity is File) {
          try {
            await entity.delete();
          } catch (_) {
            // Best-effort cleanup for individual locked files.
          }
        }
      }
      return;
    }
    if (!dir.existsSync()) return;
    for (final entity in dir.listSync()) {
      if (entity is File) {
        try {
          entity.deleteSync();
        } catch (_) {
          // Best-effort cleanup for individual locked files.
        }
      }
    }
  }

  /// Reads the local offline manifest (`downloads_manifest.json`).
  Future<LocalVaultManifest> readLocalManifest() async {
    try {
      final dir = await resolveStorageDirectory();
      final manifestFile = File(
        '${dir.path}${Platform.pathSeparator}$_manifestFileName',
      );
      final exists = _useBackgroundIo
          ? await manifestFile.exists()
          : manifestFile.existsSync();
      if (!exists) {
        return const LocalVaultManifest();
      }
      final raw = _useBackgroundIo
          ? await manifestFile.readAsString()
          : manifestFile.readAsStringSync();
      if (raw.trim().isEmpty) return const LocalVaultManifest();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const LocalVaultManifest();
      }

      final rawItems = decoded['items'];
      final items = rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(DownloadModel.fromMap)
                .toList(growable: false)
          : const <DownloadModel>[];
      final rawLimit = (decoded['cacheLimitMb'] as num?)?.toInt();
      final cacheLimitMb = rawLimit == null
          ? LocalVaultManifest.defaultCacheLimitMb
          : rawLimit.clamp(
              LocalVaultManifest.minCacheLimitMb,
              LocalVaultManifest.maxCacheLimitMb,
            );
      return LocalVaultManifest(
        items: items,
        offlineOnlyMode: decoded['offlineOnlyMode'] as bool? ?? false,
        wifiOnlyDownloads: decoded['wifiOnlyDownloads'] as bool? ?? true,
        cacheLimitMb: cacheLimitMb,
      );
    } catch (e) {
      AppLogger.warning(
        'Could not read local downloads manifest: $e',
        tag: 'DownloadService',
      );
      return const LocalVaultManifest();
    }
  }

  /// Persists the local offline manifest atomically so offline playback works
  /// cleanly across restarts (SRS NFR-REL-03).
  Future<void> writeLocalManifest(LocalVaultManifest manifest) async {
    final dir = await resolveStorageDirectory();
    final sep = Platform.pathSeparator;
    final target = File('${dir.path}$sep$_manifestFileName');
    final temp = File('${dir.path}$sep$_manifestFileName.tmp');
    final payload = jsonEncode(<String, dynamic>{
      'offlineOnlyMode': manifest.offlineOnlyMode,
      'wifiOnlyDownloads': manifest.wifiOnlyDownloads,
      'cacheLimitMb': manifest.cacheLimitMb,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'items': manifest.items.map((item) => item.toMap()).toList(),
    });
    if (_useBackgroundIo) {
      await temp.writeAsString(payload, flush: true);
      if (await target.exists()) {
        await target.delete();
      }
      await temp.rename(target.path);
      return;
    }
    temp.writeAsStringSync(payload, flush: true);
    if (target.existsSync()) {
      target.deleteSync();
    }
    temp.renameSync(target.path);
  }

  static Future<void> _cleanupSinkAndPart(IOSink? sink, File partFile) async {
    try {
      await sink?.close();
    } catch (_) {
      // Ignore sink close failures on aborted stream.
    }
    try {
      if (await partFile.exists()) {
        await partFile.delete();
      }
    } catch (_) {
      // Ignore cleanup race.
    }
  }

  static bool _shouldAttachAuthHeader(String rawUrl, Uri resolvedUri) {
    if (rawUrl.trim().startsWith('/')) return true;
    final apiBase = Uri.tryParse(ApiConstants.baseUrl);
    if (apiBase == null) return false;
    return apiBase.host == resolvedUri.host && apiBase.port == resolvedUri.port;
  }

  static String _sanitizeFileName(String trackId) {
    final sanitized = trackId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return sanitized.isEmpty ? 'track_audio' : sanitized;
  }

  static String _resolveExtension(Uri uri, String? mimeType) {
    final normalizedMime = mimeType?.toLowerCase() ?? '';
    if (normalizedMime.contains('flac')) return '.flac';
    if (normalizedMime.contains('wav')) return '.wav';
    if (normalizedMime.contains('mpeg') || normalizedMime.contains('mp3')) {
      return '.mp3';
    }
    if (normalizedMime.contains('mp4') || normalizedMime.contains('m4a')) {
      return '.m4a';
    }
    if (normalizedMime.contains('aac')) return '.aac';
    if (normalizedMime.contains('ogg') || normalizedMime.contains('opus')) {
      return '.ogg';
    }
    final path = uri.path.toLowerCase();
    for (final ext in const <String>[
      '.flac',
      '.wav',
      '.mp3',
      '.m4a',
      '.aac',
      '.ogg',
      '.opus',
    ]) {
      if (path.endsWith(ext)) return ext;
    }
    return '.audio';
  }
}

/// Top-level isolate entrypoint for computing SHA-256 of an offline audio file
/// without blocking the Flutter UI isolate.
Future<String> _computeFileSha256InIsolate(String filePath) async {
  final bytes = await File(filePath).readAsBytes();
  return VaultChecksum.sha256Hex(bytes);
}
