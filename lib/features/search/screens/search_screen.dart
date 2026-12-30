import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/cadence_logo_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../online_music/models/online_track_model.dart';
import '../../online_music/providers/online_music_provider.dart';
import '../models/search_result_model.dart';
import '../providers/search_provider.dart';
import '../widgets/search_bar.dart';
import '../widgets/search_filter_chips.dart';
import '../widgets/search_result_tile.dart';
import '../widgets/search_suggestions.dart';
import 'search_filter_screen.dart';

/// Unified Search & Explore screen (SRS FR-SEARCH-01..04) integrating both
/// Stitch references (`cadence_ai_search_explore_1` and
/// `cadence_ai_search_explore_2`) natively with debounced multi-entity search,
/// advanced filter/sort controls, recent searches, live acoustic radar, and
/// editorial asymmetric sound archetypes.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.provider});

  final SearchProvider? provider;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  SearchProvider? _ownedProvider;
  SearchProvider? _activeProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_activeProvider != null) return;

    final inherited = _maybeRead<SearchProvider>(context);
    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      final auth = _maybeRead<AuthProvider>(context);
      _ownedProvider = SearchProvider(readAccessToken: auth?.getAccessToken);
      _activeProvider = _ownedProvider;
    }

    final provider = _activeProvider!;
    if (!provider.hasLoadedExplore) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadExplore();
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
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

  Future<void> _applyQuickQuery(String term) async {
    _controller.text = term;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: term.length),
    );
    _maybeRead<OnlineMusicProvider>(context)?.search(term);
    await _activeProvider?.submitQuery(term, saveHistory: true);
  }

  Future<void> _triggerPashtoDiscovery() async {
    _controller.text = 'Pashto';
    _controller.selection = const TextSelection.collapsed(offset: 6);
    final online = _maybeRead<OnlineMusicProvider>(context);
    if (online != null) {
      await online.discoverPashtoMusic();
    }
    await _activeProvider?.submitQuery('Pashto', saveHistory: false);
  }

  Future<void> _playOnlineTrack(
    OnlineTrackModel track,
    List<OnlineTrackModel> allTracks,
  ) async {
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;
    final playable = allTracks
        .where((t) => t.isPlayable)
        .map((t) => t.toTrackModel())
        .toList(growable: false);
    final selected = track.toTrackModel();
    final idx = playable.indexWhere((t) => t.id == selected.id);
    final sourceLabel = track.isAudius ? 'Audius' : 'Jamendo';
    await player.playTrack(
      selected,
      queue: playable.isNotEmpty ? playable : <TrackModel>[selected],
      queueIndex: idx >= 0 ? idx : 0,
      contextLabel: 'Online Search • $sourceLabel',
    );
  }

  Future<void> _handleResultTap(
    SearchResultModel result,
    List<SearchResultModel> allResults,
  ) async {
    final search = _activeProvider;
    if (search != null && search.query.trim().isNotEmpty) {
      // Ensure selected search query is recorded in history.
      search.submitQuery(search.query, saveHistory: true);
    }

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

  void _showVoiceSearchNotice() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Voice search requires microphone permission and speech provider '
          'configuration. Type a query or tap a prompt tag below.',
        ),
      ),
    );
  }

  Future<void> _openFilterScreen(SearchProvider search) async {
    final updated = await Navigator.of(context).push<SearchFilterOptions>(
      MaterialPageRoute<SearchFilterOptions>(
        settings: const RouteSettings(name: RouteNames.searchFilter),
        builder: (_) => SearchFilterScreen(
          initialFilters: search.filters,
          availableGenres: search.explore.availableGenres,
          activeQuery: search.query,
          currentResultCount: search.results.length,
        ),
      ),
    );
    if (updated != null && mounted) {
      await search.applyFilters(updated);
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
    final barColor = isDark
        ? const Color(0xFF0D0D16)
        : theme.colorScheme.surface;

    return ChangeNotifierProvider<SearchProvider>.value(
      value: provider,
      child: Scaffold(
        backgroundColor: canvasColor,
        appBar: AppBar(
          backgroundColor: barColor,
          titleSpacing: AppDimensions.md,
          title: Row(
            children: [
              const CadenceLogoWidget(
                width: 34,
                height: 34,
                circular: true,
                showFrame: true,
                padding: EdgeInsets.all(1.5),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Search',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 18,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Cadence Explore',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                ],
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
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.md,
                  AppDimensions.sm,
                  AppDimensions.md,
                  112,
                ),
                children: [
                  CadenceSearchBar(
                    controller: _controller,
                    hasText: search.hasActiveQuery,
                    activeFilterCount: search.activeFilterCount,
                    onChanged: (q) {
                      search.onQueryChanged(q);
                      _maybeRead<OnlineMusicProvider>(context)
                          ?.onSearchQueryChanged(q);
                    },
                    onSubmitted: (q) {
                      search.submitQuery(q, saveHistory: true);
                      _maybeRead<OnlineMusicProvider>(context)?.search(q);
                    },
                    onClear: () {
                      _controller.clear();
                      search.clearQuery();
                      _maybeRead<OnlineMusicProvider>(context)?.clearSearch();
                    },
                    onVoiceTap: _showVoiceSearchNotice,
                    onFilterTap: () => _openFilterScreen(search),
                  ),
                  const SizedBox(height: AppDimensions.md),
                  if (search.hasActiveSearchView) ...[
                    _OnlineSearchResultsSection(
                      onPlayTrack: _playOnlineTrack,
                    ),
                    const SizedBox(height: AppDimensions.md),
                    _ActiveSearchBody(
                      search: search,
                      onSuggestionTap: _applyQuickQuery,
                      onResultTap: (r) => _handleResultTap(r, search.results),
                      onOpenFilters: () => _openFilterScreen(search),
                    ),
                  ] else ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        avatar: const Icon(
                          Icons.language_rounded,
                          size: 16,
                          color: Color(0xFFD0BCFF),
                        ),
                        label: const Text('Discover Pashto Music (پښتو)'),
                        onPressed: _triggerPashtoDiscovery,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    _ExploreModeBody(
                      search: search,
                      onPromptTap: _applyQuickQuery,
                      onSeeAllArchetypes: () =>
                          Navigator.of(context)
                              .pushNamed(RouteNames.soundArchetypes),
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

class _ActiveSearchBody extends StatelessWidget {
  const _ActiveSearchBody({
    required this.search,
    required this.onSuggestionTap,
    required this.onResultTap,
    required this.onOpenFilters,
  });

  final SearchProvider search;
  final ValueChanged<String> onSuggestionTap;
  final ValueChanged<SearchResultModel> onResultTap;
  final VoidCallback onOpenFilters;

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
    final filters = search.filters;
    final emptyTitle = search.hasActiveQuery
        ? 'No results for "${search.query.trim()}"'
        : 'No matching items found';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchFilterChips(
          selectedFilter: search.selectedFilter,
          onFilterChanged: search.selectFilter,
        ),
        if (filters.hasAdvancedFilters) ...[
          const SizedBox(height: AppDimensions.sm),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (filters.contentTypes.length > 1 ||
                  (filters.contentTypes.length == 1 && filters.type == 'All'))
                InputChip(
                  label: Text('Types: ${filters.contentTypes.join(', ')}'),
                  onPressed: onOpenFilters,
                  onDeleted: () => search.applyFilters(
                    filters.copyWith(contentTypes: const <String>{}),
                  ),
                ),
              if (filters.hasBpmFilter)
                InputChip(
                  label: Text(
                    'BPM: ${filters.minBpm ?? SearchFilterOptions.bpmMinBound}–${filters.maxBpm ?? SearchFilterOptions.bpmMaxBound}',
                  ),
                  onPressed: onOpenFilters,
                  onDeleted: () =>
                      search.applyFilters(filters.copyWith(clearBpm: true)),
                ),
              if (filters.hasTuningFilter)
                InputChip(
                  label: Text('${filters.tuningHz} Hz'),
                  onPressed: onOpenFilters,
                  onDeleted: () =>
                      search.applyFilters(filters.copyWith(clearTuning: true)),
                ),
              if (filters.aiOnly)
                InputChip(
                  label: const Text('AI Only'),
                  onPressed: onOpenFilters,
                  onDeleted: () =>
                      search.applyFilters(filters.copyWith(aiOnly: false)),
                ),
              if (filters.losslessOnly)
                InputChip(
                  label: const Text('Hi-Res'),
                  onPressed: onOpenFilters,
                  onDeleted: () => search.applyFilters(
                    filters.copyWith(losslessOnly: false),
                  ),
                ),
              if (filters.instrumentalOnly)
                InputChip(
                  label: const Text('Instrumental'),
                  onPressed: onOpenFilters,
                  onDeleted: () => search.applyFilters(
                    filters.copyWith(instrumentalOnly: false),
                  ),
                ),
              for (final mood in filters.moods)
                InputChip(
                  label: Text(mood),
                  onPressed: onOpenFilters,
                  onDeleted: () {
                    final nextMoods = Set<String>.from(filters.moods)
                      ..remove(mood);
                    search.applyFilters(filters.copyWith(moods: nextMoods));
                  },
                ),
              if (filters.hasTimelineFilter)
                InputChip(
                  label: Text('Era: ${_timelineLabel(filters.timeline)}'),
                  onPressed: onOpenFilters,
                  onDeleted: () => search.applyFilters(
                    filters.copyWith(timeline: 'anytime'),
                  ),
                ),
              if (filters.sort != 'relevance')
                InputChip(
                  label: Text(
                    'Sort: ${filters.sort == 'popular' ? 'Most Popular' : 'Title A–Z'}',
                  ),
                  onPressed: onOpenFilters,
                  onDeleted: () =>
                      search.applyFilters(filters.copyWith(sort: 'relevance')),
                ),
              if (filters.hasGenreFilter)
                InputChip(
                  label: Text('Genre: ${filters.genre}'),
                  onPressed: onOpenFilters,
                  onDeleted: () =>
                      search.applyFilters(filters.copyWith(clearGenre: true)),
                ),
              ActionChip(
                label: const Text('Reset Filters'),
                onPressed: search.resetFilters,
              ),
            ],
          ),
        ],
        if (search.suggestions.isNotEmpty) ...[
          const SizedBox(height: AppDimensions.md),
          SearchSuggestions(
            suggestions: search.suggestions,
            onSelected: onSuggestionTap,
          ),
        ],
        const SizedBox(height: AppDimensions.md),
        if (search.isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppDimensions.lg),
            child: Center(
              child: CircularProgressIndicator(color: Color(0xFFA078FF)),
            ),
          )
        else if (search.failure != null)
          AppErrorWidget(
            message: search.failure!.message,
            onRetry: () => search.submitQuery(search.query, saveHistory: false),
          )
        else if (search.results.isEmpty)
          AppEmptyState(
            icon: Icons.search_off_rounded,
            title: emptyTitle,
            subtitle: 'Try a different keyword or adjust your active filters.',
            action:
                (search.selectedFilter != 'All' || filters.hasAdvancedFilters)
                ? ElevatedButton(
                    onPressed: search.resetFilters,
                    child: const Text('Reset Filters'),
                  )
                : null,
          )
        else
          Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      search.pagination.totalItems > 0
                          ? '${search.pagination.totalItems} results'
                          : '${search.results.length} results',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).pushNamed(
                      RouteNames.searchResults,
                      arguments: <String, Object?>{'provider': search},
                    ),
                    icon: const Icon(Icons.open_in_full_rounded, size: 15),
                    label: const Text('Full Results'),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.xs),
              for (var i = 0; i < search.results.length; i++) ...[
                if (i > 0) const SizedBox(height: AppDimensions.sm),
                SearchResultTile(
                  result: search.results[i],
                  onTap: () => onResultTap(search.results[i]),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

class _ExploreModeBody extends StatelessWidget {
  const _ExploreModeBody({
    required this.search,
    required this.onPromptTap,
    required this.onSeeAllArchetypes,
  });

  final SearchProvider search;
  final ValueChanged<String> onPromptTap;
  final VoidCallback onSeeAllArchetypes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final explore = search.explore;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. AI Prompt Generators
        Row(
          children: [
            const Icon(Icons.auto_awesome, size: 16, color: Color(0xFFD0BCFF)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'AI PROMPT GENERATORS',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              'Live Tags',
              style: theme.textTheme.labelSmall?.copyWith(
                color: const Color(0xFF958EA0),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < explore.promptGenerators.length; i++) ...[
                if (i > 0) const SizedBox(width: AppDimensions.sm),
                _PromptTagChip(
                  label: explore.promptGenerators[i],
                  index: i,
                  onTap: () => onPromptTap(explore.promptGenerators[i]),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppDimensions.lg),
        // 2. Recent Searches
        _RecentSearchesSection(
          items: search.recentSearches,
          onItemTap: (item) => onPromptTap(item.query),
          onRemove: search.removeRecentSearch,
          onClearAll: search.clearAllRecentSearches,
          onOpenHistory: () => Navigator.of(context).pushNamed(
            RouteNames.recentSearches,
            arguments: <String, Object?>{'provider': search},
          ),
        ),
        const SizedBox(height: AppDimensions.lg),
        // 3. AI Sound Radar (stacked interactive prompt rows per search_explore_2)
        _AiSoundRadarCard(
          prompts: explore.radarPrompts,
          onPromptTap: onPromptTap,
        ),
        const SizedBox(height: AppDimensions.lg),
        // 4. Sound Archetypes (asymmetric editorial grid per search_explore_2)
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sound Archetypes',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Neural clusters curated by prompt density',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: onSeeAllArchetypes,
              child: const Text('See All'),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.sm + 4),
        _SoundArchetypesEditorialGrid(
          archetypes: explore.archetypes,
          onArchetypeTap: (item) => onPromptTap(item.query),
        ),
      ],
    );
  }
}

class _PromptTagChip extends StatelessWidget {
  const _PromptTagChip({
    required this.label,
    required this.index,
    required this.onTap,
  });

  final String label;
  final int index;
  final VoidCallback onTap;

  static const List<IconData> _icons = <IconData>[
    Icons.auto_awesome,
    Icons.graphic_eq,
    Icons.water_drop_outlined,
    Icons.speed_rounded,
    Icons.coffee_outlined,
    Icons.nightlife_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isPrimary = index == 0;
    final bg = isPrimary
        ? const Color(0xFFA078FF)
        : (isDark ? const Color(0xFF292933) : AppColors.cardLight);
    final fg = isPrimary
        ? const Color(0xFF3C0091)
        : theme.colorScheme.onSurfaceVariant;
    final iconColor = isPrimary
        ? const Color(0xFF3C0091)
        : (index == 1
              ? const Color(0xFF4AE176)
              : (index == 2
                    ? const Color(0xFFADC6FF)
                    : const Color(0xFFD0BCFF)));

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_icons[index % _icons.length], size: 15, color: iconColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentSearchesSection extends StatelessWidget {
  const _RecentSearchesSection({
    required this.items,
    required this.onItemTap,
    required this.onRemove,
    required this.onClearAll,
    required this.onOpenHistory,
  });

  final List<RecentSearchItem> items;
  final ValueChanged<RecentSearchItem> onItemTap;
  final ValueChanged<RecentSearchItem> onRemove;
  final VoidCallback onClearAll;
  final VoidCallback onOpenHistory;

  static IconData _iconForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'artist':
      case 'artists':
        return Icons.person_outline_rounded;
      case 'track':
      case 'tracks':
        return Icons.music_note_rounded;
      case 'album':
      case 'albums':
        return Icons.album_outlined;
      case 'playlist':
      case 'playlists':
        return Icons.queue_music_rounded;
      default:
        return Icons.auto_awesome;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final rowBg = isDark
        ? const Color(0xFF1F1F28).withValues(alpha: 0.72)
        : AppColors.cardLight;
    final iconBox = isDark ? const Color(0xFF34343E) : AppColors.surfaceLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onOpenHistory,
                borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.history_rounded,
                        size: 18,
                        color: Color(0xFF958EA0),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Recent Searches',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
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
                          color: isDark
                              ? const Color(0xFF1F1F28)
                              : AppColors.cardLight,
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusFull,
                          ),
                        ),
                        child: Text(
                          '${items.length}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFF958EA0),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (items.isNotEmpty)
              TextButton(onPressed: onClearAll, child: const Text('Clear All')),
          ],
        ),
        const SizedBox(height: AppDimensions.xs + 2),
        if (items.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.md,
              vertical: AppDimensions.md,
            ),
            decoration: BoxDecoration(
              color: rowBg,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Your recent searches will appear here.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                Material(
                  color: rowBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  child: InkWell(
                    onTap: () => onItemTap(items[i]),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: iconBox,
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusSm,
                              ),
                            ),
                            child: Icon(
                              _iconForCategory(items[i].category),
                              size: 18,
                              color: const Color(0xFFD0BCFF),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  items[i].query,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'Category: ${items[i].category}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove search',
                            onPressed: () => onRemove(items[i]),
                            icon: const Icon(
                              Icons.close,
                              size: 18,
                              color: Color(0xFF958EA0),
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
      ],
    );
  }
}

class _AiSoundRadarCard extends StatelessWidget {
  const _AiSoundRadarCard({required this.prompts, required this.onPromptTap});

  final List<RadarPromptItem> prompts;
  final ValueChanged<String> onPromptTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final rowBg = isDark
        ? const Color(0xFF292933).withValues(alpha: 0.65)
        : AppColors.surfaceLight;

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: (isDark ? AppColors.border : AppColors.borderLight).withValues(
            alpha: 0.35,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AI Sound Radar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF003111).withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.sensors,
                      size: 12,
                      color: Color(0xFF4AE176),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Real-time',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFF4AE176),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Tap a curated sonic prompt to explore matching tracks:',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppDimensions.sm + 4),
          Column(
            children: [
              for (var i = 0; i < prompts.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _RadarPromptRow(
                  prompt: prompts[i],
                  rowBg: rowBg,
                  isPrimary: i == 0,
                  onTap: () => onPromptTap(prompts[i].query),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RadarPromptRow extends StatelessWidget {
  const _RadarPromptRow({
    required this.prompt,
    required this.rowBg,
    required this.isPrimary,
    required this.onTap,
  });

  final RadarPromptItem prompt;
  final Color rowBg;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accentColor = switch (prompt.accent) {
      'secondary' => const Color(0xFFADC6FF),
      'tertiary' => const Color(0xFF4AE176),
      _ => const Color(0xFFD0BCFF),
    };

    return Material(
      color: rowBg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              if (isPrimary)
                Icon(Icons.auto_awesome, size: 15, color: accentColor)
              else
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accentColor,
                  ),
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '"${prompt.query}"',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: isPrimary ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.equalizer_rounded,
                size: 16,
                color: accentColor.withValues(alpha: 0.85),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SoundArchetypesEditorialGrid extends StatelessWidget {
  const _SoundArchetypesEditorialGrid({
    required this.archetypes,
    required this.onArchetypeTap,
  });

  final List<SoundArchetypeItem> archetypes;
  final ValueChanged<SoundArchetypeItem> onArchetypeTap;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    var i = 0;

    while (i < archetypes.length) {
      final item = archetypes[i];
      if (item.layout == 'hero' || item.layout == 'wide') {
        rows.add(
          _EditorialFeatureArchetypeCard(
            item: item,
            index: i,
            isHero: item.layout == 'hero',
            onTap: () => onArchetypeTap(item),
          ),
        );
        i++;
      } else {
        final hasPartner =
            i + 1 < archetypes.length &&
            archetypes[i + 1].layout != 'hero' &&
            archetypes[i + 1].layout != 'wide';
        if (hasPartner) {
          final first = archetypes[i];
          final second = archetypes[i + 1];
          rows.add(
            Row(
              children: [
                Expanded(
                  child: _CompactArchetypeCard(
                    item: first,
                    index: i,
                    onTap: () => onArchetypeTap(first),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _CompactArchetypeCard(
                    item: second,
                    index: i + 1,
                    onTap: () => onArchetypeTap(second),
                  ),
                ),
              ],
            ),
          );
          i += 2;
        } else {
          rows.add(
            _EditorialFeatureArchetypeCard(
              item: item,
              index: i,
              isHero: false,
              onTap: () => onArchetypeTap(item),
            ),
          );
          i++;
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: 12),
          rows[r],
        ],
      ],
    );
  }
}

class _EditorialFeatureArchetypeCard extends StatelessWidget {
  const _EditorialFeatureArchetypeCard({
    required this.item,
    required this.index,
    required this.isHero,
    required this.onTap,
  });

  final SoundArchetypeItem item;
  final int index;
  final bool isHero;
  final VoidCallback onTap;

  static const List<List<Color>> _gradients = <List<Color>>[
    <Color>[Color(0xFF4C1D95), Color(0xFF1F1F28)],
    <Color>[Color(0xFF065F46), Color(0xFF1F1F28)],
    <Color>[Color(0xFF1D4ED8), Color(0xFF1F1F28)],
    <Color>[Color(0xFF78350F), Color(0xFF1F1F28)],
    <Color>[Color(0xFF581C87), Color(0xFF1F1F28)],
    <Color>[Color(0xFF3730A3), Color(0xFF1F1F28)],
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accentColor = switch (item.accent) {
      'secondary' => const Color(0xFFADC6FF),
      'tertiary' => const Color(0xFF4AE176),
      _ => const Color(0xFFD0BCFF),
    };

    return Material(
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: isHero ? 156 : 128,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _gradients[index % _gradients.length],
            ),
          ),
          padding: const EdgeInsets.all(AppDimensions.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D0D16).withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusFull,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 11,
                            color: accentColor,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              item.tag,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: accentColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.7,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF0D0D16).withValues(alpha: 0.55),
                    ),
                    child: Icon(
                      Icons.north_east_rounded,
                      size: 16,
                      color: accentColor,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: const Color(0xFFE5E1EE).withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactArchetypeCard extends StatelessWidget {
  const _CompactArchetypeCard({
    required this.item,
    required this.index,
    required this.onTap,
  });

  final SoundArchetypeItem item;
  final int index;
  final VoidCallback onTap;

  static const List<List<Color>> _gradients = <List<Color>>[
    <Color>[Color(0xFF4C1D95), Color(0xFF1F1F28)],
    <Color>[Color(0xFF065F46), Color(0xFF1F1F28)],
    <Color>[Color(0xFF1D4ED8), Color(0xFF1F1F28)],
    <Color>[Color(0xFF78350F), Color(0xFF1F1F28)],
    <Color>[Color(0xFF581C87), Color(0xFF1F1F28)],
    <Color>[Color(0xFF3730A3), Color(0xFF1F1F28)],
  ];

  static const List<IconData> _icons = <IconData>[
    Icons.bolt,
    Icons.spa_outlined,
    Icons.speed,
    Icons.piano_outlined,
    Icons.speaker_outlined,
    Icons.blur_on,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accentColor = switch (item.accent) {
      'secondary' => const Color(0xFFADC6FF),
      'tertiary' => const Color(0xFF4AE176),
      _ => const Color(0xFFD0BCFF),
    };

    return Material(
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 152,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _gradients[index % _gradients.length],
            ),
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      item.tag,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accentColor,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF0D0D16).withValues(alpha: 0.65),
                    ),
                    child: Icon(
                      _icons[index % _icons.length],
                      size: 15,
                      color: accentColor,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: const Color(0xFFE5E1EE).withValues(alpha: 0.8),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnlineSearchResultsSection extends StatelessWidget {
  const _OnlineSearchResultsSection({required this.onPlayTrack});

  final Future<void> Function(
    OnlineTrackModel track,
    List<OnlineTrackModel> allTracks,
  )
  onPlayTrack;

  @override
  Widget build(BuildContext context) {
    OnlineMusicProvider? provider;
    try {
      provider = Provider.of<OnlineMusicProvider>(context, listen: false);
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    if (provider.searchQuery.trim().isEmpty &&
        !provider.isSearching &&
        provider.searchResults.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Consumer<OnlineMusicProvider>(
      builder: (context, online, _) {
        if (online.searchQuery.trim().isEmpty &&
            !online.isSearching &&
            online.searchResults.isEmpty) {
          return const SizedBox.shrink();
        }
        final currentTrackId = context.select<PlayerProvider?, String?>(
          (p) => p?.state.currentTrack?.id,
        );

        final providerHeading = online.isPashtoDiscoveryMode
            ? 'Online Music • Pashto Discovery (Jamendo)'
            : switch (online.searchProvider) {
                'audius' => 'Online Music • Audius',
                'jamendo' => 'Online Music • Jamendo',
                _ => 'Online Music • Jamendo & Audius',
              };

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    providerHeading,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (online.searchResults.isNotEmpty)
                  Text(
                    '${online.searchResults.length} tracks',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            if (!online.isPashtoDiscoveryMode) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  for (final entry in const <(String, String)>[
                    ('all', 'All'),
                    ('jamendo', 'Jamendo'),
                    ('audius', 'Audius'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: online.searchProvider == entry.$1,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => online.setSearchProvider(entry.$1),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            if (online.isSearching)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFFA078FF)),
                ),
              )
            else if (online.searchFailure != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardSurface,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.cloud_off_rounded,
                      color: Color(0xFFD0BCFF),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        online.searchFailure!.message,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: () => online.search(online.searchQuery),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              )
            else if (online.searchResults.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardSurface,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                ),
                child: Text(
                  online.isPashtoDiscoveryMode
                      ? 'No suitable Pashto tracks were found in Jamendo for this query.'
                      : 'No online tracks matched "${online.searchQuery.trim()}".',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: online.searchResults.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final track = online.searchResults[index];
                  final isActive = currentTrackId == track.canonicalTrackId;
                  final subtitleParts = <String>[
                    track.artistName,
                    if (track.albumName != null && track.albumName!.isNotEmpty)
                      track.albumName!,
                    track.formattedDuration,
                    track.isAudius ? 'Audius' : 'Jamendo',
                    if (online.isPashtoDiscoveryMode)
                      track.isVerifiedPashto
                          ? 'Verified Pashto (ps)'
                          : 'Search match',
                  ];
                  return Material(
                    color: isActive
                        ? const Color(0xFFA078FF).withValues(alpha: 0.16)
                        : cardSurface,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                      ),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: AppNetworkImage(
                          imageUrl: track.albumImage,
                          width: 46,
                          height: 46,
                          fit: BoxFit.cover,
                        ),
                      ),
                      title: Text(
                        track.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isActive ? const Color(0xFFD0BCFF) : null,
                        ),
                      ),
                      subtitle: Text(
                        subtitleParts.join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: Icon(
                        isActive
                            ? Icons.graphic_eq_rounded
                            : Icons.play_circle_outline_rounded,
                        color: const Color(0xFFD0BCFF),
                      ),
                      onTap: () => onPlayTrack(track, online.searchResults),
                    ),
                  );
                },
              ),
              if (online.hasMoreSearch)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Center(
                    child: OutlinedButton(
                      onPressed: online.isLoadingMoreSearch
                          ? null
                          : online.loadMoreSearchResults,
                      child: Text(
                        online.isLoadingMoreSearch
                            ? 'Loading...'
                            : 'Load More Online Results',
                      ),
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}
