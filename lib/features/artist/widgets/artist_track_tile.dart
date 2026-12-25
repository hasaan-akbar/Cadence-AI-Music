import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';

/// Ranked popular track row displayed on an artist profile
/// (SRS FR-ART-01, §18.4 64px row rhythm, Stitch `cadence_ai_artist_profile`).
class ArtistTrackTile extends StatelessWidget {
  const ArtistTrackTile({
    super.key,
    required this.rank,
    required this.title,
    required this.artistName,
    this.artworkUrl,
    this.durationLabel,
    this.playCount = 0,
    this.badgeLabel,
    this.isAiSynthesized = false,
    this.isCurrentTrack = false,
    this.isPlaying = false,
    this.isLiked = false,
    this.onTap,
    this.onToggleLike,
    this.onMoreTap,
  });

  final int rank;
  final String title;
  final String artistName;
  final String? artworkUrl;
  final String? durationLabel;
  final int playCount;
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
              ? const Color(0xFF292933)
              : theme.colorScheme.primaryContainer.withValues(alpha: 0.35))
        : Colors.transparent;
    final paddedRank = rank.toString().padLeft(2, '0');

    final subtitleParts = <String>[
      if (playCount > 0) '${Formatters.compactNumber(playCount)} plays',
      if (durationLabel != null && durationLabel!.isNotEmpty) durationLabel!,
      if (playCount <= 0 &&
          (durationLabel == null || durationLabel!.isEmpty) &&
          artistName.isNotEmpty)
        artistName,
    ];

    return Material(
      color: rowColor,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              // Rank or Active Playback Indicator
              SizedBox(
                width: 24,
                child: Center(
                  child: isCurrentTrack
                      ? Icon(
                          isPlaying
                              ? Icons.volume_up_rounded
                              : Icons.play_arrow_rounded,
                          size: 18,
                          color: const Color(0xFFD0BCFF),
                        )
                      : Text(
                          paddedRank,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),

              // 40x40 Track Thumbnail
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[Color(0xFF4C1D95), Color(0xFF0E7490)],
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: (artworkUrl != null && artworkUrl!.isNotEmpty)
                    ? Image.network(
                        artworkUrl!,
                        cacheWidth: 144,
                        cacheHeight: 144,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.music_note_rounded,
                          size: 18,
                          color: Color(0xFFE9DDFF),
                        ),
                      )
                    : const Icon(
                        Icons.music_note_rounded,
                        size: 18,
                        color: Color(0xFFE9DDFF),
                      ),
              ),
              const SizedBox(width: 12),

              // Title, Optional Honest Metadata Badge & Subtitle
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
                                        ? const Color(0xFF34343E)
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
                    const SizedBox(height: 2),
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
              const SizedBox(width: 4),

              // Heart Like Button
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
                    size: 19,
                    color: isLiked
                        ? const Color(0xFFD0BCFF)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),

              // Overflow Trigger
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
                    size: 19,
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
