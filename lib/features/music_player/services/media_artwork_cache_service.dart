import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show Uint8List, rootBundle;

import '../../../core/constants/api_constants.dart';
import 'stream_security_policy.dart';
import '../../../core/utils/logger.dart';
import '../models/track_model.dart';

/// Resolves and caches album artwork to local files so Android's
/// `MediaSession` notification and lock screen always receive fast, reliable
/// `file://` artwork URIs — even for authenticated backend media endpoints,
/// on-device local tracks, or tracks without embedded cover art.
class MediaArtworkCacheService {
  MediaArtworkCacheService({
    Directory? cacheDirectory,
    Future<Uint8List?> Function()? fallbackAssetLoader,
  }) : _explicitCacheDir = cacheDirectory,
       _fallbackAssetLoader = fallbackAssetLoader;

  final Directory? _explicitCacheDir;
  final Future<Uint8List?> Function()? _fallbackAssetLoader;
  final Map<String, Uri> _memoryCache = <String, Uri>{};
  final Set<String> _inFlightKeys = <String>{};
  Uri? _cachedFallbackArtUri;

  static const String _fallbackAssetPath = 'screens/logo.png';
  static const String _fallbackCacheFileName = 'cadence_fallback_art.png';
  static const Duration _downloadTimeout = Duration(seconds: 5);
  static const int _maxArtworkBytes = 4 * 1024 * 1024; // 4 MB safety cap

  /// Resolves a playable/displayable artwork [Uri] for [track].
  ///
  /// - Local filesystem / `file://` thumbnails are returned immediately if the
  ///   file exists.
  /// - Remote HTTP(S) or relative `/api/...` artwork is cached to disk once
  ///   (attaching [accessToken] when pointing at the Cadence backend) so
  ///   notification & lock screen rendering never stalls or re-downloads.
  /// - Returns `null` safely when artwork is absent or unavailable.
  Future<Uri?> resolveArtUri(
    TrackModel track, {
    String? accessToken,
  }) async {
    final raw = track.artworkUrl?.trim();
    if (raw == null || raw.isEmpty) {
      return resolveFallbackArtUri();
    }
    if (kIsWeb) return Uri.tryParse(raw);

    // 1. Local file path or file:// URI (e.g. extracted Stage 1 local artwork).
    if (raw.startsWith('file://')) {
      final parsed = Uri.tryParse(raw);
      if (parsed != null) {
        try {
          if (await _isValidImageFile(File.fromUri(parsed))) {
            return parsed;
          }
        } catch (_) {
          // Fall through to Cadence AI fallback artwork.
        }
      }
      return resolveFallbackArtUri();
    }

    if (raw.startsWith('content://')) {
      return Uri.tryParse(raw) ?? await resolveFallbackArtUri();
    }

    final isRelativeBackendPath =
        raw.startsWith('/api/') ||
        raw.startsWith('/ai/') ||
        raw.startsWith('/health');

    if (!isRelativeBackendPath &&
        (raw.startsWith('/') || RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(raw))) {
      try {
        final file = File(raw);
        if (await _isValidImageFile(file)) {
          return file.uri;
        }
      } catch (_) {
        // Fall through to Cadence AI fallback artwork.
      }
      return resolveFallbackArtUri();
    }

    // 2. Remote URL or relative backend artwork path.
    final resolvedUrl = _resolveRemoteUrl(raw);
    if (resolvedUrl == null) return resolveFallbackArtUri();

    final cached = _memoryCache[resolvedUrl];
    if (cached != null) {
      if (cached.scheme != 'file' || await _isValidImageFile(File.fromUri(cached))) {
        return cached;
      }
      _memoryCache.remove(resolvedUrl);
    }

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      final parsed = Uri.tryParse(resolvedUrl);
      if (parsed != null) _memoryCache[resolvedUrl] = parsed;
      return parsed ?? await resolveFallbackArtUri();
    }

    // 3. Disk cache lookup / download for fast lock screen & notification art.
    try {
      final cacheDir = await _ensureCacheDirectory();
      final key = _fnv1aHash(resolvedUrl);
      final targetFile = File('${cacheDir.path}${Platform.pathSeparator}$key.img');
      if (await _isValidImageFile(targetFile)) {
        final uri = targetFile.uri;
        _memoryCache[resolvedUrl] = uri;
        return uri;
      }

      if (_inFlightKeys.contains(resolvedUrl)) {
        return Uri.tryParse(resolvedUrl);
      }

      _inFlightKeys.add(resolvedUrl);
      try {
        final downloaded = await _downloadToFile(
          url: resolvedUrl,
          targetFile: targetFile,
          accessToken: _shouldAttachAuth(resolvedUrl) ? accessToken : null,
        );
        if (downloaded != null) {
          _memoryCache[resolvedUrl] = downloaded;
          return downloaded;
        }
      } finally {
        _inFlightKeys.remove(resolvedUrl);
      }
    } catch (e) {
      AppLogger.warning(
        'Artwork cache lookup failed; falling back gracefully: $e',
        tag: 'MediaArtworkCache',
      );
    }

    final fallback = Uri.tryParse(resolvedUrl);
    if (fallback != null && !_shouldAttachAuth(resolvedUrl)) {
      return fallback;
    }
    return resolveFallbackArtUri();
  }

  /// Materializes and caches the Cadence AI fallback artwork locally so
  /// Android media notifications and lock-screen controls always have a valid
  /// `file://` brand cover when a track has missing or corrupted artwork.
  Future<Uri?> resolveFallbackArtUri() async {
    if (kIsWeb) return null;
    final cached = _cachedFallbackArtUri;
    if (cached != null) {
      try {
        if (await _isValidImageFile(File.fromUri(cached))) {
          return cached;
        }
      } catch (_) {
        // Re-materialize below.
      }
      _cachedFallbackArtUri = null;
    }

    try {
      final cacheDir = await _ensureCacheDirectory();
      final targetFile = File(
        '${cacheDir.path}${Platform.pathSeparator}$_fallbackCacheFileName',
      );
      if (await _isValidImageFile(targetFile)) {
        _cachedFallbackArtUri = targetFile.uri;
        return _cachedFallbackArtUri;
      }

      final bytes = await _loadFallbackAssetBytes();
      if (bytes == null || bytes.isEmpty || !_hasValidImageSignature(bytes)) {
        return null;
      }

      final tmp = File('${targetFile.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await tmp.rename(targetFile.path);
      _cachedFallbackArtUri = targetFile.uri;
      return _cachedFallbackArtUri;
    } catch (e) {
      AppLogger.warning(
        'Fallback notification artwork unavailable: $e',
        tag: 'MediaArtworkCache',
      );
      return null;
    }
  }

  Future<Uint8List?> _loadFallbackAssetBytes() async {
    final loader = _fallbackAssetLoader;
    if (loader != null) {
      return loader();
    }
    try {
      final data = await rootBundle.load(_fallbackAssetPath);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _isValidImageFile(File file) async {
    try {
      if (!await file.exists()) return false;
      final length = await file.length();
      if (length < 4 || length > _maxArtworkBytes) return false;
      final raf = await file.open();
      try {
        final header = await raf.read(12);
        return _hasValidImageSignature(header);
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }

  static bool _hasValidImageSignature(List<int> bytes) {
    if (bytes.length < 4) return false;
    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return true;
    }
    // GIF: 47 49 46 38
    if (bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }
    // WEBP: RIFF....WEBP
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    // BMP: 42 4D
    if (bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return true;
    }
    return false;
  }

  /// Clears in-memory cache references (e.g. on sign-out).
  void clearMemoryCache() {
    _memoryCache.clear();
    _cachedFallbackArtUri = null;
  }

  String? _resolveRemoteUrl(String raw) {
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    if (raw.startsWith('/api/') ||
        raw.startsWith('/ai/') ||
        raw.startsWith('/health')) {
      var base = ApiConstants.baseUrl.trim();
      while (base.endsWith('/')) {
        base = base.substring(0, base.length - 1);
      }
      if (base.endsWith('/api/v1') && raw.startsWith('/api/v1/')) {
        base = base.substring(0, base.length - '/api/v1'.length);
      }
      return '$base$raw';
    }
    return null;
  }

  bool _shouldAttachAuth(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    return StreamSecurityPolicy.isTrustedBackendOrigin(uri);
  }

  Future<Directory> _ensureCacheDirectory() async {
    final dir =
        _explicitCacheDir ??
        Directory(
          '${Directory.systemTemp.path}${Platform.pathSeparator}cadence_media_art',
        );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Uri?> _downloadToFile({
    required String url,
    required File targetFile,
    String? accessToken,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;

    final client = HttpClient()..connectionTimeout = _downloadTimeout;
    try {
      var currentUri = uri;
      var sendAuth =
          accessToken != null &&
          accessToken.isNotEmpty &&
          StreamSecurityPolicy.isTrustedBackendOrigin(currentUri);
      HttpClientResponse? response;

      for (var hop = 0; hop < 4; hop++) {
        final request = await client
            .getUrl(currentUri)
            .timeout(_downloadTimeout);
        request.followRedirects = false;
        if (sendAuth) {
          request.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $accessToken',
          );
        }
        final candidate = await request.close().timeout(_downloadTimeout);
        if (candidate.isRedirect) {
          final location = candidate.headers.value(HttpHeaders.locationHeader);
          await candidate.drain<void>();
          if (location == null || location.trim().isEmpty) return null;
          final nextUri = currentUri.resolve(location.trim());
          // Never forward Cadence Authorization across origins on redirect.
          sendAuth =
              sendAuth &&
              StreamSecurityPolicy.shouldPreserveAuthOnRedirect(
                currentUri,
                nextUri,
              );
          currentUri = nextUri;
          continue;
        }
        response = candidate;
        break;
      }

      if (response == null ||
          response.statusCode < 200 ||
          response.statusCode >= 300) {
        return null;
      }

      final bytes = <int>[];
      await for (final chunk in response.timeout(_downloadTimeout)) {
        bytes.addAll(chunk);
        if (bytes.length > _maxArtworkBytes) {
          return null;
        }
      }
      if (bytes.isEmpty) return null;

      final tmp = File('${targetFile.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await tmp.rename(targetFile.path);
      return targetFile.uri;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static String _fnv1aHash(String input) {
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
