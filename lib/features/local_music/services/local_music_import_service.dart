import 'dart:async';

import '../../../core/utils/logger.dart';
import '../models/local_track_model.dart';
import 'local_music_metadata_service.dart';
import 'local_music_platform_channel.dart';

/// Full outcome of an automatic device MediaStore scan and reconciliation pass.
class DeviceAudioImportOutcome {
  const DeviceAudioImportOutcome({
    required this.result,
    this.reconciledExistingTracks = const <String, LocalTrackModel>{},
    this.discoveredUris = const <String>{},
    this.discoveredMediaStoreIds = const <int>{},
    this.scanCompleted = false,
  });

  final LocalImportResult result;

  /// Existing tracks (keyed by track `id`) whose metadata or accessibility was
  /// refreshed from MediaStore while preserving `id`, `importedAt`, and playlists.
  final Map<String, LocalTrackModel> reconciledExistingTracks;
  final Set<String> discoveredUris;
  final Set<int> discoveredMediaStoreIds;
  final bool scanCompleted;
}

/// Orchestrates native audio file picking, audio format validation, duplicate
/// filtering, and asynchronous metadata extraction without copying large audio
/// files or uploading them to any server.
class LocalMusicImportService {
  LocalMusicImportService({
    LocalMusicPlatformGateway? gateway,
    LocalMusicMetadataService? metadataService,
  }) : _gateway = gateway ?? LocalMusicPlatformChannel(),
       _metadataService =
           metadataService ??
           LocalMusicMetadataService(
             gateway: gateway ?? LocalMusicPlatformChannel(),
           );

  final LocalMusicPlatformGateway _gateway;
  final LocalMusicMetadataService _metadataService;

  /// Automatically scans the Android MediaStore audio library off the UI thread,
  /// deduplicates against [existingTracks] (by MediaStore ID, content URI, and
  /// file signature), reconciles metadata, and returns every newly discovered
  /// supported track without requiring manual file selection.
  Future<DeviceAudioImportOutcome> scanAndImportDeviceAudio({
    required List<LocalTrackModel> existingTracks,
    void Function(LocalScanProgress progress)? onProgress,
    DateTime? importedAt,
  }) async {
    onProgress?.call(
      const LocalScanProgress(phaseMessage: 'Scanning device audio...'),
    );

    StreamSubscription<LocalScanProgress>? progressSub;
    try {
      progressSub = _gateway.scanProgressStream.listen(
        (event) {
          onProgress?.call(event);
        },
        onError: (_) {
          // Non-fatal: scan continues even if progress stream errors.
        },
      );
    } catch (_) {
      // Ignore on unsupported platforms or headless tests.
    }

    final DeviceAudioScanResponse response;
    try {
      response = await _gateway.scanDeviceAudio();
    } on UnsupportedError catch (e) {
      return DeviceAudioImportOutcome(
        result: LocalImportResult(errorMessage: e.message),
      );
    } catch (e) {
      AppLogger.warning(
        'Automatic device audio scan failed: ${e.runtimeType}',
        tag: 'LocalMusicImport',
      );
      return const DeviceAudioImportOutcome(
        result: LocalImportResult(
          errorMessage:
              'Unable to scan your device audio library. Please try again.',
        ),
      );
    } finally {
      // Non-fatal UI progress telemetry: cancel asynchronously without blocking
      // processing of the already-returned MediaStore scan response.
      if (progressSub != null) {
        unawaited(progressSub.cancel().catchError((_) {}));
      }
    }

    if (response.permissionDenied) {
      return const DeviceAudioImportOutcome(
        result: LocalImportResult(permissionDenied: true),
      );
    }

    return processScannedTracks(
      scanResponse: response,
      existingTracks: existingTracks,
      onProgress: onProgress,
      importedAt: importedAt,
    );
  }

  /// Processes raw MediaStore scan records into deduplicated [LocalTrackModel]s,
  /// yielding periodically so large libraries (1,000+ songs) never freeze the UI.
  Future<DeviceAudioImportOutcome> processScannedTracks({
    required DeviceAudioScanResponse scanResponse,
    required List<LocalTrackModel> existingTracks,
    void Function(LocalScanProgress progress)? onProgress,
    DateTime? importedAt,
  }) async {
    final timestamp = (importedAt ?? DateTime.now()).toUtc();
    final totalDiscovered = scanResponse.totalDiscovered > 0
        ? scanResponse.totalDiscovered
        : scanResponse.tracks.length;

    final existingByMediaId = <int, LocalTrackModel>{};
    final existingByUri = <String, LocalTrackModel>{};
    final existingBySignature = <String, LocalTrackModel>{};

    for (final track in existingTracks) {
      if (track.mediaStoreId != null && track.mediaStoreId! > 0) {
        existingByMediaId[track.mediaStoreId!] = track;
      }
      existingByUri[track.uri] = track;
      if (track.sizeBytes > 0) {
        existingBySignature[buildFileSignature(
              fileName: track.fileName,
              sizeBytes: track.sizeBytes,
            )] =
            track;
      }
    }

    final seenMediaIds = <int>{};
    final seenUris = <String>{};
    final seenSignatures = <String>{};
    final discoveredUris = <String>{};
    final discoveredMediaIds = <int>{};

    final newlyImported = <LocalTrackModel>[];
    final reconciledExisting = <String, LocalTrackModel>{};
    final unsupported = <String>[];
    var duplicateCount = 0;
    var failedCount = scanResponse.failedCount;
    var processedCount = 0;

    for (final record in scanResponse.tracks) {
      processedCount++;
      try {
        final uri = record.uri.trim();
        if (uri.isEmpty || !LocalAudioFormats.isSafeLocalUri(uri)) {
          unsupported.add(record.fileName);
          continue;
        }

        final safeName = LocalAudioFormats.sanitizeMetadata(
          record.fileName.split(RegExp(r'[/\\]')).last,
          maxLength: 180,
        );
        final displayFileName =
            safeName.isNotEmpty ? safeName : 'audio_${record.mediaStoreId}';

        if (record.sizeBytes < 0 ||
            record.sizeBytes > LocalAudioFormats.maxLocalAudioSizeBytes ||
            !LocalAudioFormats.isSupported(
              fileName: displayFileName,
              mimeType: record.mimeType,
            )) {
          unsupported.add(displayFileName);
          continue;
        }

        if (record.mediaStoreId > 0) {
          discoveredMediaIds.add(record.mediaStoreId);
        }
        discoveredUris.add(uri);

        final signature = buildFileSignature(
          fileName: displayFileName,
          sizeBytes: record.sizeBytes,
        );

        // Deduplicate within the same scan pass.
        final isIntraScanDup =
            (record.mediaStoreId > 0 &&
                !seenMediaIds.add(record.mediaStoreId)) ||
            !seenUris.add(uri) ||
            (record.sizeBytes > 0 && !seenSignatures.add(signature));
        if (isIntraScanDup) {
          duplicateCount++;
          continue;
        }

        final resolved = _buildTrackFromMediaStoreRecord(
          record: record,
          safeFileName: displayFileName,
          importedAt: timestamp,
        );

        // Check against existing persisted library.
        final existing =
            (record.mediaStoreId > 0
                ? existingByMediaId[record.mediaStoreId]
                : null) ??
            existingByUri[uri] ??
            (record.sizeBytes > 0 ? existingBySignature[signature] : null);

        if (existing != null) {
          duplicateCount++;
          // Reconcile updated metadata or restored accessibility without
          // changing track id, importedAt, or playlist associations.
          final needsUpdate =
              !existing.isAccessible ||
              existing.mediaStoreId != resolved.mediaStoreId ||
              (resolved.durationMs > 0 &&
                  existing.durationMs != resolved.durationMs) ||
              (resolved.title != existing.title &&
                  record.title != null &&
                  record.title!.isNotEmpty) ||
              (resolved.artist != existing.artist &&
                  record.artist != null &&
                  record.artist!.isNotEmpty) ||
              (resolved.album != existing.album &&
                  record.album != null &&
                  record.album!.isNotEmpty) ||
              (resolved.albumId != null &&
                  existing.albumId != resolved.albumId) ||
              (resolved.artworkPath != null &&
                  resolved.artworkPath!.isNotEmpty &&
                  existing.artworkPath != resolved.artworkPath) ||
              (resolved.relativePath != existing.relativePath &&
                  resolved.relativePath != null);
          if (needsUpdate) {
            reconciledExisting[existing.id] = existing.copyWith(
              title: (record.title != null && record.title!.isNotEmpty)
                  ? resolved.title
                  : existing.title,
              artist: (record.artist != null && record.artist!.isNotEmpty)
                  ? resolved.artist
                  : existing.artist,
              album: (record.album != null && record.album!.isNotEmpty)
                  ? resolved.album
                  : existing.album,
              durationMs: resolved.durationMs > 0
                  ? resolved.durationMs
                  : existing.durationMs,
              artworkPath:
                  (resolved.artworkPath != null &&
                      resolved.artworkPath!.isNotEmpty)
                  ? resolved.artworkPath
                  : existing.artworkPath,
              isAccessible: true,
              mediaStoreId: resolved.mediaStoreId ?? existing.mediaStoreId,
              albumId: resolved.albumId ?? existing.albumId,
              relativePath: resolved.relativePath ?? existing.relativePath,
              sizeBytes: resolved.sizeBytes > 0
                  ? resolved.sizeBytes
                  : existing.sizeBytes,
              mimeType: resolved.mimeType ?? existing.mimeType,
            );
          }
          continue;
        }

        newlyImported.add(resolved);
      } catch (_) {
        failedCount++;
      }

      if (processedCount % 100 == 0 ||
          processedCount == scanResponse.tracks.length) {
        onProgress?.call(
          LocalScanProgress(
            totalDiscovered: totalDiscovered,
            processedCount: processedCount,
            importedCount: newlyImported.length,
            skippedCount: duplicateCount + unsupported.length,
            failedCount: failedCount,
            isComplete: false,
            phaseMessage: 'Importing discovered audio...',
          ),
        );
        // Yield to UI event loop so large libraries never cause frame drops.
        await Future<void>.delayed(Duration.zero);
      }
    }

    onProgress?.call(
      LocalScanProgress(
        totalDiscovered: totalDiscovered,
        processedCount: processedCount,
        importedCount: newlyImported.length,
        skippedCount: duplicateCount + unsupported.length,
        failedCount: failedCount,
        isComplete: true,
        phaseMessage: 'Scan complete',
      ),
    );

    AppLogger.info(
      'MediaStore scan completed: discovered=$totalDiscovered, '
      'imported=${newlyImported.length}, alreadyImported=$duplicateCount, '
      'reconciled=${reconciledExisting.length}, unsupported=${unsupported.length}, '
      'failed=$failedCount',
      tag: 'LocalMusicImport',
    );

    return DeviceAudioImportOutcome(
      result: LocalImportResult(
        cancelled: false,
        totalDiscovered: totalDiscovered,
        importedTracks: List<LocalTrackModel>.unmodifiable(newlyImported),
        duplicateCount: duplicateCount,
        updatedCount: reconciledExisting.length,
        unsupportedFiles: List<String>.unmodifiable(unsupported),
        failedCount: failedCount,
      ),
      reconciledExistingTracks: reconciledExisting,
      discoveredUris: discoveredUris,
      discoveredMediaStoreIds: discoveredMediaIds,
      scanCompleted: true,
    );
  }

  static LocalTrackModel _buildTrackFromMediaStoreRecord({
    required ScannedDeviceAudioTrack record,
    required String safeFileName,
    required DateTime importedAt,
  }) {
    final rawTitle = LocalAudioFormats.sanitizeMetadata(record.title ?? '');
    final rawArtist = LocalAudioFormats.sanitizeMetadata(record.artist ?? '');
    final rawAlbum = LocalAudioFormats.sanitizeMetadata(record.album ?? '');

    final inferred = _inferTitleAndArtist(safeFileName);
    final title = rawTitle.isNotEmpty ? rawTitle : inferred.title;
    final artist = rawArtist.isNotEmpty
        ? rawArtist
        : (inferred.artist ?? 'Unknown Artist');
    final album = rawAlbum.isNotEmpty ? rawAlbum : null;

    final trackId = record.mediaStoreId > 0
        ? 'local_ms_${record.mediaStoreId}'
        : LocalMusicMetadataService.buildStableTrackId(record.uri);

    final cleanArtworkPath =
        (record.artworkPath != null &&
            record.artworkPath!.trim().isNotEmpty &&
            LocalAudioFormats.isSafeLocalUri(record.artworkPath!.trim()))
        ? record.artworkPath!.trim()
        : null;

    return LocalTrackModel(
      id: trackId,
      title: title,
      artist: artist,
      album: album,
      durationMs: record.durationMs > 0 ? record.durationMs : 0,
      artworkPath: cleanArtworkPath,
      uri: record.uri.trim(),
      fileName: safeFileName,
      mimeType: record.mimeType?.trim().isNotEmpty == true
          ? record.mimeType!.trim()
          : null,
      sizeBytes: record.sizeBytes > 0 ? record.sizeBytes : 0,
      trackNumber: record.trackNumber,
      importedAt: importedAt,
      isAccessible: true,
      mediaStoreId: record.mediaStoreId > 0 ? record.mediaStoreId : null,
      albumId: (record.albumId != null && record.albumId! > 0)
          ? record.albumId
          : null,
      relativePath: record.relativePath?.trim().isNotEmpty == true
          ? record.relativePath!.trim()
          : null,
    );
  }

  static ({String title, String? artist}) _inferTitleAndArtist(
    String fileName,
  ) {
    final cleaned = LocalAudioFormats.fallbackTitleFromFileName(fileName);
    final separator = cleaned.indexOf(' - ');
    if (separator > 1 && separator < cleaned.length - 4) {
      final candidateArtist = cleaned.substring(0, separator).trim();
      final candidateTitle = cleaned.substring(separator + 3).trim();
      if (candidateArtist.isNotEmpty && candidateTitle.isNotEmpty) {
        return (title: candidateTitle, artist: candidateArtist);
      }
    }
    return (title: cleaned, artist: null);
  }

  /// Opens the native Android SAF picker, filters duplicates and unsupported
  /// formats, extracts metadata off the UI thread, and returns a structured
  /// [LocalImportResult].
  Future<LocalImportResult> pickAndImport({
    required Set<String> existingUris,
    Set<String> existingFileSignatures = const <String>{},
  }) async {
    final AudioPickerResponse response;
    try {
      response = await _gateway.pickAudioFiles();
    } on UnsupportedError catch (e) {
      return LocalImportResult(errorMessage: e.message);
    } catch (e) {
      AppLogger.warning(
        'Local audio picker failed: ${e.runtimeType}',
        tag: 'LocalMusicImport',
      );
      return const LocalImportResult(
        errorMessage: 'Unable to open the device file picker. Please try again.',
      );
    }

    if (response.cancelled || response.files.isEmpty) {
      return const LocalImportResult(cancelled: true);
    }

    return processPickedFiles(
      pickedFiles: response.files,
      existingUris: existingUris,
      existingFileSignatures: existingFileSignatures,
    );
  }

  /// Processes a list of already-selected [PickedAudioFile]s (useful for both
  /// production picker results and automated unit tests).
  Future<LocalImportResult> processPickedFiles({
    required List<PickedAudioFile> pickedFiles,
    required Set<String> existingUris,
    Set<String> existingFileSignatures = const <String>{},
    DateTime? importedAt,
  }) async {
    final seenUris = Set<String>.from(existingUris);
    final seenSignatures = Set<String>.from(existingFileSignatures);

    final validFiles = <PickedAudioFile>[];
    final unsupported = <String>[];
    var duplicateCount = 0;

    for (final file in pickedFiles) {
      final uri = file.uri.trim();
      if (uri.isEmpty) continue;

      final safeName = LocalAudioFormats.sanitizeMetadata(
        file.fileName.split(RegExp(r'[/\\]')).last,
        maxLength: 180,
      );
      if (!LocalAudioFormats.isSafeLocalUri(uri) ||
          file.sizeBytes < 0 ||
          file.sizeBytes > LocalAudioFormats.maxLocalAudioSizeBytes ||
          !LocalAudioFormats.isSupported(
            fileName: safeName,
            mimeType: file.mimeType,
          )) {
        unsupported.add(safeName.isNotEmpty ? safeName : 'unsupported_file');
        continue;
      }

      final signature = buildFileSignature(
        fileName: file.fileName,
        sizeBytes: file.sizeBytes,
      );
      final isDup =
          seenUris.contains(uri) ||
          (file.sizeBytes > 0 && seenSignatures.contains(signature));
      if (isDup) {
        duplicateCount++;
        continue;
      }

      seenUris.add(uri);
      if (file.sizeBytes > 0) {
        seenSignatures.add(signature);
      }
      validFiles.add(file);
    }

    if (validFiles.isEmpty) {
      return LocalImportResult(
        cancelled: false,
        duplicateCount: duplicateCount,
        unsupportedFiles: List<String>.unmodifiable(unsupported),
      );
    }

    final extracted = await _metadataService.extractTracks(
      pickedFiles: validFiles,
      importedAt: importedAt,
    );

    final accessibleTracks = <LocalTrackModel>[];
    final inaccessible = <String>[];
    for (final track in extracted) {
      if (track.isAccessible) {
        accessibleTracks.add(track);
      } else {
        inaccessible.add(track.fileName);
      }
    }

    AppLogger.info(
      'Local import completed: imported=${accessibleTracks.length}, '
      'duplicates=$duplicateCount, unsupported=${unsupported.length}, '
      'inaccessible=${inaccessible.length}',
      tag: 'LocalMusicImport',
    );

    return LocalImportResult(
      cancelled: false,
      importedTracks: List<LocalTrackModel>.unmodifiable(accessibleTracks),
      duplicateCount: duplicateCount,
      unsupportedFiles: List<String>.unmodifiable(unsupported),
      inaccessibleFiles: List<String>.unmodifiable(inaccessible),
    );
  }

  /// Builds a secondary duplicate-detection key combining normalized filename
  /// and byte size so selecting the same audio file through two different SAF
  /// roots still avoids duplicates.
  static String buildFileSignature({
    required String fileName,
    required int sizeBytes,
  }) {
    return '${fileName.trim().toLowerCase()}::$sizeBytes';
  }
}
