import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../online_music/widgets/online_music_discovery_section.dart';
import '../models/home_feed_model.dart';
import '../providers/home_provider.dart';
import '../widgets/featured_music_section.dart';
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
        }
      });
    }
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
              return RefreshIndicator(
                color: const Color(0xFFA078FF),
                onRefresh: () => home.loadHomeFeed(refresh: true),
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
                    if (home.isLoading && feed == null)
                      const _HomeFeedSkeleton()
                    else if (home.failure != null && feed == null)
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
                    else if (feed == null || feed.isEmpty)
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
                    else ...[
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
