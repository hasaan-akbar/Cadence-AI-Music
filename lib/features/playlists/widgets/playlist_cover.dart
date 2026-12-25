import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/widgets/app_network_image.dart';
import '../models/playlist_model.dart';

/// Artwork cover display for a playlist supporting:
/// - In-memory local preview bytes ([previewBytes]) before GridFS upload
/// - Curated nocturnal preset themes (`preset:<key>`)
/// - Backend GridFS stream paths (`/api/v1/media/<id>/stream`) and HTTPS URLs
/// - Graceful acoustic gradient fallback when artwork is unavailable.
class PlaylistCover extends StatelessWidget {
  const PlaylistCover({
    super.key,
    this.coverUrl,
    this.previewBytes,
    this.size = 160,
    this.borderRadius = 14,
    this.isAiGenerated = false,
    this.seedKey,
  });

  final String? coverUrl;
  final Uint8List? previewBytes;
  final double size;
  final double borderRadius;
  final bool isAiGenerated;
  final String? seedKey;

  @override
  Widget build(BuildContext context) {
    final localBytes = previewBytes;
    if (localBytes != null && localBytes.isNotEmpty) {
      final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
      final cacheDim = (size * dpr).round().clamp(32, 1024);
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.memory(
          localBytes,
          width: size,
          height: size,
          cacheWidth: cacheDim,
          cacheHeight: cacheDim,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _buildGradientArt(
            palette: _fallbackGradient(seedKey ?? '', isAiGenerated),
          ),
        ),
      );
    }

    final trimmed = coverUrl?.trim();
    final preset = PlaylistCoverPreset.fromRef(trimmed);
    if (preset != null) {
      return _buildGradientArt(
        palette: preset.colors.map(Color.new).toList(growable: false),
      );
    }

    if (trimmed != null && trimmed.isNotEmpty) {
      final isBackendRelativePath =
          trimmed.startsWith('/api/') ||
          trimmed.startsWith('/ai/') ||
          trimmed.startsWith('/health');
      final resolvedUrl = isBackendRelativePath
          ? '${ApiConstants.baseUrl}$trimmed'
          : trimmed;
      return AppNetworkImage(
        imageUrl: resolvedUrl,
        width: size,
        height: size,
        borderRadius: borderRadius,
      );
    }

    return _buildGradientArt(
      palette: _fallbackGradient(seedKey ?? '', isAiGenerated),
    );
  }

  Widget _buildGradientArt({required List<Color> palette}) {
    final iconSize = (size * 0.34).clamp(22.0, 48.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: palette,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              top: -size * 0.18,
              right: -size * 0.18,
              child: Container(
                width: size * 0.72,
                height: size * 0.72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Icon(
              isAiGenerated
                  ? Icons.auto_awesome_rounded
                  : Icons.queue_music_rounded,
              size: iconSize,
              color: const Color(0xFFE4E0EE).withValues(alpha: 0.92),
            ),
          ],
        ),
      ),
    );
  }

  List<Color> _fallbackGradient(String seed, bool ai) {
    if (ai) {
      return const <Color>[Color(0xFF4C338F), Color(0xFF1E2244)];
    }
    const palettes = <List<Color>>[
      <Color>[Color(0xFF39286A), Color(0xFF17182B)],
      <Color>[Color(0xFF243A69), Color(0xFF141628)],
      <Color>[Color(0xFF472B66), Color(0xFF1B1930)],
      <Color>[Color(0xFF283E5E), Color(0xFF161626)],
    ];
    final hash = seed.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return palettes[hash % palettes.length];
  }
}
