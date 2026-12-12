import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../models/search_result_model.dart';
import '../providers/search_provider.dart';
import '../widgets/search_bar.dart';
import '../widgets/search_result_tile.dart';
import 'search_filter_screen.dart';

/// Cadence AI Search Results screen (SRS Screen 38 & FR-SEARCH-01..03)
/// reproducing the Stitch `cadence_ai_search_results` reference natively with
/// categorized sections (Top Result, Tracks, Artists, Albums, Playlists),
/// category tabs with live backend counts, pagination (`Load More` + scroll),
/// filter/query state preservation, and playback/detail routing.
class SearchResultsScreen extends StatefulWidget {
  const SearchResultsScreen({
    super.key,
    this.provider,
    this.initialQuery,
    this.initialFilters,
  });

  final SearchProvider? provider;
  final String? initialQuery;
  final SearchFilterOptions? initialFilters;

  @override
  State<SearchResultsScreen> createState() => _SearchResultsScreenState();
}

class _SearchResultsScreenState extends State<SearchResultsScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  SearchProvider? _ownedProvider;
  SearchProvider? _activeProvider;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final routeArgs = ModalRoute.of(context)?.settings.arguments;
    SearchProvider? argProvider;
    String? argQuery;
    SearchFilterOptions? argFilters;

    if (routeArgs is SearchProvider) {
      argProvider = routeArgs;
    } else if (routeArgs is String) {
      argQuery = routeArgs;
    } else if (routeArgs is Map<String, Object?>) {
      if (routeArgs['provider'] is SearchProvider) {
        argProvider = routeArgs['provider'] as SearchProvider;
      }
      if (routeArgs['query'] is String) {
        argQuery = routeArgs['query'] as String;
      }
      if (routeArgs['filters'] is SearchFilterOptions) {
        argFilters = routeArgs['filters'] as SearchFilterOptions;
      }
    }

    final inherited = _maybeRead<SearchProvider>(context);
    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (argProvider != null) {
      _activeProvider = argProvider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      final auth = _maybeRead<AuthProvider>(context);
      _ownedProvider = SearchProvider(readAccessToken: auth?.getAccessToken);
      _activeProvider = _ownedProvider;
    }

    final provider = _activeProvider!;
    final seedQuery = widget.initialQuery ?? argQuery;
    final seedFilters = widget.initialFilters ?? argFilters;

    final effectiveQuery = (seedQuery != null && seedQuery.trim().isNotEmpty)
        ? seedQuery
        : provider.query;
    _controller.text = effectiveQuery;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (seedFilters != null) {
        await provider.applyFilters(seedFilters);
      }
      if (seedQuery != null &&
          seedQuery.trim().isNotEmpty &&
          seedQuery.trim() != provider.query.trim()) {
        await provider.submitQuery(seedQuery, saveHistory: true);
      } else if (provider.hasActiveSearchView &&
          provider.results.isEmpty &&
          !provider.isLoading &&
          provider.failure == null) {
        await provider.submitQuery(provider.query, saveHistory: false);
      }
    });
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _controller.dispose();
    _ownedProvider?.dispose();
    super.dispose();
  }

  void _onScroll() {
    final provider = _activeProvider;
    if (provider == null || !provider.hasMore || provider.isLoadingMore) return;
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 220) {
      provider.loadNextPage();
    }
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _openFilterScreen(SearchProvider search) async {
    final updated = await Navigator.of(context).push<SearchFilterOptions>(
      MaterialPageRoute<SearchFilterOptions>(
        settings: const RouteSettings(name: RouteNames.searchFilter),
        builder: (_) => SearchFilterScreen(
          initialFilters: search.filters,
          availableGenres: search.explore.availableGenres,
          activeQuery: search.query,
          currentResultCount: search.pagination.totalItems > 0
              ? search.pagination.totalItems
              : search.results.length,
        ),
      ),
    );
    if (updated != null && mounted) {
      await search.applyFilters(updated);
    }
  }

  void _showVoiceNotice() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Voice search requires microphone permission and speech provider '
          'configuration.',
        ),
      ),
    );
  }

  Future<void> _selectCategoryTab(SearchProvider search, String tab) async {
    final current = search.filters;
    if (tab == 'All') {
      await search.applyFilters(
        current.copyWith(contentTypes: const <String>{}),
      );
      return;
    }
    await search.applyFilters(current.copyWith(contentTypes: <String>{tab}));
  }

  Future<void> _handleResultTap(
    SearchResultModel result,
    List<SearchResultModel> allResults,
  ) async {
    switch (result.type.toLowerCase()) {
      case 'track':
        final player = _maybeRead<PlayerProvider>(context);
        final queue = _maybeRead<QueueProvider>(context);
        final trackResults = allResults
            .where((r) => r.type.toLowerCase() == 'track')
            .map((r) => r.toTrackModel())
            .toList(growable: false);
        final startIdx = trackResults.indexWhere((t) => t.id == result.id);
        if (queue != null && trackResults.isNotEmpty) {
          queue.setQueue(
            trackResults,
            initialIndex: startIdx >= 0 ? startIdx : 0,
          );
        }
        if (player != null) {
          await player.playTrack(result.toTrackModel());
        }
        return;
      case 'artist':
        Navigator.of(context)
            .pushNamed(RouteNames.artistProfile, arguments: result.id);
        return;
      case 'album':
        Navigator.of(context)
            .pushNamed(RouteNames.albumDetails, arguments: result.id);
        return;
      case 'playlist':
        Navigator.of(context)
            .pushNamed(RouteNames.playlistDetails, arguments: result.id);
        return;
    }
  }

  String _activeTabKey(SearchFilterOptions filters) {
    if (filters.contentTypes.length == 1) {
      return filters.contentTypes.first;
    }
    return 'All';
  }

  static String _timelineLabel(String timeline) {
    return switch (timeline) {
      'this_year' => 'This Year',
      'last_30d' => 'Last 30d',
      '2020_2023' => '2020–23',
      _ => 'Anytime',
    };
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

    return ChangeNotifierProvider<SearchProvider>.value(
      value: provider,
      child: Scaffold(
        backgroundColor: canvasColor,
        appBar: AppBar(
          backgroundColor: barColor,
          titleSpacing: AppDimensions.sm,
          title: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[Color(0xFFA078FF), Color(0xFF3C0091)],
                  ),
                ),
                child: const Icon(
                  Icons.graphic_eq,
                  size: 16,
                  color: Color(0xFFE9DDFF),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Search Results',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.05,
                      ),
                    ),
                    Text(
                      'Cadence Discovery',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 10,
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
              icon: const Icon(Icons.notifications_none, size: 22),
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
                    Icons.person_outline,
                    size: 18,
                    color: Color(0xFFD0BCFF),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Consumer<SearchProvider>(
            builder: (context, search, _) {
              final activeTab = _activeTabKey(search.filters);
              final isCategorizedAllMode = activeTab == 'All';

              return ListView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.md,
                  AppDimensions.sm,
                  AppDimensions.md,
                  112,
                ),
                children: [
                  // 1. Search Input Header Deck + Audio Filters button
                  CadenceSearchBar(
                    controller: _controller,
                    hasText: search.hasActiveQuery,
                    activeFilterCount: search.filters.totalActiveCount,
                    onChanged: search.onQueryChanged,
                    onSubmitted: (q) =>
                        search.submitQuery(q, saveHistory: true),
                    onClear: () {
                      _controller.clear();
                      search.clearQuery();
                    },
                    onVoiceTap: _showVoiceNotice,
                    onFilterTap: () => _openFilterScreen(search),
                  ),
                  const SizedBox(height: AppDimensions.sm + 2),

                  // 2. Segmented Category Chips Carousel (with real counts)
                  _CategoryCarousel(
                    activeTab: activeTab,
                    counts: search.counts,
                    onSelect: (tab) => _selectCategoryTab(search, tab),
                  ),

                  // 3. Active Calibration Filter Chips
                  if (search.filters.hasAdvancedFilters) ...[
                    const SizedBox(height: AppDimensions.sm),
                    _ActiveFilterSummaryWrap(
                      filters: search.filters,
                      timelineLabel: _timelineLabel(search.filters.timeline),
                      onOpenFilters: () => _openFilterScreen(search),
                      onApplyFilters: search.applyFilters,
                      onReset: search.resetFilters,
                    ),
                  ],

                  const SizedBox(height: AppDimensions.md),

                  // 4. Body states (Loading / Error / Empty / Results)
                  if (search.isLoading)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Column(
                        children: [
                          const CircularProgressIndicator(
                            color: Color(0xFFA078FF),
                          ),
                          const SizedBox(height: AppDimensions.md),
                          Text(
                            'Searching Cadence catalog...',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (search.failure != null)
                    AppErrorWidget(
                      message: search.failure!.message,
                      onRetry: () =>
                          search.submitQuery(search.query, saveHistory: false),
                    )
                  else if (!search.hasActiveSearchView)
                    const AppEmptyState(
                      icon: Icons.search_rounded,
                      title: 'Enter a query or choose filters',
                      subtitle: 'Search across tracks, artists, albums, and playlists.',
                    )
                  else if (search.results.isEmpty) ...[
                    AppEmptyState(
                      icon: Icons.search_off_rounded,
                      title: search.hasActiveQuery
                          ? 'No results for "${search.query.trim()}"'
                          : 'No matching results found',
                      subtitle: 'Try a broader keyword or clear your active calibration filters.',
                      action: search.filters.totalActiveCount > 0
                          ? ElevatedButton(
                              onPressed: search.resetFilters,
                              child: const Text('Reset Filters'),
                            )
                          : null,
                    ),
                    const SizedBox(height: AppDimensions.lg),
                    _GenerativeStudioBanner(
                      query: search.query,
                      onTap: () =>
                          Navigator.of(context).pushNamed(RouteNames.aiStudio),
                    ),
                  ] else if (isCategorizedAllMode) ...[
                    // Categorized Stitch Layout (Top Match + Tracks + Artists + Albums + Playlists)
                    if (search.topResult != null) ...[
                      _TopResultHeroCard(
                        item: search.topResult!,
                        onPrimaryAction: () =>
                            _handleResultTap(search.topResult!, search.results),
                        onLibraryTap: () =>
                            Navigator.of(context).pushNamed(RouteNames.library),
                      ),
                      const SizedBox(height: AppDimensions.lg),
                    ],
                    if (search.trackResults.isNotEmpty) ...[
                      _TracksSection(
                        tracks: search.trackResults,
                        totalTracks: search.counts.tracks > 0
                            ? search.counts.tracks
                            : search.trackResults.length,
                        onSeeAll: () => _selectCategoryTab(search, 'Tracks'),
                        onTrackTap: (track) =>
                            _handleResultTap(track, search.results),
                      ),
                      const SizedBox(height: AppDimensions.lg),
                    ],
                    if (search.artistResults.isNotEmpty) ...[
                      _ArtistsCarouselSection(
                        artists: search.artistResults,
                        onArtistTap: (artist) =>
                            _handleResultTap(artist, search.results),
                      ),
                      const SizedBox(height: AppDimensions.lg),
                    ],
                    if (search.albumResults.isNotEmpty) ...[
                      _AlbumsSection(
                        albums: search.albumResults,
                        onSeeAll: () => _selectCategoryTab(search, 'Albums'),
                        onAlbumTap: (album) =>
                            _handleResultTap(album, search.results),
                      ),
                      const SizedBox(height: AppDimensions.lg),
                    ],
                    if (search.playlistResults.isNotEmpty) ...[
                      _PlaylistsGridSection(
                        playlists: search.playlistResults,
                        onPlaylistTap: (playlist) =>
                            _handleResultTap(playlist, search.results),
                      ),
                      const SizedBox(height: AppDimensions.lg),
                    ],
                    if (search.hasMore || search.isLoadingMore) ...[
                      _PaginationFooter(
                        loadedCount: search.results.length,
                        totalCount: search.pagination.totalItems,
                        isLoadingMore: search.isLoadingMore,
                        onLoadMore: search.loadNextPage,
                      ),
                      const SizedBox(height: AppDimensions.lg),
                    ],
                    _GenerativeStudioBanner(
                      query: search.query,
                      onTap: () =>
                          Navigator.of(context).pushNamed(RouteNames.aiStudio),
                    ),
                  ] else ...[
                    // Single-category list view using existing SearchResultTile + pagination
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            activeTab,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          search.pagination.totalItems > 0
                              ? 'Showing ${search.results.length} of ${search.pagination.totalItems}'
                              : '${search.results.length} results',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppDimensions.sm + 2),
                    for (var i = 0; i < search.results.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppDimensions.sm),
                      SearchResultTile(
                        result: search.results[i],
                        onTap: () =>
                            _handleResultTap(search.results[i], search.results),
                      ),
                    ],
                    if (search.hasMore || search.isLoadingMore) ...[
                      const SizedBox(height: AppDimensions.md),
                      _PaginationFooter(
                        loadedCount: search.results.length,
                        totalCount: search.pagination.totalItems,
                        isLoadingMore: search.isLoadingMore,
                        onLoadMore: search.loadNextPage,
                      ),
                    ],
                    const SizedBox(height: AppDimensions.lg),
                    _GenerativeStudioBanner(
                      query: search.query,
                      onTap: () =>
                          Navigator.of(context).pushNamed(RouteNames.aiStudio),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CategoryCarousel extends StatelessWidget {
  const _CategoryCarousel({
    required this.activeTab,
    required this.counts,
    required this.onSelect,
  });

  final String activeTab;
  final SearchResultCounts counts;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final chipBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final stemBg = isDark ? const Color(0xFF292933) : AppColors.surfaceLight;

    final tabs = <({String key, String label, bool isAi})>[
      (key: 'All', label: 'All Results', isAi: false),
      (
        key: 'Tracks',
        label: counts.tracks > 0 ? 'Tracks (${counts.tracks})' : 'Tracks',
        isAi: false,
      ),
      (
        key: 'Artists',
        label: counts.artists > 0 ? 'Artists (${counts.artists})' : 'Artists',
        isAi: false,
      ),
      (key: 'AI Stems', label: 'AI Stems', isAi: true),
      (
        key: 'Playlists',
        label: counts.playlists > 0
            ? 'Playlists (${counts.playlists})'
            : 'Playlists',
        isAi: false,
      ),
      (
        key: 'Albums',
        label: counts.albums > 0 ? 'Albums (${counts.albums})' : 'Albums',
        isAi: false,
      ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Builder(
              builder: (context) {
                final tab = tabs[i];
                final selected = activeTab == tab.key;
                final bg = selected
                    ? const Color(0xFFA078FF)
                    : (tab.isAi ? stemBg : chipBg);
                final fg = selected
                    ? const Color(0xFF3C0091)
                    : (tab.isAi
                          ? const Color(0xFFADC6FF)
                          : theme.colorScheme.onSurfaceVariant);

                return Material(
                  color: bg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                  child: InkWell(
                    onTap: () => onSelect(tab.key),
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (selected) ...[
                            const Icon(
                              Icons.done_rounded,
                              size: 15,
                              color: Color(0xFF3C0091),
                            ),
                            const SizedBox(width: 5),
                          ] else if (tab.isAi) ...[
                            const Icon(
                              Icons.auto_awesome,
                              size: 14,
                              color: Color(0xFFADC6FF),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            tab.label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: fg,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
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
        ],
      ),
    );
  }
}

class _ActiveFilterSummaryWrap extends StatelessWidget {
  const _ActiveFilterSummaryWrap({
    required this.filters,
    required this.timelineLabel,
    required this.onOpenFilters,
    required this.onApplyFilters,
    required this.onReset,
  });

  final SearchFilterOptions filters;
  final String timelineLabel;
  final VoidCallback onOpenFilters;
  final ValueChanged<SearchFilterOptions> onApplyFilters;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        if (filters.hasBpmFilter)
          InputChip(
            label: Text(
              'BPM: ${filters.minBpm ?? SearchFilterOptions.bpmMinBound}–${filters.maxBpm ?? SearchFilterOptions.bpmMaxBound}',
            ),
            onPressed: onOpenFilters,
            onDeleted: () => onApplyFilters(filters.copyWith(clearBpm: true)),
          ),
        if (filters.hasTuningFilter)
          InputChip(
            label: Text('${filters.tuningHz} Hz'),
            onPressed: onOpenFilters,
            onDeleted: () =>
                onApplyFilters(filters.copyWith(clearTuning: true)),
          ),
        if (filters.aiOnly)
          InputChip(
            label: const Text('AI Only'),
            onPressed: onOpenFilters,
            onDeleted: () => onApplyFilters(filters.copyWith(aiOnly: false)),
          ),
        if (filters.losslessOnly)
          InputChip(
            label: const Text('Hi-Res'),
            onPressed: onOpenFilters,
            onDeleted: () =>
                onApplyFilters(filters.copyWith(losslessOnly: false)),
          ),
        if (filters.instrumentalOnly)
          InputChip(
            label: const Text('Instrumental'),
            onPressed: onOpenFilters,
            onDeleted: () =>
                onApplyFilters(filters.copyWith(instrumentalOnly: false)),
          ),
        for (final mood in filters.moods)
          InputChip(
            label: Text(mood),
            onPressed: onOpenFilters,
            onDeleted: () {
              final next = Set<String>.from(filters.moods)..remove(mood);
              onApplyFilters(filters.copyWith(moods: next));
            },
          ),
        if (filters.hasTimelineFilter)
          InputChip(
            label: Text('Era: $timelineLabel'),
            onPressed: onOpenFilters,
            onDeleted: () =>
                onApplyFilters(filters.copyWith(timeline: 'anytime')),
          ),
        if (filters.sort != 'relevance')
          InputChip(
            label: Text(
              'Sort: ${filters.sort == 'popular' ? 'Most Popular' : 'Title A–Z'}',
            ),
            onPressed: onOpenFilters,
            onDeleted: () =>
                onApplyFilters(filters.copyWith(sort: 'relevance')),
          ),
        ActionChip(label: const Text('Reset Filters'), onPressed: onReset),
      ],
    );
  }
}

class _TopResultHeroCard extends StatelessWidget {
  const _TopResultHeroCard({
    required this.item,
    required this.onPrimaryAction,
    required this.onLibraryTap,
  });

  final SearchResultModel item;
  final VoidCallback onPrimaryAction;
  final VoidCallback onLibraryTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final secondaryBg = isDark
        ? const Color(0xFF292933)
        : AppColors.surfaceLight;
    final isTrack = item.type.toLowerCase() == 'track';

    final metaParts = <String>[
      item.type[0].toUpperCase() + item.type.substring(1),
      if (item.releaseYear != null) '${item.releaseYear}',
      if (item.bpm != null) '${item.bpm} BPM',
      if (item.isLossless) '24-bit Lossless',
      if (item.isAiSynthesized) 'AI Synthesized',
      if (item.genres.isNotEmpty) item.genres.take(2).join(' • '),
    ];

    return Container(
      padding: const EdgeInsets.all(12),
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
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD0BCFF).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome,
                        size: 13,
                        color: Color(0xFFD0BCFF),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'TOP RESULT',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFD0BCFF),
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                item.type.toUpperCase(),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Stack(
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusSm + 2,
                      ),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[Color(0xFF4C1D95), Color(0xFF1E1B4B)],
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                        ? Image.network(
                            item.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.music_note_rounded,
                              size: 32,
                              color: Color(0xFFE9DDFF),
                            ),
                          )
                        : Icon(
                            isTrack
                                ? Icons.music_note_rounded
                                : Icons.album_outlined,
                            size: 32,
                            color: const Color(0xFFE9DDFF),
                          ),
                  ),
                  if (item.isLossless)
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D0D16).withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'MASTER',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFD0BCFF),
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.artistName ?? item.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: const Color(0xFFD0BCFF),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      metaParts.join(' • '),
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
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton.icon(
                    onPressed: onPrimaryAction,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFA078FF),
                      foregroundColor: const Color(0xFF3C0091),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusSm + 2,
                        ),
                      ),
                    ),
                    icon: Icon(
                      isTrack
                          ? Icons.play_arrow_rounded
                          : Icons.open_in_new_rounded,
                      size: 20,
                    ),
                    label: Text(
                      isTrack ? 'Play Match' : 'Open Match',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: const Color(0xFF3C0091),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: secondaryBg,
                borderRadius: BorderRadius.circular(AppDimensions.radiusSm + 2),
                child: InkWell(
                  onTap: onLibraryTap,
                  borderRadius: BorderRadius.circular(
                    AppDimensions.radiusSm + 2,
                  ),
                  child: SizedBox(
                    height: 44,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.library_add_outlined,
                            size: 18,
                            color: theme.colorScheme.onSurface,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Library',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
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

class _TracksSection extends StatelessWidget {
  const _TracksSection({
    required this.tracks,
    required this.totalTracks,
    required this.onSeeAll,
    required this.onTrackTap,
  });

  final List<SearchResultModel> tracks;
  final int totalTracks;
  final VoidCallback onSeeAll;
  final ValueChanged<SearchResultModel> onTrackTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final listBg = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final altRowBg = isDark
        ? const Color(0xFF1F1F28).withValues(alpha: 0.45)
        : AppColors.surfaceLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      'Tracks',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Instant Stream',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: onSeeAll,
              child: Text('See all $totalTracks'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          decoration: BoxDecoration(
            color: listBg,
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < tracks.length; i++)
                Material(
                  color: i.isOdd ? altRowBg : Colors.transparent,
                  child: InkWell(
                    onTap: () => onTrackTap(tracks[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 24,
                            child: Text(
                              '${i + 1}'.padLeft(2, '0'),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusSm,
                              ),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: <Color>[
                                  Color(0xFF4C1D95),
                                  Color(0xFF1E1B4B),
                                ],
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child:
                                (tracks[i].imageUrl != null &&
                                    tracks[i].imageUrl!.isNotEmpty)
                                ? Image.network(
                                    tracks[i].imageUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const Icon(
                                      Icons.music_note_rounded,
                                      size: 20,
                                      color: Color(0xFFE9DDFF),
                                    ),
                                  )
                                : const Icon(
                                    Icons.music_note_rounded,
                                    size: 20,
                                    color: Color(0xFFE9DDFF),
                                  ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tracks[i].title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        tracks[i].artistName ??
                                            tracks[i].subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                    if (tracks[i].isLossless) ...[
                                      const SizedBox(width: 6),
                                      _MetaTagBadge(
                                        label: 'Lossless',
                                        color: const Color(0xFFE9DDFF),
                                        bgColor: const Color(0xFF292933),
                                      ),
                                    ] else if (tracks[i].hasStemsTag) ...[
                                      const SizedBox(width: 6),
                                      _MetaTagBadge(
                                        label: 'Stems',
                                        color: const Color(0xFFD8E2FF),
                                        bgColor: const Color(0xFF0566D9)
                                            .withValues(alpha: 0.35),
                                      ),
                                    ] else if (tracks[i].tuningHz != null) ...[
                                      const SizedBox(width: 6),
                                      _MetaTagBadge(
                                        label: '${tracks[i].tuningHz}Hz',
                                        color: const Color(0xFF6BFF8F),
                                        bgColor: const Color(0xFF00A74B)
                                            .withValues(alpha: 0.25),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (tracks[i].formattedDuration.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Text(
                              tracks[i].formattedDuration,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.play_circle_fill_rounded,
                            size: 26,
                            color: Color(0xFFA078FF),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetaTagBadge extends StatelessWidget {
  const _MetaTagBadge({
    required this.label,
    required this.color,
    required this.bgColor,
  });

  final String label;
  final Color color;
  final Color bgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontSize: 9, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _ArtistsCarouselSection extends StatelessWidget {
  const _ArtistsCarouselSection({
    required this.artists,
    required this.onArtistTap,
  });

  final List<SearchResultModel> artists;
  final ValueChanged<SearchResultModel> onArtistTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Artists',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              'Verified Creators',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.sm),
        SizedBox(
          height: 172,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: artists.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final artist = artists[index];
              return SizedBox(
                width: 140,
                child: Material(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  child: InkWell(
                    onTap: () => onArtistTap(artist),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 62,
                                height: 62,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: <Color>[
                                      Color(0xFF4C1D95),
                                      Color(0xFF1E1B4B),
                                    ],
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child:
                                    (artist.imageUrl != null &&
                                        artist.imageUrl!.isNotEmpty)
                                    ? Image.network(
                                        artist.imageUrl!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => const Icon(
                                          Icons.person_outline_rounded,
                                          size: 28,
                                          color: Color(0xFFE9DDFF),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.person_outline_rounded,
                                        size: 28,
                                        color: Color(0xFFE9DDFF),
                                      ),
                              ),
                              Positioned(
                                bottom: 0,
                                right: -2,
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0xFFA078FF),
                                  ),
                                  child: const Icon(
                                    Icons.verified_rounded,
                                    size: 13,
                                    color: Color(0xFF3C0091),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              Text(
                                artist.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                artist.subtitle,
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
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFA078FF),
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusFull,
                              ),
                            ),
                            child: Text(
                              'View Artist',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: const Color(0xFF3C0091),
                                fontWeight: FontWeight.w700,
                              ),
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

class _AlbumsSection extends StatelessWidget {
  const _AlbumsSection({
    required this.albums,
    required this.onSeeAll,
    required this.onAlbumTap,
  });

  final List<SearchResultModel> albums;
  final VoidCallback onSeeAll;
  final ValueChanged<SearchResultModel> onAlbumTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Albums',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(onPressed: onSeeAll, child: const Text('See all')),
          ],
        ),
        const SizedBox(height: 4),
        for (var i = 0; i < albums.length; i++) ...[
          if (i > 0) const SizedBox(height: AppDimensions.sm),
          SearchResultTile(
            result: albums[i],
            onTap: () => onAlbumTap(albums[i]),
          ),
        ],
      ],
    );
  }
}

class _PlaylistsGridSection extends StatelessWidget {
  const _PlaylistsGridSection({
    required this.playlists,
    required this.onPlaylistTap,
  });

  final List<SearchResultModel> playlists;
  final ValueChanged<SearchResultModel> onPlaylistTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      'Curated Playlists',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.auto_awesome,
                    size: 16,
                    color: Color(0xFFADC6FF),
                  ),
                ],
              ),
            ),
            Text(
              'Algorithmic',
              style: theme.textTheme.labelSmall?.copyWith(
                color: const Color(0xFFADC6FF),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.sm),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: playlists.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.78,
          ),
          itemBuilder: (context, index) {
            final playlist = playlists[index];
            return Material(
              color: cardBg,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onPlaylistTap(playlist),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 6,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: <Color>[
                                  Color(0xFF581C87),
                                  Color(0xFF1F1F28),
                                ],
                              ),
                            ),
                            child:
                                (playlist.imageUrl != null &&
                                    playlist.imageUrl!.isNotEmpty)
                                ? Image.network(
                                    playlist.imageUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const Icon(
                                      Icons.queue_music_rounded,
                                      size: 36,
                                      color: Color(0xFFE9DDFF),
                                    ),
                                  )
                                : const Icon(
                                    Icons.queue_music_rounded,
                                    size: 36,
                                    color: Color(0xFFE9DDFF),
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
                                color: Color(0xFFA078FF),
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
                    Expanded(
                      flex: 4,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              playlist.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              playlist.subtitle,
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
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _PaginationFooter extends StatelessWidget {
  const _PaginationFooter({
    required this.loadedCount,
    required this.totalCount,
    required this.isLoadingMore,
    required this.onLoadMore,
  });

  final int loadedCount;
  final int totalCount;
  final bool isLoadingMore;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (isLoadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFFA078FF),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Loading more results...',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return OutlinedButton.icon(
      onPressed: onLoadMore,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(46),
        side: BorderSide(
          color: const Color(0xFFD0BCFF).withValues(alpha: 0.45),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        ),
      ),
      icon: const Icon(Icons.expand_more_rounded, color: Color(0xFFD0BCFF)),
      label: Text(
        totalCount > loadedCount
            ? 'Load More Results ($loadedCount of $totalCount)'
            : 'Load More Results',
        style: theme.textTheme.labelLarge?.copyWith(
          color: const Color(0xFFD0BCFF),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _GenerativeStudioBanner extends StatelessWidget {
  const _GenerativeStudioBanner({required this.query, required this.onTap});

  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final topic = query.trim().isNotEmpty ? query.trim() : 'custom';

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const <Color>[Color(0xFF292933), Color(0xFF1F1F28)]
              : <Color>[AppColors.cardLight, AppColors.surfaceLight],
        ),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF0566D9).withValues(alpha: 0.35),
            ),
            child: const Icon(
              Icons.smart_toy_outlined,
              size: 20,
              color: Color(0xFFD8E2FF),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GENERATIVE SYNTHESIS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFADC6FF),
                    letterSpacing: 0.9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Looking for custom generation?',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Synthesize your own $topic track in AI Studio.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: 'Open AI Studio',
            child: Material(
              color: const Color(0xFFA078FF),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: const SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 20,
                    color: Color(0xFF3C0091),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
