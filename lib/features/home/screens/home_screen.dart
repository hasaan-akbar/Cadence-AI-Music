import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../ai_assistant/providers/assistant_provider.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../local_music/providers/local_music_provider.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../online_music/providers/online_music_provider.dart';
import '../../online_music/widgets/online_music_discovery_section.dart';
import '../../playlists/providers/playlist_provider.dart';
import '../models/home_feed_model.dart';
import '../providers/home_provider.dart';
import '../widgets/featured_music_section.dart';
import '../widgets/home_discovery_sections.dart';
import '../widgets/home_header.dart';
import '../widgets/recently_played_section.dart';
import '../widgets/recommended_music_section.dart';
import '../widgets/trending_section.dart';

/// Primary Home / Music Discovery screen (SRS FR-HOME-01..03) reproducing the
/// Stitch `cadence_ai_home_music_discovery` layout natively with existing
/// home widgets, backend REST APIs, and music player integration.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.provider});

  /// Optional provider override for tests or custom route-level injection.
  final HomeProvider? provider;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeProvider? _ownedProvider;
  HomeProvider? _activeProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_activeProvider != null) return;

    final inherited = _maybeRead<HomeProvider>(context);
    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      final auth = _maybeRead<AuthProvider>(context);
      _ownedProvider = HomeProvider(readAccessToken: auth?.getAccessToken);
      _activeProvider = _ownedProvider;
    }

    final provider = _activeProvider!;
    if (!provider.hasLoadedOnce && !provider.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadHomeFeed();
          _triggerAuxiliaryDiscoveryLoads();
        }
      });
    }
  }

  void _triggerAuxiliaryDiscoveryLoads({bool refresh = false}) {
    final online = _maybeRead<OnlineMusicProvider>(context);
    if (online != null) {
      if (refresh ||
          (!online.hasLoadedDiscovery && !online.isLoadingDiscovery)) {
        unawaited(online.loadDiscovery(refresh: refresh));
      } else if (online.audiusTrendingTracks.isEmpty &&
          !online.isLoadingAudiusTrending) {
        unawaited(online.loadAudiusTrending(refresh: refresh));
      }
    }

    final playlists = _maybeRead<PlaylistProvider>(context);
    if (playlists != null && (refresh || playlists.playlists.isEmpty)) {
      unawaited(playlists.loadPlaylists(refresh: refresh));
    }

    final assistant = _maybeRead<AssistantProvider>(context);
    final auth = _maybeRead<AuthProvider>(context);
    if (assistant != null &&
        auth?.user != null &&
        (refresh || assistant.recommendationFeed == null)) {
      unawaited(
        assistant.loadRecommendationFeed(limit: 8, forceRefresh: refresh),
      );
    }
  }

  Future<void> _refreshAllDiscovery(HomeProvider home) async {
    final futures = <Future<void>>[home.loadHomeFeed(refresh: true)];
    final online = _maybeRead<OnlineMusicProvider>(context);
    if (online != null) {
      futures.add(online.loadDiscovery(refresh: true));
    }
    final playlists = _maybeRead<PlaylistProvider>(context);
    if (playlists != null) {
      futures.add(playlists.loadPlaylists(refresh: true));
    }
    final assistant = _maybeRead<AssistantProvider>(context);
    final auth = _maybeRead<AuthProvider>(context);
    if (assistant != null && auth?.user != null) {
      futures.add(
        assistant.loadRecommendationFeed(limit: 8, forceRefresh: true),
      );
    }
    await Future.wait<void>(futures);
  }

  Future<void> _playDiscoveryTrack(
    TrackModel track,
    List<TrackModel> queueContext, {
    required String contextLabel,
  }) async {
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);
    final tracks = queueContext.isNotEmpty
        ? queueContext
        : <TrackModel>[track];
    final startIndex = tracks.indexWhere((t) => t.id == track.id);

    if (queue != null) {
      queue.setQueue(tracks, initialIndex: startIndex >= 0 ? startIndex : 0);
    }
    if (player != null) {
      await player.playTrack(
        track,
        queue: tracks,
        queueIndex: startIndex >= 0 ? startIndex : 0,
        contextLabel: contextLabel,
      );
    }
  }

  void _openPlaylist(HomePlaylistCardItem item) {
    if (item.isLocal) {
      Navigator.of(context).pushNamed(RouteNames.library);
      return;
    }
    Navigator.of(
      context,
    ).pushNamed(RouteNames.playlistDetails, arguments: item.id);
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

  static String _timeOfDayGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Morning Resonance';
    if (hour < 18) return 'Afternoon Resonance';
    return 'Evening Resonance';
  }

  Future<void> _playItem(
    HomeTrackItem item,
    List<HomeTrackItem> queueContext,
  ) async {
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);

    if (queue != null) {
      final tracks = queueContext.isNotEmpty
          ? queueContext.map((e) => e.track).toList(growable: false)
          : <TrackModel>[item.track];
      final startIndex = tracks.indexWhere((t) => t.id == item.id);
      queue.setQueue(tracks, initialIndex: startIndex >= 0 ? startIndex : 0);
    }

    if (player != null) {
      await player.playTrack(item.track);
    }

    await _activeProvider?.recordTrackPlay(item);
  }

  Future<void> _handleToggleLike(HomeTrackItem item) async {
    final result = await _activeProvider?.toggleTrackLike(item);
    if (!mounted) return;
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in to save liked tracks to your library.'),
        ),
      );
    }
  }

  void _showTrackOptions(HomeTrackItem item, List<HomeTrackItem> contextList) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.play_arrow_rounded),
                title: const Text('Play Now'),
                subtitle: Text('${item.title} • ${item.artistName}'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _playItem(item, contextList);
                },
              ),
              ListTile(
                leading: const Icon(Icons.queue_music_rounded),
                title: const Text('Add to Queue'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  final queue = _maybeRead<QueueProvider>(context);
                  queue?.addToQueue(item.track);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Added "${item.title}" to playing queue.'),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.lyrics_outlined),
                title: const Text('View AI Lyrics'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  Navigator.of(context)
                      .pushNamed(RouteNames.synchronizedLyrics);
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('Go to Artist'),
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

    return ChangeNotifierProvider<HomeProvider>.value(
      value: provider,
      child: Scaffold(
        backgroundColor: canvasColor,
        body: SafeArea(
          child: Consumer<HomeProvider>(
            builder: (context, home, _) {
              final feed = home.feed;
              final online = _maybeWatch<OnlineMusicProvider>(context);
              final localMusic = _maybeWatch<LocalMusicProvider>(context);
              final playlistProvider = _maybeWatch<PlaylistProvider>(context);
              final assistant = _maybeWatch<AssistantProvider>(context);
              final library = _maybeWatch<LibraryProvider>(context);

              final hasDiscoveryProviders =
                  online != null ||
                  localMusic != null ||
                  playlistProvider != null ||
                  assistant != null;

              return RefreshIndicator(
                color: const Color(0xFFA078FF),
                onRefresh: () => _refreshAllDiscovery(home),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 112),
                  children: [
                    HomeHeader(
                      greeting: _timeOfDayGreeting(),
                      categories: home.categories,
                      selectedCategory: home.selectedCategory,
                      onCategorySelected: home.selectCategory,
                      onNotificationsTap: () =>
                          Navigator.of(context)
                              .pushNamed(RouteNames.notifications),
                      onProfileTap: () =>
                          Navigator.of(context).pushNamed(RouteNames.profile),
                      hasUnreadNotifications: true,
                    ),
                    if (home.isRefreshing)
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                          vertical: AppDimensions.xs,
                        ),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: Color(0xFFA078FF),
                        ),
                      ),
                    const SizedBox(height: AppDimensions.md),
                    if (home.isLoading && feed == null && !hasDiscoveryProviders)
                      const _HomeFeedSkeleton()
                    else if (home.failure != null &&
                        feed == null &&
                        !hasDiscoveryProviders)
                      _HomeErrorState(
                        message: home.failure!.message,
                        sessionExpired: home.sessionExpired,
                        onRetry: () => home.loadHomeFeed(),
                        onSignIn: () => Navigator.of(context)
                            .pushNamedAndRemoveUntil(
                              RouteNames.signIn,
                              (_) => false,
                            ),
                      )
                    else if ((feed == null || feed.isEmpty) &&
                        !hasDiscoveryProviders)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                          vertical: AppDimensions.xl,
                        ),
                        child: AppEmptyState(
                          icon: Icons.library_music_outlined,
                          title: 'No tracks in ${home.selectedCategory}',
                          subtitle:
                              'Try another category or refresh once catalogue '
                              'tracks are available.',
                          action: ElevatedButton(
                            onPressed: () => home.selectCategory('All'),
                            child: const Text('Show All Tracks'),
                          ),
                        ),
                      )
                    else if (feed != null && !feed.isEmpty) ...[
                      if (feed.featured != null) ...[
                        FeaturedMusicSection(
                          featured: feed.featured,
                          onListenNow: () => _playItem(feed.featured!, [
                            feed.featured!,
                            ...feed.recommended,
                          ]),
                          onToggleSave: () => _handleToggleLike(feed.featured!),
                        ),
                        const SizedBox(height: AppDimensions.lg + 4),
                      ],
                      RecentlyPlayedSection(
                        tracks: feed.recentlyPlayed,
                        onTrackTap: (item) =>
                            _playItem(item, feed.recentlyPlayed),
                        onSeeAllTap: () =>
                            Navigator.of(context).pushNamed(RouteNames.library),
                      ),
                      const SizedBox(height: AppDimensions.lg + 4),
                      if (feed.recommended.isNotEmpty) ...[
                        RecommendedMusicSection(
                          tracks: feed.recommended,
                          onTrackTap: (item) =>
                              _playItem(item, feed.recommended),
                          onTuneTap: () => Navigator.of(
                            context,
                          ).pushNamed(RouteNames.recommendations),
                        ),
                        const SizedBox(height: AppDimensions.lg + 4),
                      ],
                      if (feed.trending.isNotEmpty) ...[
                        TrendingSection(
                          tracks: feed.trending,
                          onTrackTap: (item) => _playItem(item, feed.trending),
                          onLikeTap: _handleToggleLike,
                          onMoreTap: (item) =>
                              _showTrackOptions(item, feed.trending),
                          onChartTap: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.recommendations),
                        ),
                        const SizedBox(height: AppDimensions.lg + 4),
                      ],
                      if (feed.insight != null &&
                          feed.insight!.message.isNotEmpty)
                        _ListeningInsightCard(insight: feed.insight!),
                      if (hasDiscoveryProviders) ...[
                        const SizedBox(height: AppDimensions.lg + 4),
                        ..._buildMultiProviderDiscoverySections(
                          context: context,
                          feed: feed,
                          online: online,
                          localMusic: localMusic,
                          playlistProvider: playlistProvider,
                          assistant: assistant,
                          library: library,
                          includeRecentlyPlayed: false,
                        ),
                      ],
                      const SizedBox(height: AppDimensions.lg + 4),
                      const OnlineMusicDiscoverySection(),
                    ] else ...[
                      ..._buildMultiProviderDiscoverySections(
                        context: context,
                        feed: feed,
                        online: online,
                        localMusic: localMusic,
                        playlistProvider: playlistProvider,
                        assistant: assistant,
                        library: library,
                        includeRecentlyPlayed: true,
                      ),
                      const SizedBox(height: AppDimensions.lg + 4),
                      const OnlineMusicDiscoverySection(),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _buildMultiProviderDiscoverySections({
    required BuildContext context,
    required HomeFeedModel? feed,
    required OnlineMusicProvider? online,
    required LocalMusicProvider? localMusic,
    required PlaylistProvider? playlistProvider,
    required AssistantProvider? assistant,
    required LibraryProvider? library,
    required bool includeRecentlyPlayed,
  }) {
    final usedIds = <String>{};

    // 1. Recently Played (backend history + local listening history)
    final recentlyPlayed = <TrackModel>[];
    for (final item in feed?.recentlyPlayed ?? const <HomeTrackItem>[]) {
      if (usedIds.add(item.id)) recentlyPlayed.add(item.track);
    }
    for (final local in localMusic?.recentlyPlayedTracks ?? const []) {
      final track = local.toTrackModel();
      if (usedIds.add(track.id)) recentlyPlayed.add(track);
    }

    // 2. Made For You (personalized recommendations + favorites/preferences)
    final madeForYou = <TrackModel>[];
    final madeForYouIds = <String>{};
    for (final item in feed?.recommended ?? const <HomeTrackItem>[]) {
      if (madeForYouIds.add(item.id)) madeForYou.add(item.track);
    }
    for (final section
        in assistant?.recommendationFeed?.sections ?? const []) {
      for (final rec in section.items) {
        final track = rec.toTrackModel();
        if (track.audioUrl.trim().isNotEmpty &&
            !usedIds.contains(track.id) &&
            madeForYouIds.add(track.id)) {
          madeForYou.add(track);
        }
      }
    }
    for (final fav in localMusic?.favoriteTracks ?? const []) {
      final track = fav.toTrackModel();
      if (!usedIds.contains(track.id) && madeForYouIds.add(track.id)) {
        madeForYou.add(track);
      }
    }

    // Signal-matched online tracks (favorite genres / liked artist names)
    final preferredKeywords = <String>{};
    for (final t in recentlyPlayed) {
      if (t.artistName.trim().isNotEmpty) {
        preferredKeywords.add(t.artistName.trim().toLowerCase());
      }
      if (t.genre != null && t.genre!.trim().isNotEmpty) {
        preferredKeywords.add(t.genre!.trim().toLowerCase());
      }
    }
    for (final liked in library?.likedSongs ?? const []) {
      final sub = liked.subtitle.trim().toLowerCase();
      if (sub.isNotEmpty) preferredKeywords.add(sub);
    }

    final combinedOnlineTrending =
        online?.combinedTrendingTracks ?? const [];
    if (preferredKeywords.isNotEmpty) {
      for (final onlineTrack in combinedOnlineTrending) {
        final track = onlineTrack.toTrackModel();
        final matchesSignal = preferredKeywords.any(
          (kw) =>
              track.artistName.toLowerCase().contains(kw) ||
              (track.genre?.toLowerCase().contains(kw) ?? false),
        );
        if (matchesSignal &&
            !usedIds.contains(track.id) &&
            madeForYouIds.add(track.id)) {
          madeForYou.add(track);
        }
      }
    }

    // 3. Trending Music (Audius trending primary + Jamendo trending fallback/complement)
    final trendingMusic = <TrackModel>[];
    final trendingIds = <String>{};
    for (final onlineTrack in combinedOnlineTrending) {
      final track = onlineTrack.toTrackModel();
      if (trendingIds.add(track.id)) {
        trendingMusic.add(track);
      }
    }
    for (final item in feed?.trending ?? const <HomeTrackItem>[]) {
      if (trendingIds.add(item.id)) {
        trendingMusic.add(item.track);
      }
    }

    // 4. You May Like (complementary tracks deduplicated from above sections)
    final shownIds = <String>{
      ...usedIds,
      ...madeForYouIds,
      ...trendingIds.take(8),
    };
    final youMayLike = <TrackModel>[];
    final youMayLikeIds = <String>{};
    for (final onlineTrack in combinedOnlineTrending.skip(8)) {
      final track = onlineTrack.toTrackModel();
      if (!shownIds.contains(track.id) && youMayLikeIds.add(track.id)) {
        youMayLike.add(track);
      }
    }
    for (final onlineTrack in online?.genreTracks ?? const []) {
      final track = onlineTrack.toTrackModel();
      if (!shownIds.contains(track.id) && youMayLikeIds.add(track.id)) {
        youMayLike.add(track);
      }
    }
    for (final local in localMusic?.allTracks ?? const []) {
      final track = local.toTrackModel();
      if (!shownIds.contains(track.id) && youMayLikeIds.add(track.id)) {
        youMayLike.add(track);
      }
      if (youMayLike.length >= 12) break;
    }

    // 5. Your Playlists (cloud + local)
    final playlists = <HomePlaylistCardItem>[];
    final seenPlaylistIds = <String>{};
    for (final pl in playlistProvider?.playlists ?? const []) {
      if (seenPlaylistIds.add(pl.id)) {
        playlists.add(
          HomePlaylistCardItem(
            id: pl.id,
            title: pl.title,
            trackCount: pl.trackCount ?? 0,
            coverUrl: pl.coverUrl,
            isLocal: false,
          ),
        );
      }
    }
    for (final localPl in localMusic?.localPlaylists ?? const []) {
      if (seenPlaylistIds.add('local_${localPl.id}')) {
        playlists.add(
          HomePlaylistCardItem(
            id: localPl.id,
            title: localPl.name,
            trackCount: localPl.trackIds.length,
            isLocal: true,
          ),
        );
      }
    }

    final isTrendingLoading =
        (online?.isLoadingAudiusTrending ?? false) ||
        (online?.isLoadingDiscovery ?? false);
    final trendingError =
        trendingMusic.isEmpty &&
            online != null &&
            online.audiusTrendingFailure != null &&
            online.discoveryFailure != null
        ? 'Unable to load trending tracks right now. Pull down or tap Retry.'
        : null;

    return <Widget>[
      if (includeRecentlyPlayed) ...[
        HomeTrackCarouselSection(
          title: 'Recently Played',
          subtitle: 'Pick up right where you left off',
          tracks: recentlyPlayed.take(10).toList(growable: false),
          emptyIcon: Icons.history_rounded,
          emptyMessage:
              'Tracks you play from Audius, Jamendo, or your device will appear here.',
          actionLabel: 'Library',
          onActionTap: () =>
              Navigator.of(context).pushNamed(RouteNames.library),
          onTrackTap: (track) => _playDiscoveryTrack(
            track,
            recentlyPlayed,
            contextLabel: 'Home • Recently Played',
          ),
        ),
        const SizedBox(height: AppDimensions.lg + 4),
      ],
      HomeTrackCarouselSection(
        title: 'Made For You',
        subtitle: 'Personalized from your listening history & favorites',
        tracks: madeForYou.take(10).toList(growable: false),
        isLoading: assistant?.isLoadingRecommendations ?? false,
        emptyIcon: Icons.auto_awesome_rounded,
        emptyMessage:
            'Play or favorite a few tracks to personalize your Made For You mix.',
        actionLabel: 'Explore',
        onActionTap: () =>
            Navigator.of(context).pushNamed(RouteNames.recommendations),
        onTrackTap: (track) => _playDiscoveryTrack(
          track,
          madeForYou,
          contextLabel: 'Home • Made For You',
        ),
      ),
      const SizedBox(height: AppDimensions.lg + 4),
      HomeTrackCarouselSection(
        title: 'Trending Music',
        subtitle: 'Live trending tracks from Audius & Jamendo',
        tracks: trendingMusic.take(12).toList(growable: false),
        isLoading: isTrendingLoading,
        errorMessage: trendingError,
        onRetry: online != null ? () => online.loadDiscovery(refresh: true) : null,
        emptyIcon: Icons.trending_up_rounded,
        emptyMessage: 'No trending tracks available right now.',
        onTrackTap: (track) => _playDiscoveryTrack(
          track,
          trendingMusic,
          contextLabel: 'Home • Trending Music',
        ),
      ),
      const SizedBox(height: AppDimensions.lg + 4),
      HomeTrackCarouselSection(
        title: 'You May Like',
        subtitle: 'Fresh picks across artists, genres & your library',
        tracks: youMayLike.take(12).toList(growable: false),
        isLoading: isTrendingLoading && youMayLike.isEmpty,
        emptyIcon: Icons.explore_rounded,
        emptyMessage: 'More recommendations will appear as you listen and explore.',
        onTrackTap: (track) => _playDiscoveryTrack(
          track,
          youMayLike,
          contextLabel: 'Home • You May Like',
        ),
      ),
      const SizedBox(height: AppDimensions.lg + 4),
      HomePlaylistsCarouselSection(
        playlists: playlists,
        isLoading: playlistProvider?.isLoading ?? false,
        onPlaylistTap: _openPlaylist,
        onSeeAllTap: () =>
            Navigator.of(context).pushNamed(RouteNames.playlists),
      ),
    ];
  }
}

class _HomeErrorState extends StatelessWidget {
  const _HomeErrorState({
    required this.message,
    required this.sessionExpired,
    required this.onRetry,
    required this.onSignIn,
  });

  final String message;
  final bool sessionExpired;
  final VoidCallback onRetry;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.lg,
      ),
      child: Column(
        children: [
          AppErrorWidget(
            message: sessionExpired
                ? 'Your session expired. Sign in again to personalize your '
                      'discovery feed.'
                : message,
            onRetry: sessionExpired ? onSignIn : onRetry,
          ),
        ],
      ),
    );
  }
}

class _HomeFeedSkeleton extends StatelessWidget {
  const _HomeFeedSkeleton();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final boxColor = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 220,
            decoration: BoxDecoration(
              color: boxColor,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
          ),
          const SizedBox(height: AppDimensions.lg),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 150,
                  decoration: BoxDecoration(
                    color: boxColor,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                ),
              ),
              const SizedBox(width: AppDimensions.sm + 4),
              Expanded(
                child: Container(
                  height: 150,
                  decoration: BoxDecoration(
                    color: boxColor,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.lg),
          Container(
            height: 180,
            decoration: BoxDecoration(
              color: boxColor,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
          ),
        ],
      ),
    );
  }
}

class _ListeningInsightCard extends StatelessWidget {
  const _ListeningInsightCard({required this.insight});

  final HomeInsightModel insight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Container(
        padding: const EdgeInsets.all(AppDimensions.md),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0566D9).withValues(alpha: 0.35),
              ),
              child: const Icon(
                Icons.insights,
                size: 20,
                color: Color(0xFFD8E2FF),
              ),
            ),
            const SizedBox(width: AppDimensions.sm + 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          insight.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFD0BCFF),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    insight.message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
