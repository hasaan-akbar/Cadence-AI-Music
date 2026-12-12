import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';

/// Track row displaying track number, title, real metadata badge, artist,
/// duration, like toggle, and contextual menu inside Album Details
/// (SRS FR-ALB-01, §18.4 64px row rhythm, Stitch `cadence_ai_album_details`).
class AlbumTrackTile extends StatelessWidget {
  const AlbumTrackTile({
    super.key,
    required this.trackNumber,
    required this.title,
    this.artistName,
    this.durationLabel,
    this.badgeLabel,
    this.isAiSynthesized = false,
    this.isCurrentTrack = false,
    this.isPlaying = false,
    this.isLiked = false,
    this.onTap,
    this.onToggleLike,
    this.onMoreTap,
  });

  final int trackNumber;
  final String title;
  final String? artistName;
  final String? durationLabel;
  final String? badgeLabel;
  final bool isAiSynthesized;
  final bool isCurrentTrack;
  final bool isPlaying;
  final bool isLiked;
  final VoidCallback? onTap;
  final VoidCallback? onToggleLike;
  final VoidCallback? onMoreTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final rowColor = isCurrentTrack
        ? (isDark
              ? const Color(0xFF1B1B24)
              : theme.colorScheme.primaryContainer.withValues(alpha: 0.35))
        : Colors.transparent;
    final paddedIndex = trackNumber.toString().padLeft(2, '0');

    return Material(
      color: rowColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.md,
            vertical: 10,
          ),
          child: Row(
            children: [
              // Track Number or Active Playback Indicator
              SizedBox(
                width: 26,
                child: Center(
                  child: isCurrentTrack
                      ? Icon(
                          isPlaying
                              ? Icons.graphic_eq_rounded
                              : Icons.play_arrow_rounded,
                          size: 18,
                          color: const Color(0xFFD0BCFF),
                        )
                      : Text(
                          paddedIndex,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),

              // Title, Optional Honest Metadata Badge & Artist Subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: isCurrentTrack
                                  ? const Color(0xFFD0BCFF)
                                  : theme.colorScheme.onSurface,
                              fontWeight: isCurrentTrack
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (badgeLabel != null && badgeLabel!.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: isAiSynthesized
                                  ? const Color(0xFFD0BCFF)
                                        .withValues(alpha: 0.16)
                                  : (isDark
                                        ? const Color(0xFF292933)
                                        : AppColors.cardLight),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              badgeLabel!,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: isAiSynthesized
                                    ? const Color(0xFFD0BCFF)
                                    : const Color(0xFFADC6FF),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (artistName != null && artistName!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        artistName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isCurrentTrack
                              ? const Color(0xFFD0BCFF).withValues(alpha: 0.85)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Duration Label
              if (durationLabel != null && durationLabel!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    durationLabel!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isCurrentTrack
                          ? const Color(0xFFD0BCFF)
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),

              // Like Toggle
              if (onToggleLike != null)
                IconButton(
                  tooltip: isLiked ? 'Unlike track' : 'Like track',
                  onPressed: onToggleLike,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  icon: Icon(
                    isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 18,
                    color: isLiked
                        ? const Color(0xFFD0BCFF)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),

              // Overflow Options
              if (onMoreTap != null)
                IconButton(
                  tooltip: 'Track options',
                  onPressed: onMoreTap,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 34,
                  ),
                  icon: Icon(
                    Icons.more_vert_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
