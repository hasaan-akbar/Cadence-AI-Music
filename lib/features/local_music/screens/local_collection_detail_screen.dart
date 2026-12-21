import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/local_track_model.dart';
import '../providers/local_music_provider.dart';
import '../widgets/local_track_tile.dart';

/// Displays tracks for a local Album, Artist, or Device Folder with direct
/// Play All, Add to Queue (non-interrupting), and individual track playback.
class LocalCollectionDetailScreen extends StatelessWidget {
  const LocalCollectionDetailScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.contextLabel,
    required this.playActionLabel,
    required this.queueActionLabel,
    this.artworkPath,
    this.isCircularArtwork = false,
  });

  final String title;
  final String subtitle;
  final List<LocalTrackModel> tracks;
  final String contextLabel;
  final String playActionLabel;
  final String queueActionLabel;
  final String? artworkPath;
  final bool isCircularArtwork;

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  static T? _maybeWatch<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: true);
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _playFrom(BuildContext context, LocalTrackModel startTrack) async {
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;
    final playable = tracks
        .where((t) => t.isAccessible)
        .map((t) => t.toTrackModel())
        .toList(growable: false);
    if (playable.isEmpty) return;
    final selected = startTrack.toTrackModel();
    final idx = playable.indexWhere((t) => t.id == selected.id);
    await player.playTrack(
      idx >= 0 ? playable[idx] : playable.first,
      queue: playable,
      queueIndex: idx >= 0 ? idx : 0,
      contextLabel: contextLabel,
    );
  }

  void _addAllToQueue(BuildContext context) {
    final queue = _maybeRead<QueueProvider>(context);
    if (queue == null) return;
    final playable = tracks.where((t) => t.isAccessible).toList(growable: false);
    if (playable.isEmpty) return;
    for (final track in playable) {
      queue.addToQueue(track.toTrackModel());
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Added ${playable.length} ${playable.length == 1 ? 'track' : 'tracks'} to playing queue.',
        ),
      ),
    );
  }

  void _addSingleToQueue(BuildContext context, LocalTrackModel track) {
    final queue = _maybeRead<QueueProvider>(context);
    if (queue == null) return;
    queue.addToQueue(track.toTrackModel());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added "${track.title}" to playing queue.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final playerProvider = _maybeWatch<PlayerProvider>(context);
    final localMusic = _maybeWatch<LocalMusicProvider>(context);
    final activeTrackId = playerProvider?.state.currentTrack?.id;
    final isActivelyPlaying = playerProvider?.state.status.isActive ?? false;
    final visualizerBands = playerProvider?.visualizerService.bandsListenable;
    final hasActiveTrack = playerProvider?.state.currentTrack != null;
    final playableCount = tracks.where((t) => t.isAccessible).length;

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF13121C)
          : theme.scaffoldBackgroundColor,
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          Padding(
            padding: const EdgeInsets.all(AppDimensions.md),
            child: Row(
              children: [
                if (isCircularArtwork)
                  ClipOval(
                    child: AppNetworkImage(
                      imageUrl: artworkPath,
                      width: 80,
                      height: 80,
                      borderRadius: 40,
                    ),
                  )
                else
                  AppNetworkImage(
                    imageUrl: artworkPath,
                    width: 80,
                    height: 80,
                    borderRadius: 12,
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (playableCount > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('local_collection_play_all_button'),
                      onPressed: () => _playFrom(
                        context,
                        tracks.firstWhere((t) => t.isAccessible),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFA078FF),
                        foregroundColor: const Color(0xFF23005C),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(playActionLabel),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    key: const Key('local_collection_queue_all_button'),
                    onPressed: () => _addAllToQueue(context),
                    icon: const Icon(Icons.queue_music_rounded, size: 18),
                    label: Text(queueActionLabel),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          if (tracks.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppDimensions.lg),
              child: Text(
                'No local tracks available in this collection.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...tracks.map(
              (track) => LocalTrackTile(
                track: track,
                isPlaying: activeTrackId == track.id,
                isActivelyPlaying: isActivelyPlaying,
                visualizerBands: visualizerBands,
                isFavorite: localMusic?.isFavorite(track.id) ?? false,
                onFavoriteTap: localMusic != null
                    ? () => localMusic.toggleFavorite(track.id)
                    : null,
                onTap: () => _playFrom(context, track),
                onMoreTap: () => _addSingleToQueue(context, track),
              ),
            ),
        ],
      ),
      bottomNavigationBar: hasActiveTrack
          ? const SafeArea(top: false, child: MiniPlayer())
          : null,
    );
  }
}
