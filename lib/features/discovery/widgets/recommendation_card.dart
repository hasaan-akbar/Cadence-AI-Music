import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/recommendation_model.dart';

/// Card presenting a personalized recommendation with match explanation,
/// quick-play, queue, like persistence, and artist/album navigation actions
/// (SRS FR-DISC-01, FR-DISC-02).
class RecommendationCard extends StatelessWidget {
  const RecommendationCard({
    super.key,
    required this.recommendation,
    this.onTap,
    this.onQueueTap,
    this.onLikeTap,
    this.onArtistTap,
    this.onAlbumTap,
  });

  final RecommendationModel recommendation;
  final VoidCallback? onTap;
  final VoidCallback? onQueueTap;
  final VoidCallback? onLikeTap;
  final VoidCallback? onArtistTap;
  final VoidCallback? onAlbumTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final genreLabel = recommendation.genres.isNotEmpty
        ? recommendation.genres.first
        : null;

    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.sm + 4),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[Color(0xFF4C1D95), Color(0xFF0E7490)],
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child:
                    (recommendation.artworkUrl != null &&
                        recommendation.artworkUrl!.isNotEmpty)
                    ? Image.network(
                        recommendation.artworkUrl!,
                        cacheWidth: 160,
                        cacheHeight: 160,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.auto_awesome,
                          color: Color(0xFFE9DDFF),
                        ),
                      )
                    : const Icon(Icons.auto_awesome, color: Color(0xFFE9DDFF)),
              ),
              const SizedBox(width: AppDimensions.sm + 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (recommendation.reason.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0566D9).withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusFull,
                          ),
                        ),
                        child: Text(
                          recommendation.reason,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFD8E2FF),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      recommendation.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      <String>[
                        if (recommendation.artistName.isNotEmpty)
                          recommendation.artistName,
                        ?genreLabel,
                        if (recommendation.bpm != null)
                          '${recommendation.bpm} BPM',
                        if (recommendation.durationSeconds > 0)
                          recommendation.formattedDuration,
                      ].join(' • '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (onArtistTap != null || onAlbumTap != null) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          if (onArtistTap != null &&
                              recommendation.artistId.isNotEmpty)
                            InkWell(
                              onTap: onArtistTap,
                              borderRadius: BorderRadius.circular(4),
                              child: Text(
                                'Artist',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: const Color(0xFFD0BCFF),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          if (onAlbumTap != null &&
                              recommendation.albumId != null &&
                              recommendation.albumId!.isNotEmpty)
                            InkWell(
                              onTap: onAlbumTap,
                              borderRadius: BorderRadius.circular(4),
                              child: Text(
                                recommendation.albumTitle != null &&
                                        recommendation.albumTitle!.isNotEmpty
                                    ? 'Album: ${recommendation.albumTitle}'
                                    : 'View Album',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: const Color(0xFFADC6FF),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (onLikeTap != null)
                IconButton(
                  tooltip: recommendation.isLiked
                      ? 'Unlike track'
                      : 'Like track',
                  onPressed: onLikeTap,
                  icon: Icon(
                    recommendation.isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 20,
                    color: recommendation.isLiked
                        ? const Color(0xFFD0BCFF)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (onQueueTap != null)
                IconButton(
                  tooltip: 'Add to queue',
                  onPressed: onQueueTap,
                  icon: const Icon(Icons.queue_music_rounded, size: 20),
                ),
              Container(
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
            ],
          ),
        ),
      ),
    );
  }
}
