import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../home/widgets/music_category_card.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../models/recommendation_model.dart';
import '../providers/discovery_provider.dart';
import '../widgets/recommendation_card.dart';

/// Cadence AI Personalized Recommendations screen (SRS Screen 34, FR-DISC-01,
/// FR-DISC-02, BR-014, US-12) matching the Stitch `cadence_ai_recommendations`
/// reference and backed by `GET /api/v1/discovery/recommendations`.
class RecommendationsScreen extends StatefulWidget {
  const RecommendationsScreen({super.key, this.provider});

  final DiscoveryProvider? provider;

  @override
  State<RecommendationsScreen> createState() => _RecommendationsScreenState();
}

class _RecommendationsScreenState extends State<RecommendationsScreen> {
  DiscoveryProvider? _ownedProvider;
  DiscoveryProvider? _activeProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_activeProvider != null) return;

    final inherited = _maybeRead<DiscoveryProvider>(context);
    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      final auth = _maybeRead<AuthProvider>(context);
      _ownedProvider = DiscoveryProvider(readAccessToken: auth?.getAccessToken);
      _activeProvider = _ownedProvider;
    }

    final provider = _activeProvider!;
    if (!provider.hasLoadedOnce && !provider.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadRecommendations();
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

  Future<void> _playRecommendation(
    DiscoveryProvider discovery,
    RecommendationModel item,
    List<RecommendationModel> list,
  ) async {
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);
    final tracks = list.map((r) => r.toTrackModel()).toList(growable: false);
    final index = tracks.indexWhere((t) => t.id == item.trackId);

    if (queue != null) {
      queue.setQueue(tracks, initialIndex: index >= 0 ? index : 0);
    }
    if (player != null) {
      await player.playTrack(item.toTrackModel());
    }
    // Persist listening history only on explicit playback action.
    discovery.recordTrackPlay(item.trackId);
  }

  Future<void> _startRecommendedFlow(DiscoveryProvider discovery) async {
    if (discovery.recommendations.isEmpty) return;
    await _playRecommendation(
      discovery,
      discovery.recommendations.first,
      discovery.recommendations,
    );
  }

  void _addToQueue(RecommendationModel item) {
    final queue = _maybeRead<QueueProvider>(context);
    queue?.addToQueue(item.toTrackModel());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added "${item.title}" to playing queue.')),
    );
  }

  void _openArtist(String artistId) {
    if (artistId.isEmpty) return;
    Navigator.of(context)
        .pushNamed(RouteNames.artistProfile, arguments: artistId);
  }

  void _openAlbum(String? albumId) {
    if (albumId == null || albumId.isEmpty) return;
    Navigator.of(context)
        .pushNamed(RouteNames.albumDetails, arguments: albumId);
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

    return ChangeNotifierProvider<DiscoveryProvider>.value(
      value: provider,
      child: Scaffold(
        backgroundColor: canvasColor,
        appBar: AppBar(
          backgroundColor: barColor,
          titleSpacing: AppDimensions.md,
          title: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1F1F28) : AppColors.cardLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.graphic_eq,
                  size: 20,
                  color: Color(0xFFD0BCFF),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Cadence',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.05,
                      ),
                    ),
                    Text(
                      'RECOMMENDATIONS',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        letterSpacing: 1.2,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Search',
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.search),
              icon: const Icon(Icons.search_rounded, size: 22),
            ),
            Padding(
              padding: const EdgeInsets.only(right: AppDimensions.md),
              child: InkWell(
                onTap: () =>
                    Navigator.of(context).pushNamed(RouteNames.profile),
                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFD0BCFF),
                  ),
                  child: const Icon(
                    Icons.person_outline_rounded,
                    size: 18,
                    color: Color(0xFF3C0091),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Consumer<DiscoveryProvider>(
            builder: (context, discovery, _) {
              return RefreshIndicator(
                color: const Color(0xFFA078FF),
                onRefresh: () => discovery.loadRecommendations(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 112),
                  children: [
                    // 1. Category / Intent Pill Carousel
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(
                        AppDimensions.md,
                        AppDimensions.sm,
                        AppDimensions.md,
                        AppDimensions.xs,
                      ),
                      child: Row(
                        children: [
                          for (
                            var i = 0;
                            i < discovery.categories.length;
                            i++
                          ) ...[
                            if (i > 0) const SizedBox(width: AppDimensions.sm),
                            MusicCategoryCard(
                              title: discovery.categories[i],
                              isSelected:
                                  discovery.categories[i].toLowerCase() ==
                                  discovery.selectedCategory.toLowerCase(),
                              leadingIcon:
                                  discovery.categories[i] == 'AI Curated'
                                  ? Icons.auto_awesome
                                  : null,
                              onTap: () => discovery.selectCategory(
                                discovery.categories[i],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimensions.sm),

                    // 2. Loading / Error / Empty / Full Stitch Discovery Feed
                    if (discovery.isLoading &&
                        discovery.recommendations.isEmpty)
                      _RecommendationsLoadingSkeleton(isDark: isDark)
                    else if (discovery.failure != null &&
                        discovery.recommendations.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppDimensions.md),
                        child: AppErrorWidget(
                          message: discovery.failure!.message,
                          onRetry: () => discovery.loadRecommendations(),
                        ),
                      )
                    else if (discovery.recommendations.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppDimensions.lg),
                        child: AppEmptyState(
                          icon: Icons.explore_outlined,
                          title:
                              'No recommendations in ${discovery.selectedCategory}',
                          subtitle:
                              'Switch categories or play tracks to personalize '
                              'your discovery feed.',
                          action: ElevatedButton(
                            onPressed: () => discovery.selectCategory('All'),
                            child: const Text('Show All'),
                          ),
                        ),
                      )
                    else ...[
                      // Hero Recommended Flow Card (Stitch top hero)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                        ),
                        child: _RecommendedFlowHeroCard(
                          flowSummary: discovery.flowSummary,
                          favoriteGenres: discovery.favoriteGenres,
                          onStartFlow: () => _startRecommendedFlow(discovery),
                        ),
                      ),
                      const SizedBox(height: AppDimensions.lg),

                      // Personalized Highlights Horizontal Carousel
                      _BecauseYouListenCarousel(
                        favoriteGenres: discovery.favoriteGenres,
                        recommendations: discovery.recommendations,
                        onExploreAll: () =>
                            Navigator.of(context).pushNamed(RouteNames.search),
                        onPlay: (item) => _playRecommendation(
                          discovery,
                          item,
                          discovery.recommendations,
                        ),
                        onArtistTap: (item) => _openArtist(item.artistId),
                        onAlbumTap: (item) => _openAlbum(item.albumId),
                      ),
                      const SizedBox(height: AppDimensions.lg),

                      // Daily Sound Archetypes (2-Column Grid)
                      if (discovery.dailyArchetypes.isNotEmpty) ...[
                        _DailyArchetypesSection(
                          archetypes: discovery.dailyArchetypes,
                          onOpenAllArchetypes: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.soundArchetypes),
                          onArchetypeTap: (archetype) =>
                              discovery.selectCategory(archetype.category),
                        ),
                        const SizedBox(height: AppDimensions.lg),
                      ],

                      // Recommended Albums Carousel (when catalog has albumId)
                      if (discovery.recommendedAlbums.isNotEmpty) ...[
                        _RecommendedAlbumsSection(
                          albums: discovery.recommendedAlbums,
                          onAlbumTap: (album) => _openAlbum(album.albumId),
                        ),
                        const SizedBox(height: AppDimensions.lg),
                      ],

                      // Curated Tracks & Stems List (RecommendationCard)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.tune_rounded,
                                        size: 18,
                                        color: Color(0xFFADC6FF),
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'Recommended Tracks & Stems',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(context)
                                          .pushNamed(RouteNames.playlists),
                                  child: const Text('Playlists'),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppDimensions.xs),
                            for (
                              var i = 0;
                              i < discovery.recommendations.length;
                              i++
                            ) ...[
                              if (i > 0)
                                const SizedBox(height: AppDimensions.sm + 2),
                              RecommendationCard(
                                recommendation: discovery.recommendations[i],
                                onTap: () => _playRecommendation(
                                  discovery,
                                  discovery.recommendations[i],
                                  discovery.recommendations,
                                ),
                                onLikeTap: () => discovery.toggleTrackLike(
                                  discovery.recommendations[i].trackId,
                                ),
                                onQueueTap: () =>
                                    _addToQueue(discovery.recommendations[i]),
                                onArtistTap: () => _openArtist(
                                  discovery.recommendations[i].artistId,
                                ),
                                onAlbumTap:
                                    discovery.recommendations[i].albumId != null
                                    ? () => _openAlbum(
                                        discovery.recommendations[i].albumId,
                                      )
                                    : null,
                              ),
                            ],
                          ],
                        ),
                      ),

                      // Similar Sonic Minds (Creator Profiles)
                      if (discovery.similarArtists.isNotEmpty) ...[
                        const SizedBox(height: AppDimensions.lg),
                        _SimilarSonicMindsSection(
                          artists: discovery.similarArtists,
                          onArtistTap: (artist) => _openArtist(artist.artistId),
                          onSeeAll: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.search),
                        ),
                      ],

                      // AI Playlist & Discovery Continuation Banner
                      const SizedBox(height: AppDimensions.lg),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                        ),
                        child: _PlaylistDiscoveryCard(
                          onOpenPlaylists: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.playlists),
                          onOpenAiPlaylist: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.aiPlaylistGenerator),
                        ),
                      ),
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

class _RecommendationsLoadingSkeleton extends StatelessWidget {
  const _RecommendationsLoadingSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        children: [
          Container(
            height: 196,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
          ),
          const SizedBox(height: AppDimensions.md),
          for (var i = 0; i < 3; i++) ...[
            Container(
              height: 82,
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
            ),
            const SizedBox(height: AppDimensions.sm + 4),
          ],
        ],
      ),
    );
  }
}

class _RecommendedFlowHeroCard extends StatelessWidget {
  const _RecommendedFlowHeroCard({
    required this.flowSummary,
    required this.favoriteGenres,
    required this.onStartFlow,
  });

  final RecommendedFlowSummary flowSummary;
  final List<String> favoriteGenres;
  final VoidCallback onStartFlow;

  static const List<double> _barHeights = <double>[
    0.35,
    0.60,
    0.85,
    0.45,
    0.70,
    0.95,
    0.65,
    0.40,
    0.80,
    1.0,
    0.75,
    0.50,
    0.90,
    0.65,
    0.85,
    0.35,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF292933) : AppColors.cardLight;
    final innerBg = isDark ? const Color(0xFF0D0D16) : AppColors.surfaceLight;
    final durationLabel = flowSummary.formattedTotalDuration;
    final ctaLabel = durationLabel.isNotEmpty
        ? 'Start Recommended Flow ($durationLabel)'
        : 'Start Recommended Flow';

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF4AE176),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'RECOMMENDED FLOW FEED',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    letterSpacing: 1.0,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(Icons.sensors, size: 15, color: Color(0xFFD0BCFF)),
              const SizedBox(width: 4),
              Text(
                '${flowSummary.trackCount} Tracks',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: const Color(0xFFD0BCFF),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Personalized Recommendations',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(
                Icons.psychology_outlined,
                size: 16,
                color: Color(0xFFADC6FF),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  favoriteGenres.isNotEmpty
                      ? 'Tuned for: ${favoriteGenres.join(', ')}'
                      : <String>[
                          'Mood: ${flowSummary.moodLabel}',
                          if (flowSummary.averageBpm != null)
                            '${flowSummary.averageBpm} BPM avg',
                        ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: innerBg,
              borderRadius: BorderRadius.circular(AppDimensions.radiusSm + 2),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 48,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < _barHeights.length; i++)
                        Container(
                          width: 4,
                          height: 44 * _barHeights[i],
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: i < 8
                                ? const Color(0xFFD0BCFF)
                                : (i < 12
                                      ? const Color(0xFFADC6FF)
                                      : const Color(0xFF4AE176)),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        flowSummary.averageBpm != null
                            ? 'Avg ${flowSummary.averageBpm} BPM'
                            : 'Adaptive Flow',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        flowSummary.hasListeningHistory
                            ? 'History + Preferences'
                            : 'Preference Tuned',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF4AE176),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: onStartFlow,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD0BCFF),
                foregroundColor: const Color(0xFF3C0091),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                ),
              ),
              icon: const Icon(Icons.play_circle_filled_rounded, size: 20),
              label: Text(
                ctaLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: const Color(0xFF3C0091),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BecauseYouListenCarousel extends StatelessWidget {
  const _BecauseYouListenCarousel({
    required this.favoriteGenres,
    required this.recommendations,
    required this.onExploreAll,
    required this.onPlay,
    required this.onArtistTap,
    required this.onAlbumTap,
  });

  final List<String> favoriteGenres;
  final List<RecommendationModel> recommendations;
  final VoidCallback onExploreAll;
  final ValueChanged<RecommendationModel> onPlay;
  final ValueChanged<RecommendationModel> onArtistTap;
  final ValueChanged<RecommendationModel> onAlbumTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final tagBg = isDark ? const Color(0xFF292933) : AppColors.surfaceLight;

    final headingSuffix = favoriteGenres.isNotEmpty
        ? '"${favoriteGenres.first}"'
        : 'Your Taste';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
          child: Row(
            children: [
              const Icon(
                Icons.auto_awesome,
                size: 18,
                color: Color(0xFFD0BCFF),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Because You Like $headingSuffix',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onExploreAll,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                label: const Text('Explore'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 224,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            itemCount: recommendations.length.clamp(0, 6),
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final item = recommendations[index];
              return SizedBox(
                width: 236,
                child: Material(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  child: InkWell(
                    onTap: () => onPlay(item),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 118,
                            width: double.infinity,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusSm + 2,
                                  ),
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: <Color>[
                                          Color(0xFF4C1D95),
                                          Color(0xFF1E1B4B),
                                        ],
                                      ),
                                    ),
                                    child:
                                        (item.artworkUrl != null &&
                                            item.artworkUrl!.isNotEmpty)
                                        ? Image.network(
                                            item.artworkUrl!,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) =>
                                                const Icon(
                                                  Icons.music_note_rounded,
                                                  size: 36,
                                                  color: Color(0xFFE9DDFF),
                                                ),
                                          )
                                        : const Icon(
                                            Icons.music_note_rounded,
                                            size: 36,
                                            color: Color(0xFFE9DDFF),
                                          ),
                                  ),
                                ),
                                if (item.reason.isNotEmpty)
                                  Positioned(
                                    top: 8,
                                    left: 8,
                                    right: 48,
                                    child: Align(
                                      alignment: Alignment.topLeft,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0D0D16)
                                              .withValues(alpha: 0.85),
                                          borderRadius: BorderRadius.circular(
                                            AppDimensions.radiusFull,
                                          ),
                                        ),
                                        child: Text(
                                          item.reason,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: const Color(0xFF4AE176),
                                                fontSize: 9,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  right: 8,
                                  bottom: 8,
                                  child: Container(
                                    width: 34,
                                    height: 34,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(0xFFD0BCFF),
                                    ),
                                    child: const Icon(
                                      Icons.play_arrow_rounded,
                                      size: 20,
                                      color: Color(0xFF3C0091),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          InkWell(
                            onTap: item.artistId.isNotEmpty
                                ? () => onArtistTap(item)
                                : null,
                            child: Text(
                              item.artistName.isNotEmpty
                                  ? item.artistName
                                  : 'Cadence Artist',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              if (item.genres.isNotEmpty)
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tagBg,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      item.genres.first,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(fontSize: 9),
                                    ),
                                  ),
                                ),
                              if (item.hasStemSupport) ...[
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFA078FF)
                                          .withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'AI / Stems',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: const Color(0xFFD0BCFF),
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
                              if (item.albumId != null &&
                                  item.albumId!.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () => onAlbumTap(item),
                                  child: const Icon(
                                    Icons.album_outlined,
                                    size: 16,
                                    color: Color(0xFFADC6FF),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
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

class _DailyArchetypesSection extends StatelessWidget {
  const _DailyArchetypesSection({
    required this.archetypes,
    required this.onOpenAllArchetypes,
    required this.onArchetypeTap,
  });

  final List<DailyArchetypeSummary> archetypes;
  final VoidCallback onOpenAllArchetypes;
  final ValueChanged<DailyArchetypeSummary> onArchetypeTap;

  static const List<List<Color>> _gradients = <List<Color>>[
    <Color>[Color(0xFF4C1D95), Color(0xFF1F1F28)],
    <Color>[Color(0xFF1D4ED8), Color(0xFF1F1F28)],
    <Color>[Color(0xFF065F46), Color(0xFF1F1F28)],
    <Color>[Color(0xFF581C87), Color(0xFF1F1F28)],
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Daily Sound Archetypes',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Derived from your recommended catalog clusters',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sound Archetypes',
                onPressed: onOpenAllArchetypes,
                icon: const Icon(Icons.tune_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.sm),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: archetypes.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.92,
            ),
            itemBuilder: (context, index) {
              final item = archetypes[index];
              return Material(
                color: cardBg,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onArchetypeTap(item),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusSm + 2,
                              ),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: _gradients[index % _gradients.length],
                              ),
                            ),
                            padding: const EdgeInsets.all(8),
                            child: Align(
                              alignment: Alignment.bottomLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0D0D16)
                                      .withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  item.badge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFFD0BCFF),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${item.subtitle} • ${item.trackCount} Tracks',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RecommendedAlbumsSection extends StatelessWidget {
  const _RecommendedAlbumsSection({
    required this.albums,
    required this.onAlbumTap,
  });

  final List<RecommendedAlbumItem> albums;
  final ValueChanged<RecommendedAlbumItem> onAlbumTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
          child: Text(
            'Recommended Albums',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: AppDimensions.sm),
        SizedBox(
          height: 82,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            itemCount: albums.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final album = albums[index];
              return SizedBox(
                width: 210,
                child: Material(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  child: InkWell(
                    onTap: () => onAlbumTap(album),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusSm,
                              ),
                              gradient: const LinearGradient(
                                colors: <Color>[
                                  Color(0xFF4C1D95),
                                  Color(0xFF1E1B4B),
                                ],
                              ),
                            ),
                            child: const Icon(
                              Icons.album_outlined,
                              color: Color(0xFFE9DDFF),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  album.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  album.artistName,
                                  maxLines: 1,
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

class _SimilarSonicMindsSection extends StatelessWidget {
  const _SimilarSonicMindsSection({
    required this.artists,
    required this.onArtistTap,
    required this.onSeeAll,
  });

  final List<SimilarArtistRecommendation> artists;
  final ValueChanged<SimilarArtistRecommendation> onArtistTap;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final pillBg = isDark ? const Color(0xFF292933) : AppColors.surfaceLight;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.hub_outlined,
                size: 18,
                color: Color(0xFFD0BCFF),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Similar Sonic Minds',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(onPressed: onSeeAll, child: const Text('See Network')),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < artists.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Material(
              color: cardBg,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              child: InkWell(
                onTap: () => onArtistTap(artists[i]),
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: <Color>[
                              Color(0xFF4C1D95),
                              Color(0xFF1E1B4B),
                            ],
                          ),
                        ),
                        child: const Icon(
                          Icons.person_outline_rounded,
                          color: Color(0xFFE9DDFF),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    artists[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.verified_rounded,
                                  size: 14,
                                  color: Color(0xFFD0BCFF),
                                ),
                              ],
                            ),
                            Text(
                              '${artists[i].genre} • ${artists[i].reason}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusFull,
                          ),
                        ),
                        child: Text(
                          'View',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlaylistDiscoveryCard extends StatelessWidget {
  const _PlaylistDiscoveryCard({
    required this.onOpenPlaylists,
    required this.onOpenAiPlaylist,
  });

  final VoidCallback onOpenPlaylists;
  final VoidCallback onOpenAiPlaylist;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F1F28) : AppColors.cardLight,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFA078FF).withValues(alpha: 0.2),
            ),
            child: const Icon(
              Icons.auto_awesome,
              color: Color(0xFFD0BCFF),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Build a Playlist From This Flow',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Open your playlists or generate a tailored AI mix.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(onPressed: onOpenAiPlaylist, child: const Text('AI Mix')),
          IconButton(
            tooltip: 'Open Playlists',
            onPressed: onOpenPlaylists,
            icon: const Icon(
              Icons.queue_music_rounded,
              color: Color(0xFFD0BCFF),
            ),
          ),
        ],
      ),
    );
  }
}
