import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/album_model.dart';
import '../providers/album_provider.dart';
import '../widgets/album_track_tile.dart';

/// Cadence AI Album Details screen (SRS FR-ALB-01, FR-LIB-01, FR-LIB-02,
/// FR-PLAY-01..06, BR-001, BR-002) matching Stitch `cadence_ai_album_details`
/// and backed by `GET /api/v1/albums/<albumId>`.
class AlbumDetailsScreen extends StatefulWidget {
  const AlbumDetailsScreen({super.key, this.albumId, this.provider});

  /// Optional album ID override (otherwise read from route arguments).
  final String? albumId;

  /// Optional provider override for tests or route-level injection.
  final AlbumProvider? provider;

  @override
  State<AlbumDetailsScreen> createState() => _AlbumDetailsScreenState();
}

class _AlbumDetailsScreenState extends State<AlbumDetailsScreen> {
  AlbumProvider? _ownedProvider;
  AlbumProvider? _activeProvider;
  String? _resolvedAlbumId;
  String? _lastObservedUserId;
  bool _hasObservedAuth = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = _maybeWatch<AuthProvider>(context);
    final currentUserId = auth?.user?.id;
    final routeAlbumId = _extractAlbumId(context);

    if (_activeProvider == null) {
      final inherited = _maybeRead<AlbumProvider>(context);
      if (widget.provider != null) {
        _activeProvider = widget.provider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = AlbumProvider(readAccessToken: auth?.getAccessToken);
        _activeProvider = _ownedProvider;
      }
      _lastObservedUserId = currentUserId;
      _hasObservedAuth = auth != null;
      _resolvedAlbumId = routeAlbumId;

      final provider = _activeProvider!;
      if (routeAlbumId != null &&
          routeAlbumId.isNotEmpty &&
          provider.loadedAlbumId != routeAlbumId &&
          !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadAlbum(routeAlbumId);
          }
        });
      }
      return;
    }

    // Reload album save/like state whenever authentication changes.
    if (_hasObservedAuth &&
        currentUserId != _lastObservedUserId &&
        _resolvedAlbumId != null &&
        _resolvedAlbumId!.isNotEmpty) {
      _lastObservedUserId = currentUserId;
      final provider = _activeProvider!;
      final id = _resolvedAlbumId!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadAlbum(id);
        }
      });
    }
  }

  String? _extractAlbumId(BuildContext context) {
    if (widget.albumId != null && widget.albumId!.trim().isNotEmpty) {
      return widget.albumId!.trim();
    }
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is String && args.trim().isNotEmpty) {
      return args.trim();
    }
    if (args is AlbumModel && args.id.trim().isNotEmpty) {
      return args.id.trim();
    }
    return null;
  }

  @override
  void dispose() {
    _ownedProvider?.dispose();
    super.dispose();
  }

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

  Future<void> _playTrackAt(
    AlbumProvider albumProvider,
    List<AlbumTrackItem> items,
    int index,
  ) async {
    if (items.isEmpty || index < 0 || index >= items.length) return;
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);
    final models = items.map((e) => e.track).toList(growable: false);

    if (queue != null) {
      queue.setQueue(models, initialIndex: index);
    }
    if (player != null) {
      await player.playTrack(models[index]);
    }
    albumProvider.recordTrackPlay(models[index].id);
  }

  Future<void> _handleMasterPlayPause(
    AlbumProvider albumProvider,
    List<AlbumTrackItem> items, {
    bool forceShuffle = false,
  }) async {
    if (items.isEmpty) return;
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);

    final activeId = player?.state.currentTrack?.id;
    final isPlayingThisAlbum =
        !forceShuffle &&
        player?.state.status.isActive == true &&
        activeId != null &&
        items.any((t) => t.track.id == activeId);

    if (isPlayingThisAlbum && player != null) {
      await player.pause();
      return;
    }

    final models = items.map((e) => e.track).toList();
    if ((forceShuffle || albumProvider.isShuffleEnabled) && models.length > 1) {
      models.shuffle(math.Random());
    }
    if (queue != null) {
      queue.setQueue(models, initialIndex: 0);
    }
    final first = models.first;
    if (player != null) {
      await player.playTrack(first);
    }
    albumProvider.recordTrackPlay(first.id);
  }

  Future<void> _handleToggleSaveAlbum(AlbumProvider albumProvider) async {
    final title = albumProvider.album?.title ?? 'Album';
    final status = await albumProvider.toggleSaveAlbum();
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    switch (status) {
      case AlbumActionStatus.saved:
        _syncLibraryAlbums();
        messenger.showSnackBar(
          SnackBar(content: Text('Saved "$title" to your library.')),
        );
      case AlbumActionStatus.removed:
        _syncLibraryAlbums();
        messenger.showSnackBar(
          SnackBar(content: Text('Removed "$title" from Saved Albums.')),
        );
      case AlbumActionStatus.requiresAuth:
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Sign in to save albums to your library.'),
            action: SnackBarAction(
              label: 'Sign In',
              textColor: const Color(0xFFD0BCFF),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
            ),
          ),
        );
      case AlbumActionStatus.sessionExpired:
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Your session expired. Sign in again.'),
            action: SnackBarAction(
              label: 'Sign In',
              textColor: const Color(0xFFD0BCFF),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
            ),
          ),
        );
      case AlbumActionStatus.failed:
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not update saved album. Please try again.'),
          ),
        );
    }
  }

  Future<void> _handleToggleTrackLike(
    AlbumProvider albumProvider,
    AlbumTrackItem item,
  ) async {
    final status = await albumProvider.toggleTrackLike(item.track.id);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    switch (status) {
      case AlbumActionStatus.saved:
        _syncLibraryLikes();
        messenger.showSnackBar(
          SnackBar(
            content: Text('Added "${item.track.title}" to Liked Songs.'),
          ),
        );
      case AlbumActionStatus.removed:
        _syncLibraryLikes();
        messenger.showSnackBar(
          SnackBar(
            content: Text('Removed "${item.track.title}" from Liked Songs.'),
          ),
        );
      case AlbumActionStatus.requiresAuth:
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Sign in to like songs.'),
            action: SnackBarAction(
              label: 'Sign In',
              textColor: const Color(0xFFD0BCFF),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
            ),
          ),
        );
      case AlbumActionStatus.sessionExpired:
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Your session expired. Sign in again.'),
            action: SnackBarAction(
              label: 'Sign In',
              textColor: const Color(0xFFD0BCFF),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
            ),
          ),
        );
      case AlbumActionStatus.failed:
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not update track like. Please try again.'),
          ),
        );
    }
  }

  void _syncLibraryAlbums() {
    final library = _maybeRead<LibraryProvider>(context);
    if (library == null) return;
    if (library.hasLoadedAlbums) {
      library.loadSavedAlbums();
    }
    if (library.hasLoadedOnce) {
      library.loadLibrary();
    }
  }

  void _syncLibraryLikes() {
    final library = _maybeRead<LibraryProvider>(context);
    if (library == null) return;
    if (library.hasLoadedLiked) {
      library.loadLikedSongs();
    }
    if (library.hasLoadedOnce) {
      library.loadLibrary();
    }
  }

  void _addTrackToQueue(AlbumTrackItem item) {
    final queue = _maybeRead<QueueProvider>(context);
    queue?.addToQueue(item.track);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Added "${item.track.title}" to playing queue.'),
        ),
      );
  }

  void _addAllTracksToQueue(List<AlbumTrackItem> items) {
    if (items.isEmpty) return;
    final queue = _maybeRead<QueueProvider>(context);
    if (queue != null) {
      for (final item in items) {
        queue.addToQueue(item.track);
      }
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Added ${items.length} ${items.length == 1 ? 'track' : 'tracks'} '
            'to playing queue.',
          ),
        ),
      );
  }

  Future<void> _shareAlbumSummary(AlbumDetailsPayload payload) async {
    final summary =
        '${payload.album.title} by ${payload.artist.name} on Cadence AI';
    await Clipboard.setData(ClipboardData(text: summary));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Album info copied to clipboard.')),
      );
  }

  void _showTrackOptionsSheet(
    AlbumProvider albumProvider,
    AlbumTrackItem item,
    List<AlbumTrackItem> tracks,
    int index,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark
          ? const Color(0xFF1B1B24)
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
            padding: const EdgeInsets.symmetric(vertical: AppDimensions.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.track.artistName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppDimensions.sm),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.play_arrow_rounded,
                    color: Color(0xFFD0BCFF),
                  ),
                  title: const Text('Play Now'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _playTrackAt(albumProvider, tracks, index);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.queue_music_rounded),
                  title: const Text('Add to Playing Queue'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _addTrackToQueue(item);
                  },
                ),
                ListTile(
                  leading: Icon(
                    item.isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: item.isLiked ? const Color(0xFFD0BCFF) : null,
                  ),
                  title: Text(
                    item.isLiked
                        ? 'Remove from Liked Songs'
                        : 'Add to Liked Songs',
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _handleToggleTrackLike(albumProvider, item);
                  },
                ),
                if (item.track.artistId.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.person_outline_rounded),
                    title: const Text('View Artist'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      Navigator.of(context).pushNamed(
                        RouteNames.artistProfile,
                        arguments: item.track.artistId,
                      );
                    },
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
    final provider = _activeProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final barColor = isDark
        ? const Color(0xFF0D0D16)
        : theme.colorScheme.surface;
    final player = _maybeWatch<PlayerProvider>(context);
    final activeTrack = player?.state.currentTrack;
    final isPlayerActive = player?.state.status.isActive == true;

    return ChangeNotifierProvider<AlbumProvider>.value(
      value: provider,
      child: Consumer<AlbumProvider>(
        builder: (context, albumState, _) {
          final payload = albumState.details;

          return Scaffold(
            backgroundColor: canvasColor,
            appBar: AppBar(
              backgroundColor: barColor,
              elevation: 0,
              leading: Navigator.of(context).canPop()
                  ? IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                    )
                  : const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(
                        Icons.album_rounded,
                        color: Color(0xFFD0BCFF),
                        size: 20,
                      ),
                    ),
              titleSpacing: 0,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'CADENCE STACK',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFFD0BCFF),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                    ),
                  ),
                  Text(
                    'Album Details',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
              actions: [
                if (payload != null)
                  IconButton(
                    tooltip: 'Share album',
                    onPressed: () => _shareAlbumSummary(payload),
                    icon: const Icon(Icons.share_outlined, size: 21),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'More options',
                  icon: const Icon(Icons.more_vert_rounded, size: 22),
                  onSelected: (value) {
                    switch (value) {
                      case 'refresh':
                        if (_resolvedAlbumId != null) {
                          albumState.loadAlbum(_resolvedAlbumId!);
                        }
                      case 'queue':
                        if (payload != null) {
                          _addAllTracksToQueue(payload.tracks);
                        }
                      case 'artist':
                        if (payload != null && payload.artist.id.isNotEmpty) {
                          Navigator.of(context).pushNamed(
                            RouteNames.artistProfile,
                            arguments: payload.artist.id,
                          );
                        }
                      case 'saved_albums':
                        Navigator.of(context).pushNamed(RouteNames.savedAlbums);
                    }
                  },
                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                    const PopupMenuItem<String>(
                      value: 'refresh',
                      child: Text('Refresh Album'),
                    ),
                    if (payload != null && payload.tracks.isNotEmpty)
                      const PopupMenuItem<String>(
                        value: 'queue',
                        child: Text('Add All to Queue'),
                      ),
                    if (payload != null && payload.artist.id.isNotEmpty)
                      const PopupMenuItem<String>(
                        value: 'artist',
                        child: Text('View Artist Profile'),
                      ),
                    const PopupMenuItem<String>(
                      value: 'saved_albums',
                      child: Text('Open Saved Albums'),
                    ),
                  ],
                ),
              ],
            ),
            body: SafeArea(
              child: _buildBody(
                context: context,
                albumState: albumState,
                activeTrackId: activeTrack?.id,
                isPlayerActive: isPlayerActive,
                isDark: isDark,
              ),
            ),
            bottomNavigationBar: activeTrack == null
                ? null
                : SafeArea(
                    top: false,
                    child: MiniPlayer(
                      title: activeTrack.title,
                      artistName: activeTrack.artistName,
                      onTap: () =>
                          Navigator.of(context)
                              .pushNamed(RouteNames.fullPlayer),
                      onPlayPause: () {
                        final p = _maybeRead<PlayerProvider>(context);
                        if (p == null) return;
                        if (p.state.status.isActive) {
                          p.pause();
                        } else {
                          p.playTrack(activeTrack);
                        }
                      },
                    ),
                  ),
          );
        },
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required AlbumProvider albumState,
    required String? activeTrackId,
    required bool isPlayerActive,
    required bool isDark,
  }) {
    if (_resolvedAlbumId == null && albumState.details == null) {
      return AppEmptyState(
        title: 'No Album Selected',
        subtitle:
            'Select an album from your library or search catalog to view '
            'its tracklist.',
        icon: Icons.album_outlined,
        action: FilledButton(
          onPressed: () => Navigator.of(context).pushNamed(RouteNames.search),
          child: const Text('Explore Catalog'),
        ),
      );
    }

    if (albumState.isLoading && albumState.details == null) {
      return _AlbumDetailsLoadingSkeleton(isDark: isDark);
    }

    if (albumState.notFound) {
      return AppEmptyState(
        title: 'Album Not Found',
        subtitle:
            'This album could not be found in the Cadence AI catalog or may '
            'have been removed.',
        icon: Icons.album_outlined,
        action: FilledButton(
          onPressed: () =>
              Navigator.of(context).pushNamed(RouteNames.savedAlbums),
          child: const Text('View Saved Albums'),
        ),
      );
    }

    if (albumState.failure != null && albumState.details == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.md),
          child: AppErrorWidget(
            message: albumState.sessionExpired
                ? 'Your session expired. Sign in again to load your library '
                      'state for this album.'
                : albumState.failure!.message,
            onRetry: albumState.sessionExpired
                ? () => Navigator.of(context).pushNamed(RouteNames.signIn)
                : () {
                    if (_resolvedAlbumId != null) {
                      albumState.loadAlbum(_resolvedAlbumId!);
                    }
                  },
          ),
        ),
      );
    }

    final payload = albumState.details;
    if (payload == null) {
      return _AlbumDetailsLoadingSkeleton(isDark: isDark);
    }

    final tracks = payload.tracks;
    final isPlayingThisAlbum =
        isPlayerActive &&
        activeTrackId != null &&
        tracks.any((t) => t.track.id == activeTrackId);

    return RefreshIndicator(
      color: const Color(0xFFA078FF),
      onRefresh: () async {
        final targetId = _resolvedAlbumId ?? payload.album.id;
        await albumState.loadAlbum(targetId);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 112),
        children: [
          // 1. Hero Cover Artwork & Editorial Metadata
          _AlbumHeroSection(
            payload: payload,
            isDark: isDark,
            onArtistTap: payload.artist.id.isNotEmpty
                ? () => Navigator.of(context).pushNamed(
                    RouteNames.artistProfile,
                    arguments: payload.artist.id,
                  )
                : null,
          ),

          // 2. Transport & Save Action Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              AppDimensions.lg,
              AppDimensions.md,
              0,
            ),
            child: _AlbumActionBar(
              hasTracks: tracks.isNotEmpty,
              isPlayingThisAlbum: isPlayingThisAlbum,
              isShuffleEnabled: albumState.isShuffleEnabled,
              isSaved: payload.isSaved,
              isSaving: albumState.isSavingAlbum,
              isDark: isDark,
              onPlayPause: () => _handleMasterPlayPause(albumState, tracks),
              onShuffle: () {
                albumState.toggleShuffle();
                if (tracks.isNotEmpty && albumState.isShuffleEnabled) {
                  _handleMasterPlayPause(
                    albumState,
                    tracks,
                    forceShuffle: true,
                  );
                }
              },
              onToggleSave: () => _handleToggleSaveAlbum(albumState),
              onQueueAll: tracks.isNotEmpty
                  ? () => _addAllTracksToQueue(tracks)
                  : null,
            ),
          ),

          // 3. Honest Album Notes / Artist Bio Card (only when real metadata exists)
          if (_hasRealAboutContent(payload)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.md,
                AppDimensions.lg,
                AppDimensions.md,
                0,
              ),
              child: _AlbumNotesCard(payload: payload, isDark: isDark),
            ),
          ],

          // 4. Tracklist Header & Tracks
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              AppDimensions.lg,
              AppDimensions.md,
              AppDimensions.xs,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'TRACKS (${payload.trackCount})',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                if (payload.formattedClockDuration.isNotEmpty)
                  Text(
                    'Duration: ${payload.formattedClockDuration}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),

          if (tracks.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppDimensions.lg),
              child: AppEmptyState(
                title: 'No Tracks Available',
                subtitle:
                    'Track listings for this album have not been added '
                    'to the catalog yet.',
                icon: Icons.music_off_rounded,
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < tracks.length; i++)
                  AlbumTrackTile(
                    trackNumber: tracks[i].trackNumber,
                    title: tracks[i].track.title,
                    artistName: tracks[i].track.artistName,
                    durationLabel: tracks[i].formattedDuration,
                    badgeLabel: _honestTrackBadge(tracks[i]),
                    isAiSynthesized: tracks[i].isAiSynthesized,
                    isCurrentTrack: activeTrackId == tracks[i].track.id,
                    isPlaying:
                        isPlayerActive && activeTrackId == tracks[i].track.id,
                    isLiked: tracks[i].isLiked,
                    onTap: () => _playTrackAt(albumState, tracks, i),
                    onToggleLike: () =>
                        _handleToggleTrackLike(albumState, tracks[i]),
                    onMoreTap: () => _showTrackOptionsSheet(
                      albumState,
                      tracks[i],
                      tracks,
                      i,
                    ),
                  ),
              ],
            ),

          // 5. Honest Catalog Provenance Footer
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              AppDimensions.lg,
              AppDimensions.md,
              0,
            ),
            child: _AlbumCatalogFooter(payload: payload),
          ),
        ],
      ),
    );
  }

  static bool _hasRealAboutContent(AlbumDetailsPayload payload) {
    final desc = payload.album.description?.trim() ?? '';
    final bio = payload.artist.bio?.trim() ?? '';
    final producer = payload.album.producer?.trim() ?? '';
    return desc.isNotEmpty || bio.isNotEmpty || producer.isNotEmpty;
  }

  static String? _honestTrackBadge(AlbumTrackItem item) {
    if (item.isAiSynthesized) return 'AI';
    if (item.bpm != null && item.bpm! > 0) return '${item.bpm} BPM';
    if (item.genres.isNotEmpty) return item.genres.first;
    return null;
  }
}

class _AlbumHeroSection extends StatelessWidget {
  const _AlbumHeroSection({
    required this.payload,
    required this.isDark,
    this.onArtistTap,
  });

  final AlbumDetailsPayload payload;
  final bool isDark;
  final VoidCallback? onArtistTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final album = payload.album;
    final artist = payload.artist;
    final trackWord = payload.trackCount == 1 ? 'Track' : 'Tracks';
    final metaParts = <String>[
      'Album',
      '${payload.trackCount} $trackWord',
      if (payload.formattedTotalDuration.isNotEmpty)
        payload.formattedTotalDuration,
    ];
    final coverBadge = album.releaseYear != null
        ? '${album.releaseYear}'
        : (album.genres.isNotEmpty ? album.genres.first : null);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.md,
        AppDimensions.md,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Centered Cover Showcase with Subtle Violet Ambient Glow
          Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 224,
                  height: 224,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: const Color(0xFFA078FF).withValues(alpha: 0.24),
                        blurRadius: 52,
                        spreadRadius: 12,
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 248,
                  height: 248,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 24,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _CoverImage(coverUrl: album.coverUrl),
                      if (coverBadge != null)
                        Positioned(
                          bottom: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0D0D16)
                                  .withValues(alpha: 0.82),
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusFull,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.album_rounded,
                                  size: 13,
                                  color: Color(0xFFD0BCFF),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  coverBadge.toUpperCase(),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFFD0BCFF),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.lg),

          // Album Editorial Headline
          Text(
            album.title,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 8),

          // Interactive Artist Entity Row
          InkWell(
            onTap: onArtistTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark
                          ? const Color(0xFF292933)
                          : AppColors.cardLight,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child:
                        (artist.imageUrl != null && artist.imageUrl!.isNotEmpty)
                        ? Image.network(
                            artist.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.person_rounded,
                              size: 16,
                              color: Color(0xFFD0BCFF),
                            ),
                          )
                        : const Icon(
                            Icons.person_rounded,
                            size: 16,
                            color: Color(0xFFD0BCFF),
                          ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      artist.name.isNotEmpty ? artist.name : 'Cadence Artist',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: const Color(0xFFD0BCFF),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (album.releaseYear != null) ...[
                    const SizedBox(width: 6),
                    Text(
                      '• ${album.releaseYear}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),

          // Honest Technical Summary Line
          Text(
            metaParts.join(' • '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),

          // Real Catalog Genre & AI Chips
          if (album.genres.isNotEmpty || payload.aiSynthesizedCount > 0) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (payload.aiSynthesizedCount > 0)
                  _MetaChip(
                    icon: Icons.auto_awesome,
                    label: 'AI Synthesized (${payload.aiSynthesizedCount})',
                    accentColor: const Color(0xFFD0BCFF),
                    isDark: isDark,
                  ),
                for (final genre in album.genres.take(4))
                  _MetaChip(
                    icon: Icons.music_note_rounded,
                    label: genre,
                    accentColor: const Color(0xFFADC6FF),
                    isDark: isDark,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.isDark,
  });

  final IconData icon;
  final String label;
  final Color accentColor;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: accentColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: accentColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _AlbumActionBar extends StatelessWidget {
  const _AlbumActionBar({
    required this.hasTracks,
    required this.isPlayingThisAlbum,
    required this.isShuffleEnabled,
    required this.isSaved,
    required this.isSaving,
    required this.isDark,
    required this.onPlayPause,
    required this.onShuffle,
    required this.onToggleSave,
    this.onQueueAll,
  });

  final bool hasTracks;
  final bool isPlayingThisAlbum;
  final bool isShuffleEnabled;
  final bool isSaved;
  final bool isSaving;
  final bool isDark;
  final VoidCallback onPlayPause;
  final VoidCallback onShuffle;
  final VoidCallback onToggleSave;
  final VoidCallback? onQueueAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaceHigh = isDark ? const Color(0xFF292933) : AppColors.cardLight;

    return Row(
      children: [
        // Primary Play / Pause CTA (56x56)
        Semantics(
          button: true,
          label: isPlayingThisAlbum ? 'Pause album' : 'Play album',
          child: Material(
            color: hasTracks
                ? const Color(0xFFA078FF)
                : const Color(0xFFA078FF).withValues(alpha: 0.35),
            shape: const CircleBorder(),
            elevation: hasTracks ? 6 : 0,
            shadowColor: const Color(0xFFA078FF).withValues(alpha: 0.4),
            child: InkWell(
              onTap: hasTracks ? onPlayPause : null,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 54,
                height: 54,
                child: Icon(
                  isPlayingThisAlbum
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 32,
                  color: const Color(0xFF13121C),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),

        // Shuffle Button
        Flexible(
          child: InkWell(
            onTap: hasTracks ? onShuffle : null,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: surfaceHigh,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isShuffleEnabled
                      ? const Color(0xFFD0BCFF)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.shuffle_rounded,
                    size: 19,
                    color: isShuffleEnabled
                        ? const Color(0xFFD0BCFF)
                        : theme.colorScheme.onSurface,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Shuffle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: isShuffleEnabled
                            ? const Color(0xFFD0BCFF)
                            : theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Save / Saved Album Button
        Flexible(
          child: InkWell(
            onTap: isSaving ? null : onToggleSave,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: isSaved
                    ? const Color(0xFFD0BCFF).withValues(alpha: 0.16)
                    : surfaceHigh,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSaved
                      ? const Color(0xFFD0BCFF).withValues(alpha: 0.65)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSaved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_add_outlined,
                    size: 19,
                    color: isSaved
                        ? const Color(0xFFD0BCFF)
                        : theme.colorScheme.onSurface,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      isSaved ? 'Saved' : 'Save',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: isSaved
                            ? const Color(0xFFD0BCFF)
                            : theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),

        // Add All to Queue Utility Button
        IconButton(
          tooltip: 'Add album to queue',
          onPressed: onQueueAll,
          icon: Icon(
            Icons.playlist_add_rounded,
            color: hasTracks
                ? const Color(0xFFADC6FF)
                : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
          ),
        ),
      ],
    );
  }
}

class _AlbumNotesCard extends StatelessWidget {
  const _AlbumNotesCard({required this.payload, required this.isDark});

  final AlbumDetailsPayload payload;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final description = payload.album.description?.trim() ?? '';
    final artistBio = payload.artist.bio?.trim() ?? '';
    final producer = payload.album.producer?.trim() ?? '';
    final bodyText = description.isNotEmpty ? description : artistBio;

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F1F28) : AppColors.cardLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF34343E).withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: Color(0xFFD0BCFF),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  description.isNotEmpty
                      ? 'Album Notes'
                      : 'About ${payload.artist.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (bodyText.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              bodyText,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
          if (producer.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Credits: $producer',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AlbumCatalogFooter extends StatelessWidget {
  const _AlbumCatalogFooter({required this.payload});

  final AlbumDetailsPayload payload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = <String>[
      if (payload.album.releaseYear != null) '${payload.album.releaseYear}',
      payload.artist.name.isNotEmpty ? payload.artist.name : 'Cadence Catalog',
      '${payload.trackCount} ${payload.trackCount == 1 ? 'track' : 'tracks'}',
    ];

    return Center(
      child: Text(
        parts.join(' • '),
        textAlign: TextAlign.center,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
        ),
      ),
    );
  }
}

class _CoverImage extends StatelessWidget {
  const _CoverImage({this.coverUrl});

  final String? coverUrl;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF4C1D95), Color(0xFF0E7490)],
        ),
      ),
      child: const Center(
        child: Icon(Icons.album_rounded, color: Color(0xFFE9DDFF), size: 72),
      ),
    );

    if (coverUrl == null || coverUrl!.isEmpty) {
      return fallback;
    }

    return Image.network(
      coverUrl!,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class _AlbumDetailsLoadingSkeleton extends StatelessWidget {
  const _AlbumDetailsLoadingSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    return ListView(
      padding: const EdgeInsets.all(AppDimensions.md),
      children: [
        Center(
          child: Container(
            width: 248,
            height: 248,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Container(height: 28, width: 220, color: surface),
        const SizedBox(height: 10),
        Container(height: 16, width: 140, color: surface),
        const SizedBox(height: 20),
        Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(color: surface, shape: BoxShape.circle),
            ),
            const SizedBox(width: 12),
            Container(
              width: 100,
              height: 44,
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 90,
              height: 44,
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        for (var i = 0; i < 5; i++) ...[
          Container(
            height: 56,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
