import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../../core/constants/api_constants.dart';
import 'stream_security_policy.dart';
import '../../../core/utils/logger.dart';
import '../models/track_model.dart';

/// Resolves and caches album artwork to local files so Android's
/// `MediaSession` notification and lock screen always receive fast, reliable
/// `file://` artwork URIs — even for authenticated backend media endpoints or
/// on-device local tracks.
class MediaArtworkCacheService {
  MediaArtworkCacheService({Directory? cacheDirectory})
    : _explicitCacheDir = cacheDirectory;

  final Directory? _explicitCacheDir;
  final Map<String, Uri> _memoryCache = <String, Uri>{};
  final Set<String> _inFlightKeys = <String>{};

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
    if (raw == null || raw.isEmpty) return null;
    if (kIsWeb) return Uri.tryParse(raw);

    // 1. Local file path or file:// URI (e.g. extracted local music thumbnail).
    if (raw.startsWith('file://')) {
      final parsed = Uri.tryParse(raw);
      if (parsed != null) {
        try {
          if (await File.fromUri(parsed).exists()) {
            return parsed;
          }
        } catch (_) {
          return null;
        }
      }
      return null;
    }

    if (raw.startsWith('content://')) {
      return Uri.tryParse(raw);
    }

    final isRelativeBackendPath =
        raw.startsWith('/api/') ||
        raw.startsWith('/ai/') ||
        raw.startsWith('/health');

    if (!isRelativeBackendPath &&
        (raw.startsWith('/') || RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(raw))) {
      try {
        final file = File(raw);
        if (await file.exists()) {
          return file.uri;
        }
      } catch (_) {
        return null;
      }
      return null;
    }

    // 2. Remote URL or relative backend artwork path.
    final resolvedUrl = _resolveRemoteUrl(raw);
    if (resolvedUrl == null) return null;

    final cached = _memoryCache[resolvedUrl];
    if (cached != null) {
      if (cached.scheme != 'file' || await File.fromUri(cached).exists()) {
        return cached;
      }
      _memoryCache.remove(resolvedUrl);
    }

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      final parsed = Uri.tryParse(resolvedUrl);
      if (parsed != null) _memoryCache[resolvedUrl] = parsed;
      return parsed;
    }

    // 3. Disk cache lookup / download for fast lock screen & notification art.
    try {
      final cacheDir = await _ensureCacheDirectory();
      final key = _fnv1aHash(resolvedUrl);
      final targetFile = File('${cacheDir.path}${Platform.pathSeparator}$key.img');
      if (await targetFile.exists() && await targetFile.length() > 0) {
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
    return null;
  }

  /// Clears in-memory cache references (e.g. on sign-out).
  void clearMemoryCache() {
    _memoryCache.clear();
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
