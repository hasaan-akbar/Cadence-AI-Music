import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../models/online_track_model.dart';
import '../providers/online_music_provider.dart';
import '../screens/online_album_detail_screen.dart';
import '../screens/online_artist_detail_screen.dart';

/// Online Jamendo Music Discovery section embedded into the Home screen:
/// - Trending online tracks (artwork, title, artist, play via unified PlayerProvider)
/// - Real Jamendo genre chips & genre-filtered tracks
/// - Track metadata details sheet (`GET /api/v1/music/online/track/:id`)
class OnlineMusicDiscoverySection extends StatefulWidget {
  const OnlineMusicDiscoverySection({super.key});

  @override
  State<OnlineMusicDiscoverySection> createState() =>
      _OnlineMusicDiscoverySectionState();
}

class _OnlineMusicDiscoverySectionState
    extends State<OnlineMusicDiscoverySection> {
  bool _triggeredLoad = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_triggeredLoad) return;
    final provider = _maybeRead<OnlineMusicProvider>(context);
    if (provider != null &&
        !provider.hasLoadedDiscovery &&
        !provider.isLoadingDiscovery) {
      _triggeredLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadDiscovery();
        }
      });
    }
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _playOnlineTrack(
    OnlineTrackModel track,
    List<OnlineTrackModel> contextList,
  ) async {
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;
    final queueTracks = contextList
        .where((t) => t.isPlayable)
        .map((t) => t.toTrackModel())
        .toList(growable: false);
    final selected = track.toTrackModel();
    final idx = queueTracks.indexWhere((t) => t.id == selected.id);
    await player.playTrack(
      selected,
      queue: queueTracks.isNotEmpty ? queueTracks : <TrackModel>[selected],
      queueIndex: idx >= 0 ? idx : 0,
      contextLabel: 'Online Music • Jamendo',
    );
  }

  Future<void> _openTrackDetails(
    OnlineMusicProvider onlineProvider,
    OnlineTrackModel track,
    List<OnlineTrackModel> contextList,
  ) async {
    final detailed = await onlineProvider.fetchTrackDetails(track.id) ?? track;
    if (!mounted) return;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark
          ? const Color(0xFF1B1B26)
          : theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppDimensions.radiusLg),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AppNetworkImage(
                        imageUrl: detailed.albumImage,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            detailed.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            detailed.artistName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (detailed.albumName != null &&
                              detailed.albumName!.isNotEmpty)
                            Text(
                              detailed.albumName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _MetaPill(label: 'Duration: ${detailed.formattedDuration}'),
                    if (detailed.genre != null && detailed.genre!.isNotEmpty)
                      _MetaPill(label: 'Genre: ${detailed.genre}'),
                    if (detailed.releaseDate != null &&
                        detailed.releaseDate!.isNotEmpty)
                      _MetaPill(label: 'Released: ${detailed.releaseDate}'),
                    _MetaPill(
                      label: detailed.audioDownloadAllowed
                          ? 'Download Permitted'
                          : 'Stream Only',
                    ),
                    if (detailed.licenseName != null &&
                        detailed.licenseName!.isNotEmpty)
                      _MetaPill(label: detailed.licenseName!),
                  ],
                ),
                if (detailed.attributionText != null &&
                    detailed.attributionText!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    detailed.attributionText!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if ((detailed.artistId != null &&
                        detailed.artistId!.isNotEmpty) ||
                    (detailed.albumId != null &&
                        detailed.albumId!.isNotEmpty)) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (detailed.artistId != null &&
                          detailed.artistId!.isNotEmpty)
                        TextButton.icon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => OnlineArtistDetailScreen(
                                  artistId: detailed.artistId!,
                                  initialArtistName: detailed.artistName,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.person_rounded, size: 16),
                          label: const Text('View Artist'),
                        ),
                      if (detailed.albumId != null &&
                          detailed.albumId!.isNotEmpty)
                        TextButton.icon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => OnlineAlbumDetailScreen(
                                  albumId: detailed.albumId!,
                                  initialAlbumName: detailed.albumName,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.album_rounded, size: 16),
                          label: const Text('View Album'),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _playOnlineTrack(detailed, contextList);
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFA078FF),
                          foregroundColor: const Color(0xFF23005C),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play Now'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _maybeRead<QueueProvider>(context)
                            ?.addToQueue(detailed.toTrackModel());
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Added "${detailed.name}" to playing queue.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.queue_music_rounded, size: 18),
                      label: const Text('Queue'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = _maybeRead<OnlineMusicProvider>(context);
    if (provider == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Consumer<OnlineMusicProvider>(
      builder: (context, online, _) {
        final activeTracks = online.selectedGenre != null
            ? online.genreTracks
            : online.trendingTracks;
        final currentTrackId = context.select<PlayerProvider?, String?>(
          (p) => p?.state.currentTrack?.id,
        );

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
                          'Online Music • Jamendo',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          online.selectedGenre != null
                              ? 'Genre: ${online.selectedGenre}'
                              : 'Weekly Popularity Chart (Jamendo)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh online music',
                    onPressed: online.isLoadingDiscovery
                        ? null
                        : () => online.loadDiscovery(refresh: true),
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ],
              ),
            ),
            if (online.genres.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.md,
                  ),
                  itemCount: online.genres.take(12).length + 1,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      final selected = online.selectedGenre == null;
                      return ChoiceChip(
                        label: const Text('Trending'),
                        selected: selected,
                        onSelected: (_) => online.selectGenre(null),
                      );
                    }
                    final genre = online.genres[index - 1];
                    final selected = online.selectedGenre == genre.id;
                    return ChoiceChip(
                      label: Text(genre.name),
                      selected: selected,
                      onSelected: (_) => online.selectGenre(genre.id),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (online.isLoadingDiscovery || online.isLoadingGenreTracks)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFFA078FF)),
                ),
              )
            else if ((online.selectedGenre != null
                    ? online.genreFailure
                    : online.discoveryFailure) !=
                null &&
                activeTracks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.md,
                ),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardSurface,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.cloud_off_rounded,
                        color: Color(0xFFD0BCFF),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          (online.selectedGenre != null
                                  ? online.genreFailure
                                  : online.discoveryFailure)!
                              .message,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          if (online.selectedGenre != null) {
                            final genre = online.selectedGenre!;
                            online.selectGenre(null);
                            online.selectGenre(genre);
                          } else {
                            online.loadDiscovery(refresh: true);
                          }
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              )
            else if (activeTracks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.md,
                  vertical: 12,
                ),
                child: Text(
                  'No online tracks available right now.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.md,
                ),
                itemCount: activeTracks.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final track = activeTracks[index];
                  final isActive = currentTrackId == 'jamendo_${track.id}';
                  return Material(
                    color: isActive
                        ? const Color(0xFFA078FF).withValues(alpha: 0.16)
                        : cardSurface,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                      ),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: AppNetworkImage(
                          imageUrl: track.albumImage,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                        ),
                      ),
                      title: Text(
                        track.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isActive ? const Color(0xFFD0BCFF) : null,
                        ),
                      ),
                      subtitle: Text(
                        '${track.artistName} • ${track.formattedDuration}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'Track details',
                        icon: const Icon(Icons.info_outline_rounded, size: 20),
                        onPressed: () =>
                            _openTrackDetails(online, track, activeTracks),
                      ),
                      onTap: () => _playOnlineTrack(track, activeTracks),
                    ),
                  );
                },
              ),
              if (online.selectedGenre != null
                  ? online.hasMoreGenreTracks
                  : online.hasMoreTrending)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Center(
                    child: OutlinedButton(
                      onPressed: (online.isLoadingMoreTrending ||
                              online.isLoadingMoreGenreTracks)
                          ? null
                          : () {
                              if (online.selectedGenre != null) {
                                online.loadMoreGenreTracks();
                              } else {
                                online.loadMoreTrending();
                              }
                            },
                      child: Text(
                        (online.isLoadingMoreTrending ||
                                online.isLoadingMoreGenreTracks)
                            ? 'Loading...'
                            : 'Load More Tracks',
                      ),
                    ),
                  ),
                ),
            if (online.popularArtists.isNotEmpty || online.isLoadingArtists) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Popular Artists',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (online.hasMoreArtists)
                      TextButton(
                        onPressed: online.isLoadingMoreArtists
                            ? null
                            : online.loadMoreArtists,
                        child: Text(
                          online.isLoadingMoreArtists ? 'Loading...' : 'More',
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 118,
                child: online.isLoadingArtists && online.popularArtists.isEmpty
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFFA078FF),
                        ),
                      )
                    : ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                        ),
                        itemCount: online.popularArtists.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final artist = online.popularArtists[index];
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => OnlineArtistDetailScreen(
                                    artistId: artist.id,
                                    initialArtist: artist,
                                  ),
                                ),
                              );
                            },
                            child: SizedBox(
                              width: 84,
                              child: Column(
                                children: [
                                  ClipOval(
                                    child: AppNetworkImage(
                                      imageUrl: artist.image,
                                      width: 72,
                                      height: 72,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    artist.name,
                                    maxLines: 2,
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
            if (online.featuredAlbums.isNotEmpty || online.isLoadingAlbums) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Featured Albums',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (online.hasMoreAlbums)
                      TextButton(
                        onPressed: online.isLoadingMoreAlbums
                            ? null
                            : online.loadMoreAlbums,
                        child: Text(
                          online.isLoadingMoreAlbums ? 'Loading...' : 'More',
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 162,
                child: online.isLoadingAlbums && online.featuredAlbums.isEmpty
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFFA078FF),
                        ),
                      )
                    : ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                        ),
                        itemCount: online.featuredAlbums.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final album = online.featuredAlbums[index];
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => OnlineAlbumDetailScreen(
                                    albumId: album.id,
                                    initialAlbum: album,
                                  ),
                                ),
                              );
                            },
                            child: SizedBox(
                              width: 112,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: AppNetworkImage(
                                      imageUrl: album.image,
                                      width: 112,
                                      height: 112,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    album.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    album.artistName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFA078FF).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: const Color(0xFFD0BCFF),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
