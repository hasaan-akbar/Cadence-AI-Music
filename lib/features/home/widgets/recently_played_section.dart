import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/home_feed_model.dart';

/// Horizontal carousel of recently played tracks ("Recently Resonated").
class RecentlyPlayedSection extends StatelessWidget {
  const RecentlyPlayedSection({
    super.key,
    this.tracks = const <HomeTrackItem>[],
    this.onTrackTap,
    this.onSeeAllTap,
  });

  final List<HomeTrackItem> tracks;
  final ValueChanged<HomeTrackItem>? onTrackTap;
  final VoidCallback? onSeeAllTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recently Resonated',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Instant playback continuity',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onSeeAllTap != null)
                TextButton(
                  onPressed: onSeeAllTap,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('See all'),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppDimensions.sm + 2),
        if (tracks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppDimensions.md),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1B1B24) : AppColors.cardLight,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.history_rounded,
                    color: Color(0xFFD0BCFF),
                    size: 22,
                  ),
                  const SizedBox(width: AppDimensions.sm + 4),
                  Expanded(
                    child: Text(
                      'Tracks you play will appear here for instant replay.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SizedBox(
            height: 196,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              itemCount: tracks.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AppDimensions.sm + 4),
              itemBuilder: (context, index) {
                final item = tracks[index];
                return _RecentlyPlayedCard(
                  item: item,
                  index: index,
                  onTap: () => onTrackTap?.call(item),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _RecentlyPlayedCard extends StatelessWidget {
  const _RecentlyPlayedCard({
    required this.item,
    required this.index,
    required this.onTap,
  });

  final HomeTrackItem item;
  final int index;
  final VoidCallback onTap;

  static const List<List<Color>> _palettes = <List<Color>>[
    <Color>[Color(0xFF4C1D95), Color(0xFF1E1B4B)],
    <Color>[Color(0xFF1D4ED8), Color(0xFF0F172A)],
    <Color>[Color(0xFF6D28D9), Color(0xFF312E81)],
    <Color>[Color(0xFF047857), Color(0xFF111827)],
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = _palettes[index % _palettes.length];

    return SizedBox(
      width: 144,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 144,
              height: 144,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusMd,
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: colors,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child:
                        (item.track.artworkUrl != null &&
                            item.track.artworkUrl!.isNotEmpty)
                        ? Image.network(
                            item.track.artworkUrl!,
                            width: 144,
                            height: 144,
                            cacheWidth: 320,
                            cacheHeight: 320,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => _fallbackArtwork(),
                          )
                        : _fallbackArtwork(),
                  ),
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFA078FF),
                      ),
                      child: const Icon(
                        Icons.play_arrow,
                        size: 20,
                        color: Color(0xFF3C0091),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppDimensions.sm),
            Text(
              item.title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              item.artistName,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  static Widget _fallbackArtwork() {
    return const Center(
      child: Icon(Icons.album_outlined, size: 42, color: Color(0xFFE9DDFF)),
    );
  }
}
