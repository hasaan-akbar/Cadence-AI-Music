import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../models/online_track_model.dart';
import '../providers/online_music_provider.dart';

/// Displays verified Jamendo artist metadata and playable tracks for an artist.
///
/// Only shows fields actually exposed by Jamendo (`/artists/` and `/tracks/`),
/// never fabricating biographies, follower counts, or synthetic rankings.
class OnlineArtistDetailScreen extends StatefulWidget {
  const OnlineArtistDetailScreen({
    super.key,
    required this.artistId,
    this.initialArtist,
    this.initialArtistName,
  });

  final String artistId;
  final OnlineArtistModel? initialArtist;
  final String? initialArtistName;

  @override
  State<OnlineArtistDetailScreen> createState() =>
      _OnlineArtistDetailScreenState();
}

class _OnlineArtistDetailScreenState extends State<OnlineArtistDetailScreen> {
  OnlineArtistModel? _artist;
  List<OnlineTrackModel> _tracks = const <OnlineTrackModel>[];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _artist = widget.initialArtist;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadArtistAndTracks();
      }
    });
  }

  Future<void> _loadArtistAndTracks() async {
    final online = context.read<OnlineMusicProvider>();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final fetchedArtist =
          _artist ?? await online.fetchArtistDetails(widget.artistId);
      final page = await online.fetchArtistTracks(widget.artistId, limit: 20);
      if (!mounted) return;
      setState(() {
        _artist = fetchedArtist ?? _artist;
        _tracks = page.tracks;
        _hasMore = page.hasMore;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final failure = ErrorHandler.handle(e, tag: 'OnlineArtistDetailScreen');
      setState(() {
        _errorMessage = failure.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMoreTracks() async {
    if (_isLoadingMore || !_hasMore) return;
    final online = context.read<OnlineMusicProvider>();
    setState(() => _isLoadingMore = true);
    try {
      final page = await online.fetchArtistTracks(
        widget.artistId,
        limit: 20,
        offset: _tracks.length,
      );
      if (!mounted) return;
      final seen = _tracks.map((t) => t.id).toSet();
      setState(() {
        _tracks = List<OnlineTrackModel>.unmodifiable(<OnlineTrackModel>[
          ..._tracks,
          for (final t in page.tracks)
            if (seen.add(t.id)) t,
        ]);
        _hasMore = page.hasMore;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      final failure = ErrorHandler.handle(e, tag: 'OnlineArtistDetailScreen');
      setState(() {
        _errorMessage = failure.message;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _playTrack(OnlineTrackModel track) async {
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;
    final playable = _tracks
        .where((t) => t.isPlayable)
        .map((t) => t.toTrackModel())
        .toList(growable: false);
    final selected = track.toTrackModel();
    final idx = playable.indexWhere((t) => t.id == selected.id);
    await player.playTrack(
      selected,
      queue: playable.isNotEmpty ? playable : <TrackModel>[selected],
      queueIndex: idx >= 0 ? idx : 0,
      contextLabel: 'Artist • $_displayName',
    );
  }

  void _addTrackToQueue(OnlineTrackModel track) {
    final queue = _maybeRead<QueueProvider>(context);
    if (queue == null) return;
    queue.addToQueue(track.toTrackModel());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added "${track.name}" to playing queue.')),
    );
  }

  void _addAllToQueue() {
    final queue = _maybeRead<QueueProvider>(context);
    if (queue == null || _tracks.isEmpty) return;
    for (final t in _tracks.where((t) => t.isPlayable)) {
      queue.addToQueue(t.toTrackModel());
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added ${_tracks.length} tracks to playing queue.'),
      ),
    );
  }

  String get _displayName =>
      _artist?.name ?? widget.initialArtistName ?? 'Artist';

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Scaffold(
      appBar: AppBar(title: Text(_displayName)),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFA078FF)),
            )
          : _errorMessage != null && _tracks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppDimensions.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_off_rounded,
                      size: 40,
                      color: Color(0xFFD0BCFF),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: _loadArtistAndTracks,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(AppDimensions.md),
              children: [
                Row(
                  children: [
                    ClipOval(
                      child: AppNetworkImage(
                        imageUrl: _artist?.image,
                        width: 76,
                        height: 76,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _displayName,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _artist?.joinDate != null
                                ? 'Jamendo Artist • Since ${_artist!.joinDate}'
                                : 'Jamendo Artist',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_tracks.isNotEmpty)
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _playTrack(_tracks.first),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFA078FF),
                            foregroundColor: const Color(0xFF23005C),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Play All'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: _addAllToQueue,
                        icon: const Icon(Icons.queue_music_rounded, size: 18),
                        label: const Text('Queue All'),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),
                Text(
                  'Tracks',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (_tracks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No streamable tracks available for this artist.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  ..._tracks.map((track) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: cardSurface,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                        child: ListTile(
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
                          ),
                          subtitle: Text(
                            <String>[
                              if (track.albumName != null &&
                                  track.albumName!.isNotEmpty)
                                track.albumName!,
                              track.formattedDuration,
                              if (track.licenseName != null) track.licenseName!,
                            ].join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: 'Add to queue',
                            icon: const Icon(
                              Icons.add_to_queue_rounded,
                              size: 20,
                            ),
                            onPressed: () => _addTrackToQueue(track),
                          ),
                          onTap: () => _playTrack(track),
                        ),
                      ),
                    );
                  }),
                if (_hasMore)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Center(
                      child: OutlinedButton(
                        onPressed: _isLoadingMore ? null : _loadMoreTracks,
                        child: Text(
                          _isLoadingMore ? 'Loading...' : 'Load More Tracks',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
