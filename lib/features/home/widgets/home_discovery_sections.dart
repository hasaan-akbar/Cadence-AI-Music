import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../shared/enums/audio_source_type.dart';
import '../../music_player/models/track_model.dart';

/// Reusable horizontal artwork-card discovery carousel for Home screen sections
/// (Recently Played, Made For You, Trending Music, You May Like).
class HomeTrackCarouselSection extends StatelessWidget {
  const HomeTrackCarouselSection({
    super.key,
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.onTrackTap,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
    this.emptyMessage,
    this.emptyIcon = Icons.music_note_rounded,
    this.actionLabel,
    this.onActionTap,
    this.showProviderBadge = true,
  });

  final String title;
  final String subtitle;
  final List<TrackModel> tracks;
  final ValueChanged<TrackModel> onTrackTap;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final String? emptyMessage;
  final IconData emptyIcon;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final bool showProviderBadge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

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
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (actionLabel != null && onActionTap != null)
                TextButton(
                  onPressed: onActionTap,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(actionLabel!),
                      const SizedBox(width: 2),
                      const Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppDimensions.sm + 4),
        if (isLoading && tracks.isEmpty)
          SizedBox(
            height: 204,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              itemCount: 4,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AppDimensions.sm + 4),
              itemBuilder: (_, _) => _TrackCardSkeleton(color: cardSurface),
            ),
          )
        else if (errorMessage != null && tracks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppDimensions.md),
              decoration: BoxDecoration(
                color: cardSurface,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.cloud_off_rounded,
                    color: Color(0xFFD0BCFF),
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      errorMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (onRetry != null)
                    TextButton(onPressed: onRetry, child: const Text('Retry')),
                ],
              ),
            ),
          )
        else if (tracks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppDimensions.md),
              decoration: BoxDecoration(
                color: cardSurface,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
              child: Row(
                children: [
                  Icon(emptyIcon, color: const Color(0xFFD0BCFF), size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      emptyMessage ?? 'No tracks available right now.',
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
            height: 210,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              itemCount: tracks.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AppDimensions.sm + 4),
              itemBuilder: (context, index) {
                final track = tracks[index];
                return _HomeDiscoveryTrackCard(
                  track: track,
                  surfaceColor: cardSurface,
                  showProviderBadge: showProviderBadge,
                  onTap: () => onTrackTap(track),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _HomeDiscoveryTrackCard extends StatelessWidget {
  const _HomeDiscoveryTrackCard({
    required this.track,
    required this.surfaceColor,
    required this.showProviderBadge,
    required this.onTap,
  });

  final TrackModel track;
  final Color surfaceColor;
  final bool showProviderBadge;
  final VoidCallback onTap;

  String? _providerLabel() {
    switch (track.sourceType) {
      case AudioSourceType.audius:
        return 'Audius';
      case AudioSourceType.jamendo:
        return 'Jamendo';
      case AudioSourceType.local:
        return 'Local';
      case AudioSourceType.online:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badge = showProviderBadge ? _providerLabel() : null;

    return SizedBox(
      width: 146,
      child: Material(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  AppNetworkImage(
                    imageUrl: track.artworkUrl,
                    width: 146,
                    height: 136,
                    fit: BoxFit.cover,
                  ),
                  if (badge != null)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D0D16).withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: track.isAudius
                                ? const Color(0xFFA078FF).withValues(alpha: 0.7)
                                : const Color(0xFFADC6FF).withValues(alpha: 0.6),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          badge,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: track.isAudius
                                ? const Color(0xFFD0BCFF)
                                : const Color(0xFFADC6FF),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: <Color>[Color(0xFFA078FF), Color(0xFF5A8BFF)],
                        ),
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.artistName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackCardSkeleton extends StatelessWidget {
  const _TrackCardSkeleton({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 146,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 136,
            decoration: BoxDecoration(
              color: const Color(0xFF292933).withValues(alpha: 0.7),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppDimensions.radiusMd),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 12,
                  width: 100,
                  decoration: BoxDecoration(
                    color: const Color(0xFF292933),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 10,
                  width: 72,
                  decoration: BoxDecoration(
                    color: const Color(0xFF292933),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Lightweight display item for the Home "Your Playlists" section supporting
/// both cloud playlists (`PlaylistProvider`) and local playlists.
class HomePlaylistCardItem {
  const HomePlaylistCardItem({
    required this.id,
    required this.title,
    required this.trackCount,
    this.coverUrl,
    this.isLocal = false,
  });

  final String id;
  final String title;
  final int trackCount;
  final String? coverUrl;
  final bool isLocal;
}

/// Horizontal carousel for the Home "Your Playlists" discovery section.
class HomePlaylistsCarouselSection extends StatelessWidget {
  const HomePlaylistsCarouselSection({
    super.key,
    required this.playlists,
    required this.onPlaylistTap,
    required this.onSeeAllTap,
    this.isLoading = false,
  });

  final List<HomePlaylistCardItem> playlists;
  final ValueChanged<HomePlaylistCardItem> onPlaylistTap;
  final VoidCallback onSeeAllTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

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
                      'Your Playlists',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Jump straight into your curated collections',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: onSeeAllTap,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('All Playlists'),
                    SizedBox(width: 2),
                    Icon(Icons.chevron_right, size: 16),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppDimensions.sm + 4),
        if (isLoading && playlists.isEmpty)
          SizedBox(
            height: 152,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              itemCount: 3,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AppDimensions.sm + 4),
              itemBuilder: (_, _) => Container(
                width: 156,
                decoration: BoxDecoration(
                  color: cardSurface,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                ),
              ),
            ),
          )
        else if (playlists.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppDimensions.md),
              decoration: BoxDecoration(
                color: cardSurface,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.queue_music_rounded,
                    color: Color(0xFFADC6FF),
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Create or save playlists to access them quickly from Home.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(onPressed: onSeeAllTap, child: const Text('Open')),
                ],
              ),
            ),
          )
        else
          SizedBox(
            height: 162,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              itemCount: playlists.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AppDimensions.sm + 4),
              itemBuilder: (context, index) {
                final playlist = playlists[index];
                return SizedBox(
                  width: 156,
                  child: Material(
                    color: cardSurface,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onPlaylistTap(playlist),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (playlist.coverUrl != null &&
                              playlist.coverUrl!.isNotEmpty)
                            AppNetworkImage(
                              imageUrl: playlist.coverUrl,
                              width: 156,
                              height: 98,
                              fit: BoxFit.cover,
                            )
                          else
                            Container(
                              width: 156,
                              height: 98,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    Color(0xFF4C2889),
                                    Color(0xFF1A2A5C),
                                  ],
                                ),
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.queue_music_rounded,
                                  size: 34,
                                  color: Color(0xFFD0BCFF),
                                ),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  playlist.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${playlist.trackCount} ${playlist.trackCount == 1 ? 'track' : 'tracks'}'
                                  '${playlist.isLocal ? ' • Local' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
