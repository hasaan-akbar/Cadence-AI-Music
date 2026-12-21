import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../models/local_track_model.dart';

/// Raw file entry returned by the native Android SAF audio picker.
class PickedAudioFile {
  const PickedAudioFile({
    required this.uri,
    required this.fileName,
    this.mimeType,
    this.sizeBytes = 0,
    this.hasPersistablePermission = true,
  });

  final String uri;
  final String fileName;
  final String? mimeType;
  final int sizeBytes;
  final bool hasPersistablePermission;

  factory PickedAudioFile.fromMap(Map<Object?, Object?> map) {
    return PickedAudioFile(
      uri: (map['uri'] as String?)?.trim() ?? '',
      fileName: (map['fileName'] as String?)?.trim() ?? 'Unknown Audio',
      mimeType: (map['mimeType'] as String?)?.trim(),
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      hasPersistablePermission:
          (map['hasPersistablePermission'] as bool?) ?? false,
    );
  }
}

/// Raw selection response from the native file picker.
class AudioPickerResponse {
  const AudioPickerResponse({
    required this.cancelled,
    this.files = const <PickedAudioFile>[],
  });

  final bool cancelled;
  final List<PickedAudioFile> files;
}

/// Raw audio tag payload returned by Android `MediaMetadataRetriever`.
class ExtractedAudioMetadata {
  const ExtractedAudioMetadata({
    required this.uri,
    required this.fileName,
    this.mimeType,
    this.sizeBytes = 0,
    this.title,
    this.artist,
    this.album,
    this.durationMs = 0,
    this.trackNumber,
    this.artworkPath,
    this.isAccessible = true,
  });

  final String uri;
  final String fileName;
  final String? mimeType;
  final int sizeBytes;
  final String? title;
  final String? artist;
  final String? album;
  final int durationMs;
  final int? trackNumber;
  final String? artworkPath;
  final bool isAccessible;

  factory ExtractedAudioMetadata.fromMap(Map<Object?, Object?> map) {
    return ExtractedAudioMetadata(
      uri: (map['uri'] as String?)?.trim() ?? '',
      fileName: (map['fileName'] as String?)?.trim() ?? 'Unknown Audio',
      mimeType: (map['mimeType'] as String?)?.trim(),
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      title: (map['title'] as String?)?.trim(),
      artist: (map['artist'] as String?)?.trim(),
      album: (map['album'] as String?)?.trim(),
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      trackNumber: (map['trackNumber'] as num?)?.toInt(),
      artworkPath: (map['artworkPath'] as String?)?.trim(),
      isAccessible: (map['isAccessible'] as bool?) ?? true,
    );
  }
}

/// Raw MediaStore audio record returned by Android `scanDeviceAudio`.
class ScannedDeviceAudioTrack {
  const ScannedDeviceAudioTrack({
    required this.mediaStoreId,
    required this.uri,
    required this.fileName,
    this.title,
    this.artist,
    this.album,
    this.albumId,
    this.durationMs = 0,
    this.sizeBytes = 0,
    this.mimeType,
    this.trackNumber,
    this.dateAddedSeconds = 0,
    this.relativePath,
    this.artworkPath,
  });

  final int mediaStoreId;
  final String uri;
  final String fileName;
  final String? title;
  final String? artist;
  final String? album;
  final int? albumId;
  final int durationMs;
  final int sizeBytes;
  final String? mimeType;
  final int? trackNumber;
  final int dateAddedSeconds;
  final String? relativePath;
  final String? artworkPath;

  factory ScannedDeviceAudioTrack.fromMap(Map<Object?, Object?> map) {
    final rawArtwork = (map['artworkPath'] as String?)?.trim();
    return ScannedDeviceAudioTrack(
      mediaStoreId: (map['mediaStoreId'] as num?)?.toInt() ?? 0,
      uri: (map['uri'] as String?)?.trim() ?? '',
      fileName: (map['fileName'] as String?)?.trim() ?? 'Unknown Audio',
      title: (map['title'] as String?)?.trim(),
      artist: (map['artist'] as String?)?.trim(),
      album: (map['album'] as String?)?.trim(),
      albumId: (map['albumId'] as num?)?.toInt(),
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      mimeType: (map['mimeType'] as String?)?.trim(),
      trackNumber: (map['trackNumber'] as num?)?.toInt(),
      dateAddedSeconds: (map['dateAddedSeconds'] as num?)?.toInt() ?? 0,
      relativePath: (map['relativePath'] as String?)?.trim(),
      artworkPath: (rawArtwork != null && rawArtwork.isNotEmpty)
          ? rawArtwork
          : null,
    );
  }
}

/// Request entry for lazy batched local artwork extraction.
class ArtworkExtractionRequest {
  const ArtworkExtractionRequest({required this.uri, this.albumId});

  final String uri;
  final int? albumId;

  Map<String, Object?> toMap() => <String, Object?>{
    'uri': uri,
    if (albumId != null && albumId! > 0) 'albumId': albumId,
  };
}

/// Complete scan response returned by Android `scanDeviceAudio`.
class DeviceAudioScanResponse {
  const DeviceAudioScanResponse({
    this.totalDiscovered = 0,
    this.failedCount = 0,
    this.tracks = const <ScannedDeviceAudioTrack>[],
    this.permissionDenied = false,
  });

  final int totalDiscovered;
  final int failedCount;
  final List<ScannedDeviceAudioTrack> tracks;
  final bool permissionDenied;
}

/// Platform contract for native MediaStore audio scanning, SAF picking,
/// off-thread metadata extraction, URI readability checks, and app-private
/// storage directory discovery.
abstract interface class LocalMusicPlatformGateway {
  Future<DeviceAudioScanResponse> scanDeviceAudio();

  Stream<LocalScanProgress> get scanProgressStream;

  Future<AudioPickerResponse> pickAudioFiles();

  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(List<String> uris);

  Future<Map<String, String?>> extractArtworkBatch(
    List<ArtworkExtractionRequest> requests,
  );

  Future<Map<String, bool>> checkUrisAccessible(List<String> uris);

  Future<void> releaseUriPermission({String? uri, String? artworkPath});

  Future<String?> getStorageDirectory();
}

/// Production [MethodChannel] & [EventChannel] gateway backed by Android
/// `LocalMusicChannelHandler`.
class LocalMusicPlatformChannel implements LocalMusicPlatformGateway {
  LocalMusicPlatformChannel({
    MethodChannel? channel,
    EventChannel? scanProgressChannel,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _scanProgressChannel =
           scanProgressChannel ?? const EventChannel(scanProgressChannelName);

  static const String channelName = 'com.cadence_ai/local_music';
  static const String scanProgressChannelName =
      'com.cadence_ai/local_music_scan_progress';

  final MethodChannel _channel;
  final EventChannel _scanProgressChannel;

  @override
  Stream<LocalScanProgress> get scanProgressStream {
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) {
      return const Stream<LocalScanProgress>.empty();
    }
    return _scanProgressChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) {
          final map = Map<Object?, Object?>.from(event as Map);
          return LocalScanProgress(
            totalDiscovered: (map['totalDiscovered'] as num?)?.toInt() ?? 0,
            processedCount: (map['processedCount'] as num?)?.toInt() ?? 0,
            failedCount: (map['failedCount'] as num?)?.toInt() ?? 0,
            isComplete: (map['isComplete'] as bool?) ?? false,
            phaseMessage: 'Scanning device audio...',
          );
        });
  }

  @override
  Future<DeviceAudioScanResponse> scanDeviceAudio() async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'scanDeviceAudio',
      );
      if (raw == null) {
        return const DeviceAudioScanResponse();
      }
      final rawTracks = raw['tracks'];
      final tracks = rawTracks is List
          ? rawTracks
                .whereType<Map<Object?, Object?>>()
                .map(ScannedDeviceAudioTrack.fromMap)
                .where((t) => t.uri.isNotEmpty)
                .toList(growable: false)
          : const <ScannedDeviceAudioTrack>[];
      return DeviceAudioScanResponse(
        totalDiscovered: (raw['totalDiscovered'] as num?)?.toInt() ?? tracks.length,
        failedCount: (raw['failedCount'] as num?)?.toInt() ?? 0,
        tracks: tracks,
      );
    } on MissingPluginException {
      throw UnsupportedError(
        'Automatic device audio scanning is available on Android devices.',
      );
    } on PlatformException catch (e) {
      if (e.code == 'PERMISSION_DENIED') {
        return const DeviceAudioScanResponse(permissionDenied: true);
      }
      throw StateError(
        e.message ?? 'Unable to scan your device audio library.',
      );
    }
  }

  @override
  Future<AudioPickerResponse> pickAudioFiles() async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'pickAudioFiles',
      );
      if (raw == null) {
        return const AudioPickerResponse(cancelled: true);
      }
      final cancelled = (raw['cancelled'] as bool?) ?? false;
      final rawFiles = raw['files'];
      final files = rawFiles is List
          ? rawFiles
                .whereType<Map<Object?, Object?>>()
                .map(PickedAudioFile.fromMap)
                .where((f) => f.uri.isNotEmpty)
                .toList(growable: false)
          : const <PickedAudioFile>[];
      return AudioPickerResponse(cancelled: cancelled, files: files);
    } on MissingPluginException {
      throw UnsupportedError(
        'Native audio file picker is available on Android devices.',
      );
    } on PlatformException catch (e) {
      throw StateError(e.message ?? 'Unable to open audio file picker.');
    }
  }

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<String> uris,
  ) async {
    if (uris.isEmpty) return const <ExtractedAudioMetadata>[];
    try {
      final raw = await _channel.invokeListMethod<Object?>(
        'extractMetadataBatch',
        <String, Object?>{'uris': uris},
      );
      if (raw == null) return const <ExtractedAudioMetadata>[];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(ExtractedAudioMetadata.fromMap)
          .where((m) => m.uri.isNotEmpty)
          .toList(growable: false);
    } on MissingPluginException {
      return uris
          .map((uri) => _fallbackDesktopMetadata(uri))
          .toList(growable: false);
    }
  }

  @override
  Future<Map<String, String?>> extractArtworkBatch(
    List<ArtworkExtractionRequest> requests,
  ) async {
    if (requests.isEmpty) return const <String, String?>{};
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'extractArtworkBatch',
        <String, Object?>{
          'items': requests.map((r) => r.toMap()).toList(growable: false),
        },
      );
      if (raw == null) return const <String, String?>{};
      final result = <String, String?>{};
      for (final entry in raw.entries) {
        if (entry.key is String) {
          final val = (entry.value as String?)?.trim();
          result[entry.key! as String] =
              (val != null && val.isNotEmpty) ? val : null;
        }
      }
      return result;
    } on MissingPluginException {
      return const <String, String?>{};
    } on PlatformException {
      return const <String, String?>{};
    }
  }

  @override
  Future<Map<String, bool>> checkUrisAccessible(List<String> uris) async {
    if (uris.isEmpty) return const <String, bool>{};
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'checkUrisAccessible',
        <String, Object?>{'uris': uris},
      );
      if (raw == null) {
        return <String, bool>{for (final u in uris) u: true};
      }
      final result = <String, bool>{};
      for (final entry in raw.entries) {
        if (entry.key is String && entry.value is bool) {
          result[entry.key! as String] = entry.value! as bool;
        }
      }
      return result;
    } on MissingPluginException {
      return _fallbackFileCheck(uris);
    }
  }

  @override
  Future<void> releaseUriPermission({String? uri, String? artworkPath}) async {
    try {
      await _channel.invokeMethod<bool>(
        'releaseUriPermission',
        <String, Object?>{'uri': uri, 'artworkPath': artworkPath},
      );
    } on MissingPluginException {
      // No-op on non-Android platforms or headless tests.
    } on PlatformException {
      // Best-effort permission release.
    }
  }

  @override
  Future<String?> getStorageDirectory() async {
    try {
      final dir = await _channel.invokeMethod<String>('getStorageDirectory');
      if (dir != null && dir.trim().isNotEmpty) {
        return dir.trim();
      }
    } on MissingPluginException {
      // Fall back to system temp/app dir on non-Android platforms.
    } on PlatformException {
      // Ignore and fall back below.
    }
    if (kIsWeb) return null;
    try {
      return Directory.systemTemp.path;
    } catch (_) {
      return null;
    }
  }

  static ExtractedAudioMetadata _fallbackDesktopMetadata(String uri) {
    final parsed = Uri.tryParse(uri);
    final path = parsed?.scheme == 'file' ? parsed!.toFilePath() : uri;
    final file = File(path);
    final exists = !kIsWeb && file.existsSync();
    final name = path.split(RegExp(r'[/\\]')).last;
    return ExtractedAudioMetadata(
      uri: uri,
      fileName: name.isNotEmpty ? name : 'Unknown Audio',
      sizeBytes: exists ? file.lengthSync() : 0,
      isAccessible: exists,
    );
  }

  static Map<String, bool> _fallbackFileCheck(List<String> uris) {
    final result = <String, bool>{};
    for (final uri in uris) {
      if (uri.startsWith('content://')) {
        result[uri] = true;
      } else if (kIsWeb) {
        result[uri] = false;
      } else {
        final parsed = Uri.tryParse(uri);
        final path = parsed?.scheme == 'file' ? parsed!.toFilePath() : uri;
        result[uri] = File(path).existsSync();
      }
    }
    return result;
  }
}
