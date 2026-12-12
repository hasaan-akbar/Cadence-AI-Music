import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../models/search_result_model.dart';
import '../providers/search_provider.dart';
import '../widgets/search_bar.dart';

/// Dedicated Recent Searches screen (SRS FR-SEARCH-02 & Screen 36) styled after
/// the Stitch `cadence_ai_search_explore_1` reference.
///
/// Retrieves authenticated user-owned search history from
/// `GET /api/v1/search/recent`, supports local category filtering, quick search
/// submission, individual deletion (`DELETE /api/v1/search/recent/:id`), and
/// bulk clear-all (`DELETE /api/v1/search/recent`).
class RecentSearchesScreen extends StatefulWidget {
  const RecentSearchesScreen({super.key, this.provider});

  final SearchProvider? provider;

  @override
  State<RecentSearchesScreen> createState() => _RecentSearchesScreenState();
}

class _RecentSearchesScreenState extends State<RecentSearchesScreen> {
  static const List<({String key, String label})> _categoryFilters =
      <({String key, String label})>[
        (key: 'all', label: 'All'),
        (key: 'track', label: 'Tracks'),
        (key: 'artist', label: 'Artists'),
        (key: 'album', label: 'Albums'),
        (key: 'playlist', label: 'Playlists'),
      ];

  final TextEditingController _controller = TextEditingController();
  SearchProvider? _ownedProvider;
  SearchProvider? _activeProvider;
  String _selectedCategory = 'all';
  String _filterText = '';
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final routeArgs = ModalRoute.of(context)?.settings.arguments;
    SearchProvider? argProvider;
    if (routeArgs is SearchProvider) {
      argProvider = routeArgs;
    } else if (routeArgs is Map<String, Object?> &&
        routeArgs['provider'] is SearchProvider) {
      argProvider = routeArgs['provider'] as SearchProvider;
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        provider.loadRecentSearches();
      }
    });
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

  List<RecentSearchItem> _filteredItems(List<RecentSearchItem> items) {
    final needle = _filterText.trim().toLowerCase();
    return items
        .where((item) {
          final matchesCategory =
              _selectedCategory == 'all' ||
              _normalizeCategory(item.category) == _selectedCategory;
          final matchesText =
              needle.isEmpty || item.query.toLowerCase().contains(needle);
          return matchesCategory && matchesText;
        })
        .toList(growable: false);
  }

  static String _normalizeCategory(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'track':
      case 'tracks':
        return 'track';
      case 'artist':
      case 'artists':
        return 'artist';
      case 'album':
      case 'albums':
        return 'album';
      case 'playlist':
      case 'playlists':
        return 'playlist';
      default:
        return 'all';
    }
  }

  static String _categoryLabel(String raw) {
    return switch (_normalizeCategory(raw)) {
      'track' => 'Track Search',
      'artist' => 'Artist Search',
      'album' => 'Album Search',
      'playlist' => 'Playlist Search',
      _ => 'Catalog Search',
    };
  }

  static String _formatTimestamp(DateTime? createdAt) {
    if (createdAt == null) return '';
    final diff = DateTime.now().toUtc().difference(createdAt.toUtc());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}';
  }

  static IconData _iconForCategory(String category) {
    return switch (_normalizeCategory(category)) {
      'artist' => Icons.person_outline_rounded,
      'track' => Icons.graphic_eq,
      'album' => Icons.album_outlined,
      'playlist' => Icons.queue_music_rounded,
      _ => Icons.history_rounded,
    };
  }

  static Color _iconColorForCategory(String category) {
    return switch (_normalizeCategory(category)) {
      'track' => const Color(0xFF4AE176),
      'artist' => const Color(0xFFD0BCFF),
      'album' => const Color(0xFFADC6FF),
      'playlist' => const Color(0xFFD0BCFF),
      _ => const Color(0xFFCBC3D7),
    };
  }

  Future<void> _executeSearchAndOpenResults(
    SearchProvider provider,
    String query,
  ) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    await provider.submitQuery(trimmed, saveHistory: true);
    if (!mounted) return;
    await Navigator.of(context).pushNamed(
      RouteNames.searchResults,
      arguments: <String, Object?>{'provider': provider},
    );
  }

  Future<void> _handleRemove(
    SearchProvider provider,
    RecentSearchItem item,
  ) async {
    final ok = await provider.removeRecentSearch(item);
    if (!mounted) return;
    if (!ok && provider.recentSearchesFailure != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(provider.recentSearchesFailure!.message)),
      );
    }
  }

  Future<void> _handleClearAll(SearchProvider provider) async {
    final ok = await provider.clearAllRecentSearches();
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cleared all recent searches.')),
      );
    } else if (provider.recentSearchesFailure != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(provider.recentSearchesFailure!.message)),
      );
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
    final rowBg = isDark
        ? const Color(0xFF1F1F28).withValues(alpha: 0.72)
        : AppColors.cardLight;
    final iconBox = isDark ? const Color(0xFF34343E) : AppColors.surfaceLight;

    return ChangeNotifierProvider<SearchProvider>.value(
      value: provider,
      child: Consumer<SearchProvider>(
        builder: (context, search, _) {
          final allRecents = search.recentSearches;
          final filtered = _filteredItems(allRecents);

          return Scaffold(
            backgroundColor: canvasColor,
            appBar: AppBar(
              backgroundColor: barColor,
              title: Row(
                children: [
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
                      horizontal: 8,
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
                      '${allRecents.length}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFF958EA0),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                if (allRecents.isNotEmpty)
                  TextButton(
                    onPressed: () => _handleClearAll(search),
                    child: const Text('Clear All'),
                  ),
              ],
            ),
            body: SafeArea(
              child: RefreshIndicator(
                color: const Color(0xFFA078FF),
                onRefresh: () => search.loadRecentSearches(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    AppDimensions.md,
                    AppDimensions.sm,
                    AppDimensions.md,
                    112,
                  ),
                  children: [
                    CadenceSearchBar(
                      controller: _controller,
                      hasText: _filterText.isNotEmpty,
                      onChanged: (value) => setState(() => _filterText = value),
                      onSubmitted: (value) =>
                          _executeSearchAndOpenResults(search, value),
                      onClear: () {
                        _controller.clear();
                        setState(() => _filterText = '');
                      },
                      onVoiceTap: _showVoiceNotice,
                    ),
                    if (allRecents.isNotEmpty) ...[
                      const SizedBox(height: AppDimensions.sm + 4),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (
                              var i = 0;
                              i < _categoryFilters.length;
                              i++
                            ) ...[
                              if (i > 0) const SizedBox(width: 8),
                              ChoiceChip(
                                label: Text(_categoryFilters[i].label),
                                selected:
                                    _selectedCategory ==
                                    _categoryFilters[i].key,
                                selectedColor: const Color(0xFFA078FF),
                                backgroundColor: isDark
                                    ? const Color(0xFF292933)
                                    : AppColors.surfaceLight,
                                labelStyle: theme.textTheme.labelMedium
                                    ?.copyWith(
                                      color:
                                          _selectedCategory ==
                                              _categoryFilters[i].key
                                          ? const Color(0xFF3C0091)
                                          : theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                onSelected: (_) => setState(
                                  () => _selectedCategory =
                                      _categoryFilters[i].key,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppDimensions.md),
                    if (search.isLoadingRecentSearches && allRecents.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 48),
                        child: Column(
                          children: [
                            const CircularProgressIndicator(
                              color: Color(0xFFA078FF),
                            ),
                            const SizedBox(height: AppDimensions.md),
                            Text(
                              'Loading recent searches...',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (search.recentSearchesFailure != null &&
                        allRecents.isEmpty)
                      AppErrorWidget(
                        message: search.recentSearchesFailure!.message,
                        onRetry: () => search.loadRecentSearches(),
                      )
                    else if (allRecents.isEmpty)
                      AppEmptyState(
                        icon: Icons.history_rounded,
                        title: 'No recent searches',
                        subtitle: 'Searches you run across tracks, artists, albums, and playlists will appear here.',
                        action: ElevatedButton(
                          onPressed: () {
                            if (Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            } else {
                              Navigator.of(context)
                                  .pushNamed(RouteNames.search);
                            }
                          },
                          child: const Text('Explore Catalog'),
                        ),
                      )
                    else if (filtered.isEmpty)
                      AppEmptyState(
                        icon: Icons.filter_list_off_rounded,
                        title: 'No matching history',
                        subtitle: 'No recent searches match the active category or filter text.',
                        action: ElevatedButton(
                          onPressed: () {
                            _controller.clear();
                            setState(() {
                              _filterText = '';
                              _selectedCategory = 'all';
                            });
                          },
                          child: const Text('Show All History'),
                        ),
                      )
                    else
                      Column(
                        children: [
                          for (var i = 0; i < filtered.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            _RecentSearchTile(
                              item: filtered[i],
                              rowBg: rowBg,
                              iconBox: iconBox,
                              icon: _iconForCategory(filtered[i].category),
                              iconColor: _iconColorForCategory(
                                filtered[i].category,
                              ),
                              subtitle: _buildSubtitle(filtered[i]),
                              onTap: () => _executeSearchAndOpenResults(
                                search,
                                filtered[i].query,
                              ),
                              onRemove: () =>
                                  _handleRemove(search, filtered[i]),
                            ),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static String _buildSubtitle(RecentSearchItem item) {
    final label = _categoryLabel(item.category);
    final ts = _formatTimestamp(item.createdAt);
    if (ts.isEmpty) return label;
    return '$label • $ts';
  }
}

class _RecentSearchTile extends StatelessWidget {
  const _RecentSearchTile({
    required this.item,
    required this.rowBg,
    required this.iconBox,
    required this.icon,
    required this.iconColor,
    required this.subtitle,
    required this.onTap,
    required this.onRemove,
  });

  final RecentSearchItem item;
  final Color rowBg;
  final Color iconBox;
  final IconData icon;
  final Color iconColor;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: rowBg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBox,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                ),
                child: Icon(icon, size: 19, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.query,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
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
              IconButton(
                tooltip: 'Remove search',
                onPressed: onRemove,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: Color(0xFF958EA0),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
