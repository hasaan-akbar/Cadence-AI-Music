import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../constants/api_constants.dart';
import 'cadence_artwork_fallback.dart';

/// Image wrapper supporting remote HTTP(S) URLs, relative backend media paths
/// (`/api/v1/media/...`), and local on-device artwork files (`file://` or
/// filesystem paths) with decoded-size caching and Cadence AI fallback handling.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 8.0,
  });

  final String? imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;

  static bool isLocalFileRef(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith('file://')) return true;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return false;
    }
    if (trimmed.startsWith('/api/') ||
        trimmed.startsWith('/ai/') ||
        trimmed.startsWith('/health')) {
      return false;
    }
    return trimmed.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(trimmed);
  }

  /// Resolves relative backend media URLs against [ApiConstants.baseUrl].
  static String resolveImageUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('/api/') ||
        trimmed.startsWith('/ai/') ||
        trimmed.startsWith('/health')) {
      return '${ApiConstants.baseUrl}$trimmed';
    }
    return trimmed;
  }

  static String _toLocalFilePath(String value) {
    final trimmed = value.trim();
    if (trimmed.startsWith('file://')) {
      return Uri.tryParse(trimmed)?.toFilePath() ?? trimmed;
    }
    return trimmed;
  }

  static int? _computeCacheDimension(double? logicalSize, double dpr) {
    if (logicalSize == null || !logicalSize.isFinite || logicalSize <= 0) {
      return null;
    }
    final pixels = (logicalSize * dpr).round();
    if (pixels <= 0) return null;
    return pixels.clamp(1, 4096);
  }

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim();
    final fallback = CadenceArtworkFallback(
      width: width,
      height: height,
      borderRadius: borderRadius,
    );

    if (url == null || url.isEmpty) {
      return fallback;
    }

    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final cacheWidth = _computeCacheDimension(width, dpr);
    final cacheHeight = _computeCacheDimension(height, dpr);

    if (!kIsWeb && isLocalFileRef(url)) {
      final file = File(_toLocalFilePath(url));
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.file(
          file,
          width: width,
          height: height,
          cacheWidth: cacheWidth,
          cacheHeight: cacheHeight,
          fit: fit,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }

    final resolvedUrl = resolveImageUrl(url);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.network(
        resolvedUrl,
        width: width,
        height: height,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        fit: fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
