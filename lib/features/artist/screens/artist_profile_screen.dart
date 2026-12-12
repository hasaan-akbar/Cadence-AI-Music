import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../album/models/album_model.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/artist_model.dart';
import '../providers/artist_provider.dart';
import '../widgets/artist_header.dart';
import '../widgets/artist_track_tile.dart';

/// Cadence AI Artist Profile screen (SRS FR-ART-01, FR-LIB-04, FR-LIB-02,
/// FR-PLAY-01..06, BR-001, BR-002) matching Stitch `cadence_ai_artist_profile`
/// and backed by `GET /api/v1/artists/<artistId>`.
class ArtistProfileScreen extends StatefulWidget {
  const ArtistProfileScreen({super.key, this.artistId, this.provider});

  /// Optional artist ID override (otherwise read from route arguments).
  final String? artistId;

  /// Optional provider override for tests or route-level injection.
  final ArtistProvider? provider;

  @override
  State<ArtistProfileScreen> createState() => _ArtistProfileScreenState();
}

class _ArtistProfileScreenState extends State<ArtistProfileScreen> {
  ArtistProvider? _ownedProvider;
  ArtistProvider? _activeProvider;
  String? _resolvedArtistId;
  String? _lastObservedUserId;
  bool _hasObservedAuth = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = _maybeWatch<AuthProvider>(context);
    final currentUserId = auth?.user?.id;
    final routeArtistId = _extractArtistId(context);

    if (_activeProvider == null) {
      final inherited = _maybeRead<ArtistProvider>(context);
      if (widget.provider != null) {
        _activeProvider = widget.provider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = ArtistProvider(readAccessToken: auth?.getAccessToken);
        _activeProvider = _ownedProvider;
      }
      _lastObservedUserId = currentUserId;
      _hasObservedAuth = auth != null;
      _resolvedArtistId = routeArtistId;

      final provider = _activeProvider!;
      if (routeArtistId != null &&
          routeArtistId.isNotEmpty &&
          provider.loadedArtistId != routeArtistId &&
          !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadArtist(routeArtistId);
          }
        });
      }
      return;
    }

    // Reload artist follow/like state whenever authentication changes.
    if (_hasObservedAuth &&
        currentUserId != _lastObservedUserId &&
        _resolvedArtistId != null &&
        _resolvedArtistId!.isNotEmpty) {
      _lastObservedUserId = currentUserId;
      final provider = _activeProvider!;
      final id = _resolvedArtistId!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadArtist(id);
        }
      });
    }
  }

  String? _extractArtistId(BuildContext context) {
    if (widget.artistId != null && widget.artistId!.trim().isNotEmpty) {
      return widget.artistId!.trim();
    }
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is String && args.trim().isNotEmpty) {
      return args.trim();
    }
    if (args is ArtistModel && args.id.trim().isNotEmpty) {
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
    ArtistProvider artistProvider,
    List<ArtistTrackItem> items,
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
    artistProvider.recordTrackPlay(models[index].id);
  }

  Future<void> _handleMasterPlayPause(
    ArtistProvider artistProvider,
    List<ArtistTrackItem> items, {
    bool forceShuffle = false,
  }) async {
    if (items.isEmpty) return;
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);

    final activeId = player?.state.currentTrack?.id;
    final isPlayingThisArtist =
        !forceShuffle &&
        player?.state.status.isActive == true &&
        activeId != null &&
        items.any((t) => t.track.id == activeId);

    if (isPlayingThisArtist && player != null) {
      await player.pause();
      return;
    }

    final models = items.map((e) => e.track).toList();
    if ((forceShuffle || artistProvider.isShuffleEnabled) &&
        models.length > 1) {
      models.shuffle(math.Random());
    }
    if (queue != null) {
      queue.setQueue(models, initialIndex: 0);
    }
    final first = models.first;
    if (player != null) {
      await player.playTrack(first);
    }
    artistProvider.recordTrackPlay(first.id);
  }

  Future<void> _handleToggleFollow(ArtistProvider artistProvider) async {
    final name = artistProvider.artist?.name ?? 'Artist';
    final status = await artistProvider.toggleFollow();
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    switch (status) {
      case ArtistActionStatus.added:
        _syncLibrary();
        messenger.showSnackBar(SnackBar(content: Text('Following $name.')));
      case ArtistActionStatus.removed:
        _syncLibrary();
        messenger.showSnackBar(SnackBar(content: Text('Unfollowed $name.')));
      case ArtistActionStatus.requiresAuth:
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Sign in to follow artists.'),
            action: SnackBarAction(
              label: 'Sign In',
              textColor: const Color(0xFFD0BCFF),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
            ),
          ),
        );
      case ArtistActionStatus.sessionExpired:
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
      case ArtistActionStatus.failed:
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not update follow status. Please try again.'),
          ),
        );
    }
  }

  Future<void> _handleToggleTrackLike(
    ArtistProvider artistProvider,
    ArtistTrackItem item,
  ) async {
    final status = await artistProvider.toggleTrackLike(item.track.id);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    switch (status) {
      case ArtistActionStatus.added:
        _syncLibraryLikes();
        messenger.showSnackBar(
          SnackBar(
            content: Text('Added "${item.track.title}" to Liked Songs.'),
          ),
        );
      case ArtistActionStatus.removed:
        _syncLibraryLikes();
        messenger.showSnackBar(
          SnackBar(
            content: Text('Removed "${item.track.title}" from Liked Songs.'),
          ),
        );
      case ArtistActionStatus.requiresAuth:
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
      case ArtistActionStatus.sessionExpired:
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
      case ArtistActionStatus.failed:
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not update track like. Please try again.'),
          ),
        );
    }
  }

  void _syncLibrary() {
    final library = _maybeRead<LibraryProvider>(context);
    if (library != null && library.hasLoadedOnce) {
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

  void _addTrackToQueue(ArtistTrackItem item) {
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

  void _addAllTracksToQueue(List<ArtistTrackItem> items) {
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

  Future<void> _shareArtistSummary(ArtistProfilePayload payload) async {
    final summary = '${payload.artist.name} on Cadence AI';
    await Clipboard.setData(ClipboardData(text: summary));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Artist info copied to clipboard.')),
      );
  }

  void _showTrackOptionsSheet(
    ArtistProvider artistProvider,
    ArtistTrackItem item,
    List<ArtistTrackItem> tracks,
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
                    _playTrackAt(artistProvider, tracks, index);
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
                    _handleToggleTrackLike(artistProvider, item);
                  },
                ),
                if (item.track.albumId != null &&
                    item.track.albumId!.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.album_outlined),
                    title: const Text('View Album'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      Navigator.of(context).pushNamed(
                        RouteNames.albumDetails,
                        arguments: item.track.albumId,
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

    return ChangeNotifierProvider<ArtistProvider>.value(
      value: provider,
      child: Consumer<ArtistProvider>(
        builder: (context, artistState, _) {
          final payload = artistState.profile;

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
                        Icons.person_rounded,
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
                    'Artist Profile',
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
                    tooltip: 'Share artist',
                    onPressed: () => _shareArtistSummary(payload),
                    icon: const Icon(Icons.share_outlined, size: 21),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'More options',
                  icon: const Icon(Icons.more_vert_rounded, size: 22),
                  onSelected: (value) {
                    switch (value) {
                      case 'refresh':
                        if (_resolvedArtistId != null) {
                          artistState.loadArtist(_resolvedArtistId!);
                        }
                      case 'discography':
                        if (payload != null) {
                          Navigator.of(context).pushNamed(
                            RouteNames.artistDiscography,
                            arguments: payload.artist.id,
                          );
                        }
                      case 'library':
                        Navigator.of(context).pushNamed(RouteNames.library);
                    }
                  },
                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                    const PopupMenuItem<String>(
                      value: 'refresh',
                      child: Text('Refresh Artist Profile'),
                    ),
                    if (payload != null)
                      const PopupMenuItem<String>(
                        value: 'discography',
                        child: Text('View Full Discography'),
                      ),
                    const PopupMenuItem<String>(
                      value: 'library',
                      child: Text('Open Main Library'),
                    ),
                  ],
                ),
              ],
            ),
            body: SafeArea(
              child: _buildBody(
                context: context,
                artistState: artistState,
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
    required ArtistProvider artistState,
    required String? activeTrackId,
    required bool isPlayerActive,
    required bool isDark,
  }) {
    if (_resolvedArtistId == null && artistState.profile == null) {
      return AppEmptyState(
        title: 'No Artist Selected',
        subtitle:
            'Select an artist from search, albums, or your library to '
            'explore their catalog.',
        icon: Icons.person_search_outlined,
        action: FilledButton(
          onPressed: () => Navigator.of(context).pushNamed(RouteNames.search),
          child: const Text('Explore Catalog'),
        ),
      );
    }

    if (artistState.isLoading && artistState.profile == null) {
      return _ArtistLoadingSkeleton(isDark: isDark);
    }

    if (artistState.notFound) {
      return AppEmptyState(
        title: 'Artist Not Found',
        subtitle:
            'This artist profile could not be found in the Cadence AI catalog.',
        icon: Icons.person_off_outlined,
        action: FilledButton(
          onPressed: () => Navigator.of(context).pushNamed(RouteNames.search),
          child: const Text('Explore Catalog'),
        ),
      );
    }

    if (artistState.failure != null && artistState.profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.md),
          child: AppErrorWidget(
            message: artistState.sessionExpired
                ? 'Your session expired. Sign in again to view your follow '
                      'and like states.'
                : artistState.failure!.message,
            onRetry: artistState.sessionExpired
                ? () => Navigator.of(context).pushNamed(RouteNames.signIn)
                : () {
                    if (_resolvedArtistId != null) {
                      artistState.loadArtist(_resolvedArtistId!);
                    }
                  },
          ),
        ),
      );
    }

    final payload = artistState.profile;
    if (payload == null) {
      return _ArtistLoadingSkeleton(isDark: isDark);
    }

    final artist = payload.artist;
    final tracks = payload.popularTracks;
    final visibleTracks = artistState.showAllPopular
        ? tracks
        : tracks.take(5).toList(growable: false);
    final isPlayingThisArtist =
        isPlayerActive &&
        activeTrackId != null &&
        tracks.any((t) => t.track.id == activeTrackId);

    return RefreshIndicator(
      color: const Color(0xFFA078FF),
      onRefresh: () async {
        final targetId = _resolvedArtistId ?? artist.id;
        await artistState.loadArtist(targetId);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 112),
        children: [
          // 1. Immersive Banner Header
          ArtistHeader(
            name: artist.name,
            monthlyListeners: artist.monthlyListeners,
            imageUrl: artist.imageUrl,
            bannerUrl: artist.bannerUrl,
            verified: artist.verified,
            totalAlbums: payload.totalAlbums,
            totalTracks: payload.totalTracks,
          ),

          // 2. Quick Actions Bar (Follow, Shuffle, Queue, Play All)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              AppDimensions.xs,
              AppDimensions.md,
              AppDimensions.md,
            ),
            child: _ArtistActionBar(
              isFollowing: payload.isFollowing,
              isTogglingFollow: artistState.isTogglingFollow,
              hasTracks: tracks.isNotEmpty,
              isPlayingThisArtist: isPlayingThisArtist,
              isShuffleEnabled: artistState.isShuffleEnabled,
              isDark: isDark,
              onToggleFollow: () => _handleToggleFollow(artistState),
              onShuffle: () {
                artistState.toggleShuffle();
                if (tracks.isNotEmpty && artistState.isShuffleEnabled) {
                  _handleMasterPlayPause(
                    artistState,
                    tracks,
                    forceShuffle: true,
                  );
                }
              },
              onQueueAll: tracks.isNotEmpty
                  ? () => _addAllTracksToQueue(tracks)
                  : null,
              onPlayPause: () => _handleMasterPlayPause(artistState, tracks),
            ),
          ),

          // 3. Biography & Genres Section (only real catalog metadata)
          if ((artist.bio != null && artist.bio!.trim().isNotEmpty) ||
              artist.genres.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              child: _ArtistBioCard(artist: artist, isDark: isDark),
            ),
            const SizedBox(height: AppDimensions.lg),
          ],

          // 4. Popular Releases Section
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Popular Releases',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (tracks.length > 5)
                  TextButton(
                    onPressed: artistState.toggleShowAllPopular,
                    child: Text(
                      artistState.showAllPopular ? 'Show Less' : 'See All',
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.xs),

          if (tracks.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppDimensions.md),
              child: AppEmptyState(
                title: 'No Tracks Available',
                subtitle: 'Tracks for this artist have not been added yet.',
                icon: Icons.music_off_rounded,
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1B1B24) : AppColors.cardLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < visibleTracks.length; i++)
                      ArtistTrackTile(
                        rank: visibleTracks[i].rank,
                        title: visibleTracks[i].track.title,
                        artistName: visibleTracks[i].track.artistName,
                        artworkUrl: visibleTracks[i].track.artworkUrl,
                        durationLabel: visibleTracks[i].formattedDuration,
                        playCount: visibleTracks[i].playCount,
                        badgeLabel: _honestTrackBadge(visibleTracks[i]),
                        isAiSynthesized: visibleTracks[i].isAiSynthesized,
                        isCurrentTrack:
                            activeTrackId == visibleTracks[i].track.id,
                        isPlaying:
                            isPlayerActive &&
                            activeTrackId == visibleTracks[i].track.id,
                        isLiked: visibleTracks[i].isLiked,
                        onTap: () => _playTrackAt(artistState, tracks, i),
                        onToggleLike: () => _handleToggleTrackLike(
                          artistState,
                          visibleTracks[i],
                        ),
                        onMoreTap: () => _showTrackOptionsSheet(
                          artistState,
                          visibleTracks[i],
                          tracks,
                          i,
                        ),
                      ),
                  ],
                ),
              ),
            ),

          // 5. Essential Discography (Albums & Singles)
          if (payload.albums.isNotEmpty) ...[
            const SizedBox(height: AppDimensions.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Essential Discography',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Albums & Singles',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppDimensions.sm),
            SizedBox(
              height: 214,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.md,
                ),
                itemCount: payload.albums.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final album = payload.albums[index];
                  return _DiscographyCard(
                    album: album,
                    isDark: isDark,
                    onTap: () => Navigator.of(
                      context,
                    ).pushNamed(RouteNames.albumDetails, arguments: album.id),
                  );
                },
              ),
            ),
            const SizedBox(height: AppDimensions.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              child: OutlinedButton(
                onPressed: () => Navigator.of(
                  context,
                ).pushNamed(RouteNames.artistDiscography, arguments: artist.id),
                style: OutlinedButton.styleFrom(
                  backgroundColor: isDark
                      ? const Color(0xFF1B1B24)
                      : AppColors.cardLight,
                  side: BorderSide(
                    color: const Color(0xFF34343E).withValues(alpha: 0.45),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        'View Full Discography (${payload.totalAlbums} '
                        '${payload.totalAlbums == 1 ? 'Release' : 'Releases'})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.arrow_forward_rounded, size: 16),
                  ],
                ),
              ),
            ),
          ],

          // 6. Appears On Playlists (only real public/owned playlists)
          if (payload.appearsOn.isNotEmpty) ...[
            const SizedBox(height: AppDimensions.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              child: Text(
                'Appears On',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: AppDimensions.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              child: Column(
                children: [
                  for (var i = 0; i < payload.appearsOn.length; i++) ...[
                    _AppearsOnTile(
                      playlist: payload.appearsOn[i],
                      isDark: isDark,
                      onTap: () => Navigator.of(context).pushNamed(
                        RouteNames.playlistDetails,
                        arguments: payload.appearsOn[i].id,
                      ),
                    ),
                    if (i < payload.appearsOn.length - 1)
                      const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          ],

          // 7. Resonant Creators (Related Artists)
          if (payload.relatedArtists.isNotEmpty) ...[
            const SizedBox(height: AppDimensions.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Resonant Creators',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Related Artists',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppDimensions.sm),
            SizedBox(
              height: 122,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.md,
                ),
                itemCount: payload.relatedArtists.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final related = payload.relatedArtists[index];
                  return _RelatedArtistAvatar(
                    artist: related,
                    isDark: isDark,
                    onTap: () => Navigator.of(context).pushNamed(
                      RouteNames.artistProfile,
                      arguments: related.id,
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String? _honestTrackBadge(ArtistTrackItem item) {
    if (item.isAiSynthesized) return 'AI';
    if (item.bpm != null && item.bpm! > 0) return '${item.bpm} BPM';
    return null;
  }
}

class _ArtistActionBar extends StatelessWidget {
  const _ArtistActionBar({
    required this.isFollowing,
    required this.isTogglingFollow,
    required this.hasTracks,
    required this.isPlayingThisArtist,
    required this.isShuffleEnabled,
    required this.isDark,
    required this.onToggleFollow,
    required this.onShuffle,
    required this.onPlayPause,
    this.onQueueAll,
  });

  final bool isFollowing;
  final bool isTogglingFollow;
  final bool hasTracks;
  final bool isPlayingThisArtist;
  final bool isShuffleEnabled;
  final bool isDark;
  final VoidCallback onToggleFollow;
  final VoidCallback onShuffle;
  final VoidCallback onPlayPause;
  final VoidCallback? onQueueAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Row(
      children: [
        // Follow / Following Pill (SRS FR-LIB-04)
        InkWell(
          onTap: isTogglingFollow ? null : onToggleFollow,
          borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: isFollowing ? const Color(0xFFD0BCFF) : surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
              border: Border.all(
                color: isFollowing
                    ? const Color(0xFFD0BCFF)
                    : const Color(0xFFD0BCFF).withValues(alpha: 0.55),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isFollowing ? Icons.check_rounded : Icons.person_add_outlined,
                  size: 16,
                  color: isFollowing
                      ? const Color(0xFF3C0091)
                      : const Color(0xFFD0BCFF),
                ),
                const SizedBox(width: 6),
                Text(
                  isFollowing ? 'Following' : 'Follow',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isFollowing
                        ? const Color(0xFF3C0091)
                        : const Color(0xFFD0BCFF),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),

        // Shuffle Discography Circle
        Tooltip(
          message: isShuffleEnabled ? 'Shuffle enabled' : 'Shuffle tracks',
          child: Material(
            color: surface,
            shape: CircleBorder(
              side: BorderSide(
                color: isShuffleEnabled
                    ? const Color(0xFFD0BCFF)
                    : Colors.transparent,
              ),
            ),
            child: InkWell(
              onTap: hasTracks ? onShuffle : null,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.shuffle_rounded,
                  size: 20,
                  color: isShuffleEnabled
                      ? const Color(0xFFD0BCFF)
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Queue All Circle
        Tooltip(
          message: 'Add popular tracks to queue',
          child: Material(
            color: surface,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onQueueAll,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.playlist_add_rounded,
                  size: 20,
                  color: hasTracks
                      ? const Color(0xFFADC6FF)
                      : theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.4,
                        ),
                ),
              ),
            ),
          ),
        ),
        const Spacer(),

        // Master Play / Pause CTA (54x54)
        Semantics(
          button: true,
          label: isPlayingThisArtist ? 'Pause artist' : 'Play artist',
          child: Material(
            color: hasTracks
                ? const Color(0xFFD0BCFF)
                : const Color(0xFFD0BCFF).withValues(alpha: 0.35),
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
                  isPlayingThisArtist
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 32,
                  color: const Color(0xFF3C0091),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ArtistBioCard extends StatelessWidget {
  const _ArtistBioCard({required this.artist, required this.isDark});

  final ArtistModel artist;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bio = artist.bio?.trim() ?? '';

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
          Text(
            'ABOUT',
            style: theme.textTheme.labelSmall?.copyWith(
              color: const Color(0xFFD0BCFF),
              fontWeight: FontWeight.w700,
              letterSpacing: 1.3,
            ),
          ),
          if (artist.genres.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final genre in artist.genres.take(6))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF292933)
                          : theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusFull,
                      ),
                    ),
                    child: Text(
                      genre,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (bio.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              bio,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DiscographyCard extends StatelessWidget {
  const _DiscographyCard({
    required this.album,
    required this.isDark,
    required this.onTap,
  });

  final AlbumModel album;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trackCount = album.trackIds.length;
    final subParts = <String>[
      if (album.releaseYear != null) '${album.releaseYear}',
      if (trackCount > 0) '$trackCount ${trackCount == 1 ? 'Track' : 'Tracks'}',
    ];

    return SizedBox(
      width: 152,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 152,
              height: 152,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: isDark ? const Color(0xFF1F1F28) : AppColors.cardLight,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _SquareCover(url: album.coverUrl, icon: Icons.album_rounded),
                  if (album.releaseYear != null)
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D0D16).withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${album.releaseYear}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFADC6FF),
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              album.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subParts.isNotEmpty ? subParts.join(' • ') : 'Release',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppearsOnTile extends StatelessWidget {
  const _AppearsOnTile({
    required this.playlist,
    required this.isDark,
    required this.onTap,
  });

  final ArtistAppearsOnItem playlist;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle =
        (playlist.description != null &&
            playlist.description!.trim().isNotEmpty)
        ? playlist.description!.trim()
        : '${playlist.trackCount} '
              '${playlist.trackCount == 1 ? 'track' : 'tracks'}';

    return Material(
      color: isDark ? const Color(0xFF1B1B24) : AppColors.cardLight,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: _SquareCover(
                    url: playlist.artworkUrl,
                    icon: Icons.queue_music_rounded,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      playlist.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RelatedArtistAvatar extends StatelessWidget {
  const _RelatedArtistAvatar({
    required this.artist,
    required this.isDark,
    required this.onTap,
  });

  final ArtistModel artist;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = artist.monthlyListeners > 0
        ? '${Formatters.compactNumber(artist.monthlyListeners)} listeners'
        : (artist.genres.isNotEmpty ? artist.genres.first : 'Artist');

    return SizedBox(
      width: 88,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          children: [
            Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark ? const Color(0xFF1F1F28) : AppColors.cardLight,
              ),
              clipBehavior: Clip.antiAlias,
              child: _SquareCover(
                url: artist.imageUrl,
                icon: Icons.person_rounded,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              artist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SquareCover extends StatelessWidget {
  const _SquareCover({this.url, required this.icon});

  final String? url;
  final IconData icon;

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
      child: Center(
        child: Icon(icon, size: 32, color: const Color(0xFFE9DDFF)),
      ),
    );

    if (url == null || url!.isEmpty) return fallback;
    return Image.network(
      url!,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class _ArtistLoadingSkeleton extends StatelessWidget {
  const _ArtistLoadingSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    return ListView(
      children: [
        Container(height: 290, color: surface),
        Padding(
          padding: const EdgeInsets.all(AppDimensions.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 110,
                    height: 40,
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: surface,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                height: 96,
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              const SizedBox(height: 20),
              for (var i = 0; i < 4; i++) ...[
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
          ),
        ),
      ],
    );
  }
}
