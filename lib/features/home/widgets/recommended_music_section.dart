import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/home_feed_model.dart';

/// 2x2 AI Recommendation Grid ("Unexplored Frequencies") unifying Stitch
/// `cadence_ai_home_discovery` and `cadence_ai_home_music_discovery`.
class RecommendedMusicSection extends StatelessWidget {
  const RecommendedMusicSection({
    super.key,
    this.tracks = const <HomeTrackItem>[],
    this.onTrackTap,
    this.onTuneTap,
  });

  final List<HomeTrackItem> tracks;
  final ValueChanged<HomeTrackItem>? onTrackTap;
  final VoidCallback? onTuneTap;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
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
                    Text(
                      'Unexplored Frequencies',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Tailored clusters expanding beyond your comfort zone',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTuneTap != null)
                Tooltip(
                  message: 'Tune recommendations',
                  child: Material(
                    color: theme.brightness == Brightness.dark
                        ? const Color(0xFF292933)
                        : AppColors.cardLight,
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: onTuneTap,
                      customBorder: const CircleBorder(),
                      child: const SizedBox(
                        width: 34,
                        height: 34,
                        child: Icon(
                          Icons.tune,
                          size: 18,
                          color: Color(0xFFD0BCFF),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppDimensions.sm + 4),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tracks.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.72,
            ),
            itemBuilder: (context, index) {
              final item = tracks[index];
              return _RecommendationGridCard(
                item: item,
                index: index,
                onTap: () => onTrackTap?.call(item),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RecommendationGridCard extends StatelessWidget {
  const _RecommendationGridCard({
    required this.item,
    required this.index,
    required this.onTap,
  });

  final HomeTrackItem item;
  final int index;
  final VoidCallback onTap;

  static const List<List<Color>> _palettes = <List<Color>>[
    <Color>[Color(0xFF312E81), Color(0xFF0F172A)],
    <Color>[Color(0xFF0E7490), Color(0xFF1E1B4B)],
    <Color>[Color(0xFF5B21B6), Color(0xFF111827)],
    <Color>[Color(0xFF7C3AED), Color(0xFF1F1F28)],
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final colors = _palettes[index % _palettes.length];
    final genreLabel = item.genres.isNotEmpty
        ? item.genres.first
        : (item.categories.isNotEmpty ? item.categories.first : 'Discovery');

    return Material(
      color: cardSurface,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusSm,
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
                              cacheWidth: 360,
                              cacheHeight: 360,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => _fallbackArt(),
                            )
                          : _fallbackArt(),
                    ),
                    if (item.recommendationReason != null &&
                        item.recommendationReason!.isNotEmpty)
                      Positioned(
                        top: 8,
                        left: 8,
                        right: 8,
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0D0D16)
                                  .withValues(alpha: 0.82),
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusFull,
                              ),
                            ),
                            child: Text(
                              item.recommendationReason!,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: const Color(0xFF4AE176),
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFA078FF),
                        ),
                        child: const Icon(
                          Icons.play_arrow,
                          size: 18,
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
              const SizedBox(height: 2),
              Text(
                '${item.artistName} • ${item.formattedDuration}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                genreLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: const Color(0xFFD0BCFF),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _fallbackArt() {
    return const Center(
      child: Icon(Icons.auto_awesome, size: 34, color: Color(0xFFE9DDFF)),
    );
  }
}
