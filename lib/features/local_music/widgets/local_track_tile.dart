import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/cadence_artwork_fallback.dart';
import '../../music_player/widgets/mini_audio_visualizer.dart';
import '../models/local_track_model.dart';

/// Native Cadence AI song row for an imported on-device audio track.
class LocalTrackTile extends StatelessWidget {
  const LocalTrackTile({
    super.key,
    required this.track,
    required this.isPlaying,
    required this.onTap,
    required this.onMoreTap,
    this.isFavorite = false,
    this.onFavoriteTap,
    this.isActivelyPlaying,
    this.visualizerBands,
  });

  final LocalTrackModel track;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onMoreTap;
  final bool isFavorite;
  final VoidCallback? onFavoriteTap;
  final bool? isActivelyPlaying;
  final ValueListenable<List<double>>? visualizerBands;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tileBg = isPlaying
        ? (isDark ? const Color(0xFF262338) : AppColors.primary.withValues(alpha: 0.08))
        : (isDark ? const Color(0xFF1B1B24) : AppColors.cardLight);
    final borderColor = isPlaying
        ? const Color(0xFFA078FF).withValues(alpha: 0.45)
        : (isDark ? const Color(0xFF28283F) : AppColors.borderLight);
    final subtitleParts = <String>[
      track.artist,
      if (track.album != null && track.album!.trim().isNotEmpty) track.album!,
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: 4,
      ),
      child: Material(
        color: tileBg,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: InkWell(
          key: Key('local_track_tile_${track.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                _LocalTrackArtwork(
                  artworkPath: track.artworkPath,
                  isPlaying: isPlaying,
                  isAccessible: track.isAccessible,
                  seed: track.id,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: !track.isAccessible
                                    ? theme.colorScheme.onSurfaceVariant
                                    : (isPlaying
                                          ? const Color(0xFFD0BCFF)
                                          : theme.colorScheme.onSurface),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: !track.isAccessible
                                  ? const Color(0xFFFFB4AB).withValues(alpha: 0.16)
                                  : const Color(0xFFADC6FF).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              track.isAccessible ? track.formatBadge : 'MISSING',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: !track.isAccessible
                                    ? const Color(0xFFFFB4AB)
                                    : const Color(0xFFADC6FF),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitleParts.join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (isPlaying && visualizerBands != null) ...[
                  MiniAudioVisualizer(
                    bandsListenable: visualizerBands!,
                    isPlaying: isActivelyPlaying ?? true,
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  track.formattedDuration,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (onFavoriteTap != null)
                  IconButton(
                    key: Key('local_track_fav_${track.id}'),
                    tooltip: isFavorite
                        ? 'Remove from favorites'
                        : 'Add to favorites',
                    onPressed: onFavoriteTap,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      isFavorite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 19,
                      color: isFavorite
                          ? const Color(0xFFD0BCFF)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                IconButton(
                  key: Key('local_track_menu_${track.id}'),
                  tooltip: 'Track options',
                  onPressed: onMoreTap,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.more_vert_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LocalTrackArtwork extends StatelessWidget {
  const _LocalTrackArtwork({
    required this.artworkPath,
    required this.isPlaying,
    required this.isAccessible,
    required this.seed,
  });

  final String? artworkPath;
  final bool isPlaying;
  final bool isAccessible;
  final String seed;

  @override
  Widget build(BuildContext context) {
    final trimmed = artworkPath?.trim();
    Widget art;
    if (!kIsWeb && trimmed != null && trimmed.isNotEmpty) {
      final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
      final cacheDim = (48 * dpr).round();
      art = Image.file(
        File(trimmed),
        width: 48,
        height: 48,
        cacheWidth: cacheDim,
        cacheHeight: cacheDim,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackArt(),
      );
    } else {
      art = _fallbackArt();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          fit: StackFit.expand,
          children: [
            art,
            if (!isAccessible)
              Container(
                color: Colors.black.withValues(alpha: 0.6),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: Color(0xFFFFB4AB),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _fallbackArt() {
    return const CadenceArtworkFallback(
      width: 48,
      height: 48,
      borderRadius: 0,
    );
  }
}
