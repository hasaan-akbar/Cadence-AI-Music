import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../local_music/providers/local_music_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../models/library_item_model.dart';
import '../providers/library_provider.dart';
import '../widgets/library_empty_state.dart';
import '../widgets/library_tabs.dart';
import '../widgets/library_vault_widgets.dart';

/// Cadence AI Main Library & Personal Vault screen (SRS Screen 23,
/// FR-LIB-01..04, BR-001, BR-002) matching Stitch `cadence_ai_main_library`
/// and backed by `GET /api/v1/library`.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, this.provider});

  /// Optional provider override for tests or route-level injection.
  final LibraryProvider? provider;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  LibraryProvider? _ownedProvider;
  LibraryProvider? _activeProvider;
  String? _lastObservedUserId;
  bool _hasObservedAuth = false;
  bool _showSearchBar = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = _maybeWatch<AuthProvider>(context);
    final currentUserId = auth?.user?.id;

    if (_activeProvider == null) {
      final inherited = _maybeRead<LibraryProvider>(context);
      if (widget.provider != null) {
        _activeProvider = widget.provider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = LibraryProvider(readAccessToken: auth?.getAccessToken);
        _activeProvider = _ownedProvider;
      }
      _lastObservedUserId = currentUserId;
      _hasObservedAuth = auth != null;

      final provider = _activeProvider!;
      if (!provider.hasLoadedOnce && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadLibrary();
          }
        });
      }
      return;
    }

    // Re-sync private library whenever the signed-in user changes or signs out.
    if (_hasObservedAuth && currentUserId != _lastObservedUserId) {
      _lastObservedUserId = currentUserId;
      final provider = _activeProvider!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (currentUserId == null || currentUserId.isEmpty) {
          provider.clearForSignOut();
        } else {
          provider.loadLibrary();
        }
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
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

  Future<void> _playTrackItem(
    LibraryProvider library,
    LibraryItemModel item,
    List<LibraryItemModel> list,
  ) async {
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);
    final playable = list
        .where((e) => e.isPlayableTrack)
        .map((e) => e.toTrackModel())
        .toList(growable: false);
    final index = playable.indexWhere((t) => t.id == item.id);

    if (queue != null && playable.isNotEmpty) {
      queue.setQueue(playable, initialIndex: index >= 0 ? index : 0);
    }
    if (player != null) {
      await player.playTrack(item.toTrackModel());
    }
    library.recordTrackPlay(item.id);
  }

  void _openItem(
    LibraryProvider library,
    LibraryItemModel item,
    List<LibraryItemModel> contextList,
  ) {
    switch (item.category) {
      case 'playlist':
        Navigator.of(context)
            .pushNamed(RouteNames.playlistDetails, arguments: item.id);
        return;
      case 'album':
        Navigator.of(context)
            .pushNamed(RouteNames.albumDetails, arguments: item.id);
        return;
      case 'artist':
        Navigator.of(context)
            .pushNamed(RouteNames.artistProfile, arguments: item.id);
        return;
      default:
        _playTrackItem(library, item, contextList);
    }
  }

  void _addToQueue(LibraryItemModel item) {
    final queue = _maybeRead<QueueProvider>(context);
    queue?.addToQueue(item.toTrackModel());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added "${item.title}" to playing queue.')),
    );
  }

  Future<void> _openCreatePlaylist(LibraryProvider library) async {
    await Navigator.of(context).pushNamed(RouteNames.createPlaylist);
    if (mounted && !library.requiresAuth) {
      library.loadLibrary();
    }
  }

  void _showSortSheet(LibraryProvider library) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const options = <({String id, String label, IconData icon})>[
      (id: 'recent', label: 'Recently Added', icon: Icons.schedule_rounded),
      (
        id: 'alphabetical',
        label: 'Alphabetical (A–Z)',
        icon: Icons.sort_by_alpha_rounded,
      ),
      (
        id: 'most_tracks',
        label: 'Most Tracks / Plays',
        icon: Icons.bar_chart_rounded,
      ),
    ];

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
                  child: Text(
                    'Sort Library',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: AppDimensions.sm),
                for (final opt in options)
                  ListTile(
                    leading: Icon(
                      opt.icon,
                      color: library.selectedSort == opt.id
                          ? const Color(0xFFD0BCFF)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    title: Text(
                      opt.label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: library.selectedSort == opt.id
                            ? const Color(0xFFD0BCFF)
                            : theme.colorScheme.onSurface,
                        fontWeight: library.selectedSort == opt.id
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    trailing: library.selectedSort == opt.id
                        ? const Icon(
                            Icons.check_rounded,
                            color: Color(0xFFD0BCFF),
                          )
                        : null,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      library.selectSort(opt.id);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _sortLabel(String sortId) {
    switch (sortId) {
      case 'alphabetical':
        return 'Alphabetical (A–Z)';
      case 'most_tracks':
        return 'Most Tracks';
      default:
        return 'Recently Added';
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

    return ChangeNotifierProvider<LibraryProvider>.value(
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
                  Icons.library_music_rounded,
                  size: 18,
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
                      'Library',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFFD0BCFF),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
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
        body: SafeArea(
          child: Consumer<LibraryProvider>(
            builder: (context, library, _) {
              return RefreshIndicator(
                color: const Color(0xFFA078FF),
                onRefresh: () => library.loadLibrary(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 120),
                  children: [
                    // 1. Top Context & Vault Title
                    LibraryVaultHeader(
                      counts: library.counts,
                      isSignedIn:
                          !library.requiresAuth && !library.sessionExpired,
                      showSearchBar: _showSearchBar,
                      onToggleSearch: () {
                        setState(() => _showSearchBar = !_showSearchBar);
                        if (!_showSearchBar &&
                            _searchController.text.isNotEmpty) {
                          _searchController.clear();
                          library.setSearchQuery('');
                        }
                      },
                      onNewPlaylist: () => _openCreatePlaylist(library),
                    ),

                    // Optional Inline Search Within Library Input
                    if (_showSearchBar && !library.requiresAuth)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppDimensions.md,
                          AppDimensions.xs,
                          AppDimensions.md,
                          AppDimensions.sm,
                        ),
                        child: TextField(
                          controller: _searchController,
                          textInputAction: TextInputAction.search,
                          onSubmitted: library.setSearchQuery,
                          decoration: InputDecoration(
                            hintText: 'Filter playlists, songs, albums...',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: IconButton(
                              tooltip: 'Clear library filter',
                              onPressed: () {
                                _searchController.clear();
                                library.setSearchQuery('');
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          ),
                        ),
                      ),

                    // 1b. On-Device Local Music Vault Quick Entry (available signed in or out)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppDimensions.md,
                        AppDimensions.xs,
                        AppDimensions.md,
                        AppDimensions.sm,
                      ),
                      child: LocalMusicEntryCard(
                        localCount:
                            _maybeWatch<LocalMusicProvider>(
                              context,
                            )?.totalCount ??
                            0,
                        isDark: isDark,
                        onOpenLocalMusic: () => Navigator.of(
                          context,
                        ).pushNamed(RouteNames.localMusic),
                      ),
                    ),

                    // 2. Auth Gate / Loading / Error / Empty / Full Library Vault
                    if (library.requiresAuth)
                      Padding(
                        padding: const EdgeInsets.all(AppDimensions.lg),
                        child: LibraryEmptyState(
                          icon: Icons.lock_outline_rounded,
                          title: 'Sign in to access your Library',
                          subtitle:
                              'Your liked tracks, personal playlists, saved '
                              'albums, and listening history are private to '
                              'your account.',
                          primaryLabel: 'Sign In',
                          onPrimaryAction: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.signIn),
                          secondaryLabel: 'Explore Catalog',
                          onSecondaryAction: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.search),
                        ),
                      )
                    else if (library.isLoading && !library.hasLoadedOnce)
                      LibraryLoadingSkeleton(isDark: isDark)
                    else if (library.failure != null && !library.hasLoadedOnce)
                      Padding(
                        padding: const EdgeInsets.all(AppDimensions.md),
                        child: AppErrorWidget(
                          message: library.sessionExpired
                              ? 'Your session expired. Sign in again to access '
                                    'your private library.'
                              : library.failure!.message,
                          onRetry: library.sessionExpired
                              ? () =>
                                    Navigator.of(context)
                                        .pushNamed(RouteNames.signIn)
                              : () => library.loadLibrary(),
                        ),
                      )
                    else ...[
                      // Filter Tabs Row
                      LibraryTabs(
                        selectedTab: library.selectedTab,
                        counts: library.counts,
                        onSelectTab: library.selectTab,
                      ),
                      const SizedBox(height: AppDimensions.sm),

                      if (library.overview.isCompletelyEmpty &&
                          library.searchQuery.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(AppDimensions.lg),
                          child: LibraryEmptyState(
                            title: 'Your Library is Empty',
                            subtitle:
                                'Like songs, follow artists, save albums, or '
                                'create your first playlist to build your '
                                'personal vault.',
                            primaryLabel: 'Create Playlist',
                            onPrimaryAction: () => _openCreatePlaylist(library),
                            secondaryLabel: 'Explore Music',
                            onSecondaryAction: () =>
                                Navigator.of(context)
                                    .pushNamed(RouteNames.search),
                          ),
                        )
                      else ...[
                        // Pinned Quick Access Hub Cards (All tab)
                        if (library.selectedTab == 'all' &&
                            library.searchQuery.isEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimensions.md,
                            ),
                            child: PinnedVaultHubGrid(
                              likedCount: library.counts.likedTracks,
                              downloadsCount: library.counts.downloads,
                              onOpenLiked: () =>
                                  Navigator.of(context)
                                      .pushNamed(RouteNames.likedSongs),
                              onOpenDownloads: () =>
                                  Navigator.of(context)
                                      .pushNamed(RouteNames.downloads),
                            ),
                          ),
                          const SizedBox(height: AppDimensions.md),

                          // Personal Listening Archive Bento Highlight
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimensions.md,
                            ),
                            child: PersonalArchiveBentoCard(
                              counts: library.counts,
                              onReviewInsights: () =>
                                  Navigator.of(context)
                                      .pushNamed(RouteNames.listeningInsights),
                            ),
                          ),
                          const SizedBox(height: AppDimensions.lg),

                          // Followed Artists Carousel (Resonant Artists)
                          if (library.followedArtists.isNotEmpty) ...[
                            FollowedArtistsCarousel(
                              artists: library.followedArtists,
                              onViewAll: () => library.selectTab('artists'),
                              onArtistTap: (artist) => Navigator.of(context)
                                  .pushNamed(
                                    RouteNames.artistProfile,
                                    arguments: artist.id,
                                  ),
                            ),
                            const SizedBox(height: AppDimensions.lg),
                          ],
                        ],

                        // Sort & Grid/List View Controls
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.md,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: InkWell(
                                  onTap: () => _showSortSheet(library),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                      horizontal: 4,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.sort_rounded,
                                          size: 18,
                                          color: Color(0xFFD0BCFF),
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            _sortLabel(library.selectedSort),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurface,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        const Icon(
                                          Icons.arrow_drop_down_rounded,
                                          size: 18,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF1B1B24)
                                      : AppColors.cardLight,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    LibraryViewToggleButton(
                                      tooltip: 'Grid View',
                                      icon: Icons.grid_view_rounded,
                                      active: library.isGridView,
                                      onTap: () => library.setGridView(true),
                                    ),
                                    LibraryViewToggleButton(
                                      tooltip: 'List View',
                                      icon: Icons.view_list_rounded,
                                      active: !library.isGridView,
                                      onTap: () => library.setGridView(false),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppDimensions.sm),

                        // Dynamic Filtered Content (Grid or List)
                        LibraryCollectionView(
                          library: library,
                          onOpenItem: (item, list) =>
                              _openItem(library, item, list),
                          onPlayAll: (tracks) {
                            if (tracks.isEmpty) return;
                            _playTrackItem(library, tracks.first, tracks);
                          },
                          onToggleLike: (item) =>
                              library.toggleTrackLike(item.id),
                          onQueueItem: _addToQueue,
                          onRemoveItem: (item) {
                            if (item.category == 'album') {
                              library.toggleSavedAlbum(item.id);
                            } else if (item.category == 'artist') {
                              library.toggleFollowedArtist(item.id);
                            }
                          },
                          onOpenDownloads: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.downloads),
                          onResetFilter: () {
                            _searchController.clear();
                            library.loadLibrary(tab: 'all', query: '');
                          },
                        ),

                        // Cloud Library Sync Summary Bar (Honest record counts,
                        // never fake device GB totals per SRS §8.1)
                        const SizedBox(height: AppDimensions.lg),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.md,
                          ),
                          child: LibrarySyncSummaryCard(
                            counts: library.counts,
                          ),
                        ),
                      ],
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
