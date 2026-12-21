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
import 'online_artist_detail_screen.dart';

/// Displays verified Jamendo album metadata and its playable tracklist.
///
/// Supports sequential album playback via [PlayerProvider], appending album
/// tracks to [QueueProvider], and navigating to the album's artist screen.
class OnlineAlbumDetailScreen extends StatefulWidget {
  const OnlineAlbumDetailScreen({
    super.key,
    required this.albumId,
    this.initialAlbum,
    this.initialAlbumName,
  });

  final String albumId;
  final OnlineAlbumModel? initialAlbum;
  final String? initialAlbumName;

  @override
  State<OnlineAlbumDetailScreen> createState() =>
      _OnlineAlbumDetailScreenState();
}

class _OnlineAlbumDetailScreenState extends State<OnlineAlbumDetailScreen> {
  OnlineAlbumModel? _album;
  List<OnlineTrackModel> _tracks = const <OnlineTrackModel>[];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _album = widget.initialAlbum;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadAlbumAndTracks();
      }
    });
  }

  Future<void> _loadAlbumAndTracks() async {
    final online = context.read<OnlineMusicProvider>();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final fetchedAlbum =
          _album ?? await online.fetchAlbumDetails(widget.albumId);
      final page = await online.fetchAlbumTracks(widget.albumId, limit: 20);
      if (!mounted) return;
      setState(() {
        _album = fetchedAlbum ?? _album;
        _tracks = page.tracks;
        _hasMore = page.hasMore;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final failure = ErrorHandler.handle(e, tag: 'OnlineAlbumDetailScreen');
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
      final page = await online.fetchAlbumTracks(
        widget.albumId,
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
      final failure = ErrorHandler.handle(e, tag: 'OnlineAlbumDetailScreen');
      setState(() {
        _errorMessage = failure.message;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _playAlbumFrom(OnlineTrackModel startTrack) async {
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;
    final playable = _tracks
        .where((t) => t.isPlayable)
        .map((t) => t.toTrackModel())
        .toList(growable: false);
    final selected = startTrack.toTrackModel();
    final idx = playable.indexWhere((t) => t.id == selected.id);
    await player.playTrack(
      selected,
      queue: playable.isNotEmpty ? playable : <TrackModel>[selected],
      queueIndex: idx >= 0 ? idx : 0,
      contextLabel: 'Album • $_displayTitle',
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

  void _queueAlbum() {
    final queue = _maybeRead<QueueProvider>(context);
    if (queue == null || _tracks.isEmpty) return;
    for (final t in _tracks.where((t) => t.isPlayable)) {
      queue.addToQueue(t.toTrackModel());
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added ${_tracks.length} album tracks to playing queue.'),
      ),
    );
  }

  String get _displayTitle =>
      _album?.name ?? widget.initialAlbumName ?? 'Album';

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
    final artistId = _album?.artistId;

    return Scaffold(
      appBar: AppBar(title: Text(_displayTitle)),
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
                      onPressed: _loadAlbumAndTracks,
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
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AppNetworkImage(
                        imageUrl: _album?.image,
                        width: 88,
                        height: 88,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _displayTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          GestureDetector(
                            onTap: (artistId != null && artistId.isNotEmpty)
                                ? () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            OnlineArtistDetailScreen(
                                              artistId: artistId,
                                              initialArtistName:
                                                  _album?.artistName,
                                            ),
                                      ),
                                    );
                                  }
                                : null,
                            child: Text(
                              _album?.artistName ?? 'Unknown Artist',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: (artistId != null && artistId.isNotEmpty)
                                    ? const Color(0xFFD0BCFF)
                                    : theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _album?.releaseDate != null
                                ? 'Released ${_album!.releaseDate} • Jamendo'
                                : 'Jamendo Album',
                            style: theme.textTheme.labelSmall?.copyWith(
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
                          onPressed: () => _playAlbumFrom(_tracks.first),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFA078FF),
                            foregroundColor: const Color(0xFF23005C),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Play Album'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: _queueAlbum,
                        icon: const Icon(Icons.queue_music_rounded, size: 18),
                        label: const Text('Queue Album'),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),
                Text(
                  'Album Tracks',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (_tracks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No streamable tracks available in this album.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  ...List<Widget>.generate(_tracks.length, (index) {
                    final track = _tracks[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: cardSurface,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                        child: ListTile(
                          leading: SizedBox(
                            width: 28,
                            child: Center(
                              child: Text(
                                '${index + 1}',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          title: Text(
                            track.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            <String>[
                              track.artistName,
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
                          onTap: () => _playAlbumFrom(track),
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
