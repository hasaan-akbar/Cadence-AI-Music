import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/home_feed_model.dart';

/// Ranked list of trending tracks ("Trending in AI Synthesis") matching the
/// Stitch `cadence_ai_home_music_discovery` design reference.
class TrendingSection extends StatelessWidget {
  const TrendingSection({
    super.key,
    this.tracks = const <HomeTrackItem>[],
    this.onTrackTap,
    this.onLikeTap,
    this.onMoreTap,
    this.onChartTap,
  });

  final List<HomeTrackItem> tracks;
  final ValueChanged<HomeTrackItem>? onTrackTap;
  final ValueChanged<HomeTrackItem>? onLikeTap;
  final ValueChanged<HomeTrackItem>? onMoreTap;
  final VoidCallback? onChartTap;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final listSurface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.trending_up,
                          size: 20,
                          color: Color(0xFF4AE176),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Trending in AI Synthesis',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Top algorithmic audio this week',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onChartTap != null)
                TextButton(
                  onPressed: onChartTap,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Chart 50'),
                      SizedBox(width: 4),
                      Icon(Icons.trending_up, size: 16),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppDimensions.sm + 2),
          Container(
            decoration: BoxDecoration(
              color: listSurface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < tracks.length; i++)
                  _TrendingTrackRow(
                    item: tracks[i],
                    rank: tracks[i].rank ?? (i + 1),
                    onTap: () => onTrackTap?.call(tracks[i]),
                    onLikeTap: onLikeTap == null
                        ? null
                        : () => onLikeTap!(tracks[i]),
                    onMoreTap: onMoreTap == null
                        ? null
                        : () => onMoreTap!(tracks[i]),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendingTrackRow extends StatelessWidget {
  const _TrendingTrackRow({
    required this.item,
    required this.rank,
    required this.onTap,
    required this.onLikeTap,
    required this.onMoreTap,
  });

  final HomeTrackItem item;
  final int rank;
  final VoidCallback onTap;
  final VoidCallback? onLikeTap;
  final VoidCallback? onMoreTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTop = rank == 1;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text(
                rank.toString().padLeft(2, '0'),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: isTop
                      ? const Color(0xFFD0BCFF)
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[Color(0xFF4C1D95), Color(0xFF1F1F28)],
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child:
                  (item.track.artworkUrl != null &&
                      item.track.artworkUrl!.isNotEmpty)
                  ? Image.network(
                      item.track.artworkUrl!,
                      width: 44,
                      height: 44,
                      cacheWidth: 120,
                      cacheHeight: 120,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.music_note,
                        size: 20,
                        color: Color(0xFFD0BCFF),
                      ),
                    )
                  : const Icon(
                      Icons.music_note,
                      size: 20,
                      color: Color(0xFFD0BCFF),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.artistName,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (item.playCount > 0) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.play_circle_outline,
                          size: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          item.formattedPlayCount,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Text(
              item.formattedDuration,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            IconButton(
              tooltip: item.isLiked ? 'Unlike track' : 'Like track',
              onPressed: onLikeTap,
              icon: Icon(
                item.isLiked ? Icons.favorite : Icons.favorite_border,
                size: 20,
                color: item.isLiked
                    ? const Color(0xFFFFB4AB)
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            IconButton(
              tooltip: 'Track options',
              onPressed: onMoreTap,
              icon: Icon(
                Icons.more_vert,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
