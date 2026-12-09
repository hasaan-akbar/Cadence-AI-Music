import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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

/// Personalized Discovery & Recommendations feed (SRS FR-DISC-01, FR-DISC-02)
/// connected to `GET /api/v1/discovery/recommendations` and `PlayerProvider`.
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
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;

    return ChangeNotifierProvider<DiscoveryProvider>.value(
      value: provider,
      child: Scaffold(
        backgroundColor: canvasColor,
        appBar: AppBar(
          backgroundColor: canvasColor,
          title: const Text('Discovery Feed'),
        ),
        body: SafeArea(
          child: Consumer<DiscoveryProvider>(
            builder: (context, discovery, _) {
              return RefreshIndicator(
                color: const Color(0xFFA078FF),
                onRefresh: () => discovery.loadRecommendations(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: AppDimensions.xl),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppDimensions.md,
                        AppDimensions.sm,
                        AppDimensions.md,
                        AppDimensions.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'UNEXPLORED FREQUENCIES',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFFD0BCFF),
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Personalized Recommendations',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (discovery.favoriteGenres.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Tuned for: ${discovery.favoriteGenres.join(', ')}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimensions.md,
                        vertical: AppDimensions.xs,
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
                    const SizedBox(height: AppDimensions.md),
                    if (discovery.isLoading &&
                        discovery.recommendations.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < 4; i++) ...[
                              Container(
                                height: 82,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF1F1F28)
                                      : AppColors.cardLight,
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusMd,
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppDimensions.sm + 4),
                            ],
                          ],
                        ),
                      )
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
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                        ),
                        child: Column(
                          children: [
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
                                  discovery.recommendations[i],
                                  discovery.recommendations,
                                ),
                                onQueueTap: () {
                                  final queue = _maybeRead<QueueProvider>(
                                    context,
                                  );
                                  queue?.addToQueue(
                                    discovery.recommendations[i].toTrackModel(),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Added "${discovery.recommendations[i].title}" '
                                        'to playing queue.',
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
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
