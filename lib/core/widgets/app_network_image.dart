import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'cadence_artwork_fallback.dart';

/// Image wrapper supporting both remote HTTP(S) URLs and local on-device
/// artwork files (`file://` or filesystem paths) with consistent Cadence AI
/// fallback handling.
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

  static String _toLocalFilePath(String value) {
    final trimmed = value.trim();
    if (trimmed.startsWith('file://')) {
      return Uri.tryParse(trimmed)?.toFilePath() ?? trimmed;
    }
    return trimmed;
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

    if (!kIsWeb && isLocalFileRef(url)) {
      final file = File(_toLocalFilePath(url));
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.file(
          file,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
