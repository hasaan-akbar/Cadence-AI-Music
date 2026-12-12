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
import '../../music_player/widgets/mini_player.dart';
import '../models/discovery_radar_model.dart';
import '../models/recommendation_model.dart';
import '../providers/discovery_radar_provider.dart';
import '../widgets/radar_filter_sheet.dart';
import '../widgets/radar_hero_card.dart';
import '../widgets/sonic_radar_map.dart';

/// Cadence AI Sonic Discovery Radar screen (SRS Screen 42, FR-DISC-01,
/// FR-DISC-02, BR-014, §7.1, §8.1) matching the Stitch
/// `cadence_ai_sonic_discovery_radar` reference and backed by
/// `GET /api/v1/discovery/radar` + `PATCH /api/v1/users/me/preferences`.
class DiscoveryRadarScreen extends StatefulWidget {
  const DiscoveryRadarScreen({super.key, this.provider});

  /// Optional provider override for tests or route-level dependency injection.
  final DiscoveryRadarProvider? provider;

  @override
  State<DiscoveryRadarScreen> createState() => _DiscoveryRadarScreenState();
}

class _DiscoveryRadarScreenState extends State<DiscoveryRadarScreen> {
  DiscoveryRadarProvider? _ownedProvider;
  DiscoveryRadarProvider? _activeProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_activeProvider != null) return;

    final inherited = _maybeRead<DiscoveryRadarProvider>(context);
    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      final auth = _maybeRead<AuthProvider>(context);
      _ownedProvider = DiscoveryRadarProvider(
        readAccessToken: auth?.getAccessToken,
      );
      _activeProvider = _ownedProvider;
    }

    final provider = _activeProvider!;
    if (!provider.hasLoadedOnce && !provider.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadRadar();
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

  Future<void> _playTrackWithContext(
    DiscoveryRadarProvider radar,
    TrackModel track,
    List<TrackModel> queueContext,
  ) async {
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);

    final tracks = queueContext.isNotEmpty ? queueContext : <TrackModel>[track];
    final startIdx = tracks.indexWhere((t) => t.id == track.id);
    if (queue != null) {
      queue.setQueue(tracks, initialIndex: startIdx >= 0 ? startIdx : 0);
    }
    if (player != null) {
      await player.playTrack(track);
    }
    // Persist listening history only on explicit user playback action.
    radar.recordTrackPlay(track.id);
  }

  Future<void> _handleQuickListen(DiscoveryRadarProvider radar) async {
    final featured = radar.featuredDrop;
    if (featured == null) return;
    final contextTracks = <TrackModel>[
      featured.toTrackModel(),
      for (final bite in radar.quickBites)
        if (bite.trackId != featured.trackId) bite.toTrackModel(),
    ];
    await _playTrackWithContext(radar, featured.toTrackModel(), contextTracks);
  }

  Future<void> _handleToggleLike(
    DiscoveryRadarProvider radar,
    String trackId,
    String trackTitle,
  ) async {
    final result = await radar.toggleTrackLike(trackId);
    if (!mounted) return;
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in to save tracks to your Liked Songs.'),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result
              ? 'Saved "$trackTitle" to Liked Songs.'
              : 'Removed "$trackTitle" from Liked Songs.',
        ),
      ),
    );
  }

  void _addTrackToQueue(TrackModel track) {
    final queue = _maybeRead<QueueProvider>(context);
    queue?.addToQueue(track);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added "${track.title}" to playing queue.')),
    );
  }

  Future<void> _openFilterSheet(DiscoveryRadarProvider radar) async {
    final token = await radar.readAccessToken?.call();
    if (!mounted) return;
    final isAuthed = token != null && token.isNotEmpty;

    final result = await showModalBottomSheet<RadarFilterSheetResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RadarFilterSheet(
        availableGenres: radar.availableGenres,
        selectedGenres: radar.favoriteGenres,
        isAuthenticated: isAuthed,
        minBpm: radar.minBpm,
        maxBpm: radar.maxBpm,
      ),
    );
    if (result == null || !mounted) return;

    if (result.genresChanged) {
      final saved = await radar.saveFavoriteGenres(result.selectedGenres);
      if (!mounted) return;
      if (saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Taste preferences saved. Radar recalibrated.'),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to save preferences right now.'),
          ),
        );
      }
    }

    final bpmChanged =
        result.minBpm != radar.minBpm || result.maxBpm != radar.maxBpm;
    if (bpmChanged) {
      await radar.applyAcousticFilters(
        minBpm: result.minBpm,
        maxBpm: result.maxBpm,
      );
    }
  }

  void _showRadarBreakdown(
    DiscoveryRadarProvider radar,
    RadarFeaturedDrop featured,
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
            padding: const EdgeInsets.all(AppDimensions.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Radar Ranking Breakdown',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Explainable catalog ranking for "${featured.title}" '
                  'by ${featured.artistName}.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppDimensions.md),
                _BreakdownRow(
                  label: 'Primary Signal',
                  value: featured.reason.isNotEmpty
                      ? featured.reason
                      : featured.matchLabel,
                ),
                _BreakdownRow(
                  label: 'Calibration Source',
                  value: radar.telemetry.calibrationLabel,
                ),
                _BreakdownRow(
                  label: 'Genres',
                  value: featured.genres.isNotEmpty
                      ? featured.genres.join(', ')
                      : 'Uncategorized',
                ),
                if (featured.bpm != null)
                  _BreakdownRow(label: 'Tempo', value: '${featured.bpm} BPM'),
                if (radar.favoriteGenres.isNotEmpty)
                  _BreakdownRow(
                    label: 'Your Saved Genres',
                    value: radar.favoriteGenres.join(', '),
                  ),
                const SizedBox(height: AppDimensions.md),
                Row(
                  children: [
                    if (featured.artistId.isNotEmpty)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            Navigator.of(context).pushNamed(
                              RouteNames.artistProfile,
                              arguments: featured.artistId,
                            );
                          },
                          child: const Text('Artist Profile'),
                        ),
                      ),
                    if (featured.artistId.isNotEmpty)
                      const SizedBox(width: AppDimensions.sm),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _addTrackToQueue(featured.toTrackModel());
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD0BCFF),
                          foregroundColor: const Color(0xFF3C0091),
                        ),
                        child: const Text('Add to Queue'),
                      ),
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

  void _showSoundBiteDetails(
    DiscoveryRadarProvider radar,
    RecommendationModel item,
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
            padding: const EdgeInsets.all(AppDimensions.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item.title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.artistName.isNotEmpty
                      ? item.artistName
                      : 'Cadence Artist',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppDimensions.md),
                _BreakdownRow(
                  label: 'Why It Appeared',
                  value: item.reason.isNotEmpty
                      ? item.reason
                      : 'Catalog Discovery',
                ),
                if (item.genres.isNotEmpty)
                  _BreakdownRow(label: 'Genres', value: item.genres.join(', ')),
                if (item.bpm != null)
                  _BreakdownRow(label: 'Tempo', value: '${item.bpm} BPM'),
                if (item.durationSeconds > 0)
                  _BreakdownRow(
                    label: 'Duration',
                    value: item.formattedDuration,
                  ),
                const SizedBox(height: AppDimensions.md),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _playTrackWithContext(
                          radar,
                          item.toTrackModel(),
                          radar.quickBites
                              .map((b) => b.toTrackModel())
                              .toList(growable: false),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD0BCFF),
                        foregroundColor: const Color(0xFF3C0091),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Play Now'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _addTrackToQueue(item.toTrackModel());
                      },
                      icon: const Icon(Icons.queue_music_rounded, size: 18),
                      label: const Text('Queue'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _handleToggleLike(radar, item.trackId, item.title);
                      },
                      icon: Icon(
                        item.isLiked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 18,
                      ),
                      label: Text(item.isLiked ? 'Liked' : 'Like'),
                    ),
                    if (item.artistId.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          Navigator.of(context).pushNamed(
                            RouteNames.artistProfile,
                            arguments: item.artistId,
                          );
                        },
                        child: const Text('Artist'),
                      ),
                    if (item.albumId != null && item.albumId!.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          Navigator.of(context).pushNamed(
                            RouteNames.albumDetails,
                            arguments: item.albumId,
                          );
                        },
                        child: const Text('Album'),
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
    final provider = _activeProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final barColor = isDark
        ? const Color(0xFF0D0D16)
        : theme.colorScheme.surface;

    final player = _maybeRead<PlayerProvider>(context);

    return ChangeNotifierProvider<DiscoveryRadarProvider>.value(
      value: provider,
      child: Scaffold(
        backgroundColor: canvasColor,
        appBar: AppBar(
          backgroundColor: barColor,
          titleSpacing: AppDimensions.md,
          title: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1F1F28) : AppColors.cardLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.radar_rounded,
                  size: 19,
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
                      'Home Discovery',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 10,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.notifications),
              icon: const Icon(Icons.notifications_none_rounded, size: 22),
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
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? const Color(0xFF292933)
                        : AppColors.cardLight,
                    border: Border.all(
                      color: const Color(0xFFD0BCFF).withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Icon(
                    Icons.person_outline_rounded,
                    size: 18,
                    color: Color(0xFFD0BCFF),
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: player == null
            ? null
            : Consumer<PlayerProvider>(
                builder: (context, activePlayer, _) {
                  final track = activePlayer.state.currentTrack;
                  if (track == null) return const SizedBox.shrink();
                  return SafeArea(
                    top: false,
                    child: MiniPlayer(
                      title: track.title,
                      artistName: track.artistName,
                      onTap: () =>
                          Navigator.of(context)
                              .pushNamed(RouteNames.fullPlayer),
                      onPlayPause: () {
                        if (activePlayer.state.status.isActive) {
                          activePlayer.pause();
                        } else {
                          activePlayer.playTrack(track);
                        }
                      },
                    ),
                  );
                },
              ),
        body: SafeArea(
          child: Consumer<DiscoveryRadarProvider>(
            builder: (context, radar, _) {
              final isAcousticFocus = radar.selectedMode == 'acoustic_map';
              final hasCatalogContent =
                  radar.featuredDrop != null ||
                  radar.nodes.isNotEmpty ||
                  radar.quickBites.isNotEmpty;

              return RefreshIndicator(
                color: const Color(0xFFA078FF),
                onRefresh: () => radar.loadRadar(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 120),
                  children: [
                    // 1. Telemetry Bar & Context Heading
                    _RadarTelemetryHeader(
                      telemetry: radar.telemetry,
                      isLoading: radar.isLoading,
                      hasActiveFilters: radar.hasActiveFilters,
                      onOpenFilters: () => _openFilterSheet(radar),
                    ),

                    // 2. Interactive Radar Mode Switcher
                    _RadarModeSwitcher(
                      modes: radar.availableModes,
                      selectedModeId: radar.selectedMode,
                      onSelect: radar.selectMode,
                    ),

                    // Active Filter Pill Strip (cluster / BPM)
                    if (radar.hasActiveFilters)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppDimensions.md,
                          0,
                          AppDimensions.md,
                          AppDimensions.sm,
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (radar.activeCluster != null)
                              InputChip(
                                label: Text('Cluster: ${radar.activeCluster}'),
                                onDeleted: () =>
                                    radar.loadRadar(clearCluster: true),
                              ),
                            if (radar.minBpm != null || radar.maxBpm != null)
                              InputChip(
                                label: Text(
                                  'Tempo: ${radar.minBpm ?? 40}–${radar.maxBpm ?? 200} BPM',
                                ),
                                onDeleted: () =>
                                    radar.loadRadar(clearBpm: true),
                              ),
                            TextButton(
                              onPressed: radar.clearAllFilters,
                              child: const Text('Clear all'),
                            ),
                          ],
                        ),
                      ),

                    // 3. Loading / Error / Empty / Full Stitch Radar Feed
                    if (radar.isLoading && !hasCatalogContent)
                      _RadarLoadingSkeleton(isDark: isDark)
                    else if (radar.failure != null && !hasCatalogContent)
                      Padding(
                        padding: const EdgeInsets.all(AppDimensions.md),
                        child: AppErrorWidget(
                          message: radar.sessionExpired
                              ? 'Your session expired. Sign in again to '
                                    'personalize your Discovery Radar.'
                              : radar.failure!.message,
                          onRetry: radar.sessionExpired
                              ? () =>
                                    Navigator.of(context)
                                        .pushNamed(RouteNames.signIn)
                              : () => radar.loadRadar(),
                        ),
                      )
                    else if (!hasCatalogContent)
                      Padding(
                        padding: const EdgeInsets.all(AppDimensions.lg),
                        child: AppEmptyState(
                          icon: Icons.radar_outlined,
                          title: radar.hasActiveFilters
                              ? 'No catalog tracks match these filters'
                              : 'No catalog tracks on your radar yet',
                          subtitle: radar.hasActiveFilters
                              ? 'Try clearing your active cluster or tempo '
                                    'range to inspect the full catalog radar.'
                              : 'Play tracks or select favorite genres to '
                                    'populate your sonic discovery radar.',
                          action: ElevatedButton(
                            onPressed: radar.hasActiveFilters
                                ? radar.clearAllFilters
                                : () => radar.loadRadar(),
                            child: Text(
                              radar.hasActiveFilters
                                  ? 'Reset Filters'
                                  : 'Refresh Radar',
                            ),
                          ),
                        ),
                      )
                    else ...[
                      // In Acoustic Map mode, elevate the expanded interactive
                      // radar visualization to the top of the viewport.
                      if (isAcousticFocus) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.md,
                          ),
                          child: SonicRadarMap(
                            nodes: radar.nodes,
                            edges: radar.edges,
                            highlightedNode: radar.highlightedNode,
                            activeCluster: radar.activeCluster,
                            isPolarRadarView: radar.isPolarRadarView,
                            expanded: true,
                            onToggleView: radar.toggleTopologyView,
                            onNodeTap: (node) => radar.highlightNode(node.id),
                            onExploreCluster: (node) =>
                                radar.exploreCluster(node.label),
                            onClearCluster: () =>
                                radar.loadRadar(clearCluster: true),
                          ),
                        ),
                        const SizedBox(height: AppDimensions.lg),
                      ],

                      // Hero Featured Radar Drop
                      if (radar.featuredDrop != null) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.md,
                          ),
                          child: RadarHeroCard(
                            featured: radar.featuredDrop!,
                            calibrationLabel: radar.telemetry.calibrationLabel,
                            onQuickListen: () => _handleQuickListen(radar),
                            onToggleSave: () => _handleToggleLike(
                              radar,
                              radar.featuredDrop!.trackId,
                              radar.featuredDrop!.title,
                            ),
                            onOpenBreakdown: () =>
                                _showRadarBreakdown(radar, radar.featuredDrop!),
                          ),
                        ),
                        const SizedBox(height: AppDimensions.lg),
                      ],

                      // 2D Sonic Topology Radar Map (standard placement)
                      if (!isAcousticFocus) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.md,
                          ),
                          child: SonicRadarMap(
                            nodes: radar.nodes,
                            edges: radar.edges,
                            highlightedNode: radar.highlightedNode,
                            activeCluster: radar.activeCluster,
                            isPolarRadarView: radar.isPolarRadarView,
                            onToggleView: radar.toggleTopologyView,
                            onNodeTap: (node) => radar.highlightNode(node.id),
                            onExploreCluster: (node) =>
                                radar.exploreCluster(node.label),
                            onClearCluster: () =>
                                radar.loadRadar(clearCluster: true),
                          ),
                        ),
                        const SizedBox(height: AppDimensions.lg),
                      ],

                      // Emerging Creators Horizontal Tray (real catalog artists)
                      if (radar.creators.isNotEmpty) ...[
                        _EmergingCreatorsSection(
                          creators: radar.creators,
                          onViewAll: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.search),
                          onOpenProfile: (creator) => Navigator.of(context)
                              .pushNamed(
                                RouteNames.artistProfile,
                                arguments: creator.artistId,
                              ),
                          onListenCreator: (creator) {
                            final top = creator.topTrack;
                            if (top == null) return;
                            _playTrackWithContext(
                              radar,
                              top,
                              radar.quickBites
                                  .map((b) => b.toTrackModel())
                                  .toList(growable: false),
                            );
                          },
                          onQueueCreator: (creator) {
                            final top = creator.topTrack;
                            if (top == null) return;
                            _addTrackToQueue(top);
                          },
                        ),
                        const SizedBox(height: AppDimensions.lg),
                      ],

                      // Studio Prompt Inspirations (clearly separated sample
                      // data — never presented as live AI recommendations)
                      if (radar.samplePrompts.isNotEmpty) ...[
                        _SamplePromptsSection(
                          prompts: radar.samplePrompts,
                          onOpenStudio: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.aiStudio),
                          onRemixPrompt: (prompt) => Navigator.of(context)
                              .pushNamed(
                                RouteNames.acousticPrompt,
                                arguments: prompt.prompt,
                              ),
                        ),
                        const SizedBox(height: AppDimensions.lg),
                      ],

                      // Quick Sound Bites 2x2 Grid (real catalog tracks)
                      if (radar.quickBites.isNotEmpty)
                        _QuickSoundBitesSection(
                          bites: radar.quickBites,
                          onShuffle: radar.shuffleQuickBites,
                          onPlayBite: (item) => _playTrackWithContext(
                            radar,
                            item.toTrackModel(),
                            radar.quickBites
                                .map((b) => b.toTrackModel())
                                .toList(growable: false),
                          ),
                          onInspectBite: (item) =>
                              _showSoundBiteDetails(radar, item),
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

class _RadarTelemetryHeader extends StatelessWidget {
  const _RadarTelemetryHeader({
    required this.telemetry,
    required this.isLoading,
    required this.hasActiveFilters,
    required this.onOpenFilters,
  });

  final DiscoveryRadarTelemetry telemetry;
  final bool isLoading;
  final bool hasActiveFilters;
  final VoidCallback onOpenFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final filterBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    final statusCopy = isLoading
        ? 'SYNCING CATALOG RADAR...'
        : '${telemetry.catalogTrackCount} CATALOG TRACKS • '
              '${telemetry.clusterCount} CLUSTERS';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.sm,
        AppDimensions.md,
        AppDimensions.sm,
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
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF4AE176),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        statusCopy,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF4AE176),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppDimensions.sm),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Material(
                    color: filterBg,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: IconButton(
                      tooltip: 'Acoustic Filters',
                      onPressed: onOpenFilters,
                      icon: const Icon(Icons.tune_rounded, size: 20),
                    ),
                  ),
                  if (hasActiveFilters)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFD0BCFF),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  'Discovery Radar',
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                telemetry.calibrationLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RadarModeSwitcher extends StatelessWidget {
  const _RadarModeSwitcher({
    required this.modes,
    required this.selectedModeId,
    required this.onSelect,
  });

  final List<RadarModeOption> modes;
  final String selectedModeId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final inactiveBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.xs,
        AppDimensions.md,
        AppDimensions.md,
      ),
      child: Row(
        children: [
          for (var i = 0; i < modes.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Builder(
              builder: (context) {
                final mode = modes[i];
                final selected = mode.id == selectedModeId;
                return Material(
                  color: selected ? const Color(0xFFD0BCFF) : inactiveBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                  child: InkWell(
                    onTap: () => onSelect(mode.id),
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      child: Text(
                        mode.label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: selected
                              ? const Color(0xFF3C0091)
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _EmergingCreatorsSection extends StatelessWidget {
  const _EmergingCreatorsSection({
    required this.creators,
    required this.onViewAll,
    required this.onOpenProfile,
    required this.onListenCreator,
    required this.onQueueCreator,
  });

  final List<RadarCreatorItem> creators;
  final VoidCallback onViewAll;
  final ValueChanged<RadarCreatorItem> onOpenProfile;
  final ValueChanged<RadarCreatorItem> onListenCreator;
  final ValueChanged<RadarCreatorItem> onQueueCreator;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final secondaryBtnBg = isDark
        ? const Color(0xFF292933)
        : AppColors.surfaceLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Emerging Creators',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Catalog artists matched to your sonic radar',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: onViewAll,
                child: Text(
                  'VIEW ALL',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppDimensions.sm),
        SizedBox(
          height: 178,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            itemCount: creators.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final creator = creators[index];
              final isPrimaryActionListen = creator.topTrack != null;
              return Container(
                width: 256,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Stack(
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  AppDimensions.radiusSm,
                                ),
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    Color(0xFF4C1D95),
                                    Color(0xFF0E7490),
                                  ],
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child:
                                  (creator.imageUrl != null &&
                                      creator.imageUrl!.isNotEmpty)
                                  ? Image.network(
                                      creator.imageUrl!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.graphic_eq_rounded,
                                        color: Color(0xFFE9DDFF),
                                      ),
                                    )
                                  : const Icon(
                                      Icons.graphic_eq_rounded,
                                      color: Color(0xFFE9DDFF),
                                    ),
                            ),
                            if (creator.isAiCreator)
                              Positioned(
                                right: 3,
                                bottom: 3,
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xFF4AE176),
                                    border: Border.all(
                                      color: cardBg,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              InkWell(
                                onTap: () => onOpenProfile(creator),
                                child: Text(
                                  creator.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                creator.matchReason.isNotEmpty
                                    ? creator.matchReason
                                    : creator.primaryGenre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: creator.isAiCreator
                                      ? const Color(0xFF4AE176)
                                      : const Color(0xFFADC6FF),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${creator.trackCount} '
                                '${creator.trackCount == 1 ? 'track' : 'tracks'} • '
                                '${creator.primaryGenre}',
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
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Text(
                        creator.bio,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 36,
                            child: ElevatedButton.icon(
                              onPressed: isPrimaryActionListen
                                  ? () => onListenCreator(creator)
                                  : () => onOpenProfile(creator),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFA078FF),
                                foregroundColor: const Color(0xFF3C0091),
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusSm,
                                  ),
                                ),
                              ),
                              icon: Icon(
                                isPrimaryActionListen
                                    ? Icons.play_arrow_rounded
                                    : Icons.person_outline_rounded,
                                size: 16,
                              ),
                              label: Text(
                                isPrimaryActionListen ? 'Listen' : 'Profile',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: const Color(0xFF3C0091),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: Material(
                            color: secondaryBtnBg,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusSm,
                            ),
                            child: IconButton(
                              tooltip: 'View ${creator.name} profile',
                              padding: EdgeInsets.zero,
                              onPressed: () => onOpenProfile(creator),
                              icon: const Icon(
                                Icons.person_outline_rounded,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                        if (creator.topTrack != null) ...[
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 36,
                            height: 36,
                            child: Material(
                              color: secondaryBtnBg,
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusSm,
                              ),
                              child: IconButton(
                                tooltip: 'Queue ${creator.name} top track',
                                padding: EdgeInsets.zero,
                                onPressed: () => onQueueCreator(creator),
                                icon: const Icon(
                                  Icons.queue_music_rounded,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SamplePromptsSection extends StatelessWidget {
  const _SamplePromptsSection({
    required this.prompts,
    required this.onOpenStudio,
    required this.onRemixPrompt,
  });

  final List<RadarSamplePrompt> prompts;
  final VoidCallback onOpenStudio;
  final ValueChanged<RadarSamplePrompt> onRemixPrompt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final chipBg = isDark ? const Color(0xFF34343E) : AppColors.surfaceLight;
    final btnBg = isDark ? const Color(0xFF292933) : AppColors.surfaceLight;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Studio Prompt Recipes',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusFull,
                            ),
                          ),
                          child: Text(
                            'SAMPLE',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFADC6FF),
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Curated studio prompt examples — separate from live '
                      'catalog recommendations',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: onOpenStudio,
                child: Text(
                  'STUDIO LAB',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.sm),
          for (var i = 0; i < prompts.length; i++) ...[
            if (i > 0) const SizedBox(height: AppDimensions.sm),
            Builder(
              builder: (context) {
                final item = prompts[i];
                final accent = item.accent == 'tertiary'
                    ? const Color(0xFF4AE176)
                    : const Color(0xFFD0BCFF);
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                item.accent == 'tertiary'
                                    ? Icons.graphic_eq_rounded
                                    : Icons.auto_awesome,
                                size: 15,
                                color: accent,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                item.category.toUpperCase(),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: accent,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            item.isDemoSample
                                ? 'Studio Preview'
                                : 'Saved Recipe',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '"${item.prompt}"',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (item.bpmHint != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: chipBg,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'BPM ${item.bpmHint}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(fontSize: 10),
                                    ),
                                  ),
                                if (item.keyHint != null &&
                                    item.keyHint!.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: chipBg,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Key: ${item.keyHint}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(fontSize: 10),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton.icon(
                            onPressed: () => onRemixPrompt(item),
                            style: TextButton.styleFrom(
                              backgroundColor: btnBg,
                              foregroundColor: accent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: const Size(0, 32),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppDimensions.radiusSm,
                                ),
                              ),
                            ),
                            icon: const Icon(
                              Icons.fork_right_rounded,
                              size: 16,
                            ),
                            label: Text(
                              'Remix in Studio',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickSoundBitesSection extends StatelessWidget {
  const _QuickSoundBitesSection({
    required this.bites,
    required this.onShuffle,
    required this.onPlayBite,
    required this.onInspectBite,
  });

  final List<RecommendationModel> bites;
  final VoidCallback onShuffle;
  final ValueChanged<RecommendationModel> onPlayBite;
  final ValueChanged<RecommendationModel> onInspectBite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final badgeBg = isDark
        ? const Color(0xFF0D0D16).withValues(alpha: 0.85)
        : theme.colorScheme.surface.withValues(alpha: 0.90);

    final visible = bites.take(6).toList(growable: false);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Quick Sound Bites',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tap to play or inspect catalog track metadata',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: onShuffle,
                child: Text(
                  'SHUFFLE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFADC6FF),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.sm),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: visible.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.78,
            ),
            itemBuilder: (context, index) {
              final item = visible[index];
              final accent = const <Color>[
                Color(0xFFD0BCFF),
                Color(0xFF4AE176),
                Color(0xFFADC6FF),
              ][index % 3];
              final tagLabel = item.bpm != null
                  ? '${item.bpm} BPM'
                  : (item.genres.isNotEmpty
                        ? item.genres.first
                        : item.formattedDuration);

              return Material(
                color: cardBg,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                child: InkWell(
                  onTap: () => onPlayBite(item),
                  onLongPress: () => onInspectBite(item),
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusSm,
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (item.artworkUrl != null &&
                                    item.artworkUrl!.isNotEmpty)
                                  Image.network(
                                    item.artworkUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        _BiteGradientCover(index: index),
                                  )
                                else
                                  _BiteGradientCover(index: index),
                                Center(
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: badgeBg,
                                    ),
                                    child: Icon(
                                      Icons.play_arrow_rounded,
                                      size: 24,
                                      color: accent,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: InkWell(
                                    onTap: () => onInspectBite(item),
                                    borderRadius: BorderRadius.circular(
                                      AppDimensions.radiusFull,
                                    ),
                                    child: Container(
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: badgeBg,
                                      ),
                                      child: Icon(
                                        Icons.info_outline_rounded,
                                        size: 14,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: 6,
                                  bottom: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badgeBg,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      tagLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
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
                        const SizedBox(height: 2),
                        Text(
                          item.artistName.isNotEmpty
                              ? item.artistName
                              : 'Cadence Artist',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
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

class _BiteGradientCover extends StatelessWidget {
  const _BiteGradientCover({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    const palettes = <List<Color>>[
      <Color>[Color(0xFF2E1065), Color(0xFF0F172A)],
      <Color>[Color(0xFF064E3B), Color(0xFF0F172A)],
      <Color>[Color(0xFF1E3A8A), Color(0xFF13121C)],
      <Color>[Color(0xFF4C1D95), Color(0xFF1E293B)],
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palettes[index % palettes.length],
        ),
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 124,
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarLoadingSkeleton extends StatelessWidget {
  const _RadarLoadingSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        children: [
          Container(
            height: 310,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
          ),
          const SizedBox(height: AppDimensions.lg),
          Container(
            height: 240,
            decoration: BoxDecoration(
              color: surface,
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
                    color: surface,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  height: 150,
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
