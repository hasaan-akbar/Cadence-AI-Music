import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../album/models/album_model.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/library_item_model.dart';
import '../providers/library_provider.dart';
import '../widgets/library_empty_state.dart';

/// Cadence AI Saved Albums screen (SRS FR-LIB-01, FR-ALB-01, BR-001, BR-002)
/// styled after Stitch `cadence_ai_main_library`, reusing [AlbumModel] and
/// [LibraryItemModel], and backed by `/api/v1/library/albums`.
class SavedAlbumsScreen extends StatefulWidget {
  const SavedAlbumsScreen({super.key, this.provider});

  /// Optional provider override for tests or route-level injection.
  final LibraryProvider? provider;

  @override
  State<SavedAlbumsScreen> createState() => _SavedAlbumsScreenState();
}

class _SavedAlbumsScreenState extends State<SavedAlbumsScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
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
      _searchController.text = provider.albumsSearchQuery;
      _showSearchBar = provider.albumsSearchQuery.isNotEmpty;
      if (!provider.hasLoadedAlbums && !provider.isLoadingAlbums) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadSavedAlbums();
          }
        });
      }
      return;
    }

    // Re-sync private saved albums whenever the active user changes or signs out.
    if (_hasObservedAuth && currentUserId != _lastObservedUserId) {
      _lastObservedUserId = currentUserId;
      final provider = _activeProvider!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (currentUserId == null || currentUserId.isEmpty) {
          _searchController.clear();
          provider.clearForSignOut();
        } else {
          provider.loadSavedAlbums();
        }
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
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

  void _openAlbumDetails(AlbumModel album) {
    Navigator.of(context)
        .pushNamed(RouteNames.albumDetails, arguments: album.id);
  }

  Future<void> _handleRemoveSavedAlbum(
    LibraryProvider library,
    AlbumModel album,
  ) async {
    final removed = await library.removeSavedAlbum(album.id);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (!removed) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            library.sessionExpired
                ? 'Your session expired. Please sign in again.'
                : 'Could not remove "${album.title}". Please try again.',
          ),
        ),
      );
      return;
    }

    messenger.showSnackBar(
      SnackBar(
        content: Text('Removed "${album.title}" from Saved Albums.'),
        action: SnackBarAction(
          label: 'Undo',
          textColor: const Color(0xFFD0BCFF),
          onPressed: () {
            library.saveAlbum(album.id);
          },
        ),
      ),
    );
  }

  void _showAlbumOptionsSheet(LibraryProvider library, SavedAlbumEntry entry) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final album = entry.album;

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
                        album.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        album.artistName.isNotEmpty
                            ? album.artistName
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
                const SizedBox(height: AppDimensions.sm),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.album_outlined,
                    color: Color(0xFFD0BCFF),
                  ),
                  title: const Text('Open Album Details'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openAlbumDetails(album);
                  },
                ),
                if (album.artistId.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.person_outline_rounded),
                    title: const Text('View Artist'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      Navigator.of(context).pushNamed(
                        RouteNames.artistProfile,
                        arguments: album.artistId,
                      );
                    },
                  ),
                ListTile(
                  leading: Icon(
                    Icons.bookmark_remove_outlined,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    'Remove from Saved Albums',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _handleRemoveSavedAlbum(library, album);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSortSheet(LibraryProvider library) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const options = <({String id, String label, IconData icon})>[
      (id: 'recent', label: 'Recently Saved', icon: Icons.schedule_rounded),
      (
        id: 'alphabetical',
        label: 'Title (A–Z)',
        icon: Icons.sort_by_alpha_rounded,
      ),
      (id: 'artist', label: 'Artist (A–Z)', icon: Icons.person_outline_rounded),
      (
        id: 'release_year',
        label: 'Release Year (Newest)',
        icon: Icons.calendar_today_outlined,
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
                    'Sort Saved Albums',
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
                      color: library.albumsSort == opt.id
                          ? const Color(0xFFD0BCFF)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    title: Text(
                      opt.label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: library.albumsSort == opt.id
                            ? const Color(0xFFD0BCFF)
                            : theme.colorScheme.onSurface,
                        fontWeight: library.albumsSort == opt.id
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    trailing: library.albumsSort == opt.id
                        ? const Icon(
                            Icons.check_rounded,
                            color: Color(0xFFD0BCFF),
                          )
                        : null,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      library.selectAlbumsSort(opt.id);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSaveAlbumSheet(LibraryProvider library) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark
          ? const Color(0xFF1B1B24)
          : theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppDimensions.radiusLg),
        ),
      ),
      builder: (sheetContext) {
        return _SaveCatalogAlbumSheet(
          library: library,
          onBrowseCatalog: () {
            Navigator.of(sheetContext).pop();
            Navigator.of(context).pushNamed(RouteNames.search);
          },
        );
      },
    );
  }

  static String _sortLabel(String sortId) {
    switch (sortId) {
      case 'alphabetical':
        return 'Title (A–Z)';
      case 'artist':
        return 'Artist (A–Z)';
      case 'release_year':
        return 'Release Year';
      default:
        return 'Recently Saved';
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
    final player = _maybeWatch<PlayerProvider>(context);
    final activeTrack = player?.state.currentTrack;

    return ChangeNotifierProvider<LibraryProvider>.value(
      value: provider,
      child: Scaffold(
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
                    Icons.album_rounded,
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
                'LIBRARY',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: const Color(0xFFD0BCFF),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.6,
                ),
              ),
              Text(
                'Saved Albums',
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
            if (!provider.requiresAuth)
              IconButton(
                tooltip: 'Save album',
                onPressed: () => _showSaveAlbumSheet(provider),
                icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
              ),
            IconButton(
              tooltip: 'Search saved albums',
              onPressed: () {
                setState(() => _showSearchBar = !_showSearchBar);
                if (_showSearchBar) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _searchFocusNode.requestFocus();
                  });
                } else if (_searchController.text.isNotEmpty) {
                  _searchController.clear();
                  provider.setAlbumsSearchQuery('');
                }
              },
              icon: const Icon(Icons.search_rounded, size: 22),
            ),
            PopupMenuButton<String>(
              tooltip: 'More options',
              icon: const Icon(Icons.more_vert_rounded, size: 22),
              onSelected: (value) {
                switch (value) {
                  case 'refresh':
                    provider.loadSavedAlbums();
                  case 'library':
                    Navigator.of(context).pushNamed(RouteNames.library);
                  case 'explore':
                    Navigator.of(context).pushNamed(RouteNames.search);
                }
              },
              itemBuilder: (_) => const <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'refresh',
                  child: Text('Refresh Saved Albums'),
                ),
                PopupMenuItem<String>(
                  value: 'library',
                  child: Text('Open Main Library'),
                ),
                PopupMenuItem<String>(
                  value: 'explore',
                  child: Text('Explore Catalog'),
                ),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: Consumer<LibraryProvider>(
            builder: (context, library, _) {
              final payload = library.savedAlbumsPayload;
              final entries = payload.albums;

              if (library.requiresAuth) {
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppDimensions.lg),
                    child: LibraryEmptyState(
                      icon: Icons.lock_outline_rounded,
                      title: 'Sign in to view Saved Albums',
                      subtitle:
                          'Your saved albums are stored privately in your '
                          'Cadence AI library and stay synced across devices.',
                      primaryLabel: 'Sign In',
                      onPrimaryAction: () =>
                          Navigator.of(context).pushNamed(RouteNames.signIn),
                      secondaryLabel: 'Explore Catalog',
                      onSecondaryAction: () =>
                          Navigator.of(context).pushNamed(RouteNames.search),
                    ),
                  ),
                );
              }

              if (library.isLoadingAlbums && !library.hasLoadedAlbums) {
                return _SavedAlbumsLoadingSkeleton(isDark: isDark);
              }

              if (library.albumsFailure != null && !library.hasLoadedAlbums) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppDimensions.md),
                    child: AppErrorWidget(
                      message: library.sessionExpired
                          ? 'Your session expired. Sign in again to access '
                                'your saved albums.'
                          : library.albumsFailure!.message,
                      onRetry: library.sessionExpired
                          ? () =>
                                Navigator.of(context)
                                    .pushNamed(RouteNames.signIn)
                          : () => library.loadSavedAlbums(),
                    ),
                  ),
                );
              }

              return RefreshIndicator(
                color: const Color(0xFFA078FF),
                onRefresh: () => library.loadSavedAlbums(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 112),
                  children: [
                    // 1. Editorial Vault Context Header
                    _SavedAlbumsHeader(
                      payload: payload,
                      isDark: isDark,
                      onSaveAlbum: () => _showSaveAlbumSheet(library),
                    ),

                    // Optional Inline Search Input
                    if (_showSearchBar)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppDimensions.md,
                          AppDimensions.xs,
                          AppDimensions.md,
                          AppDimensions.sm,
                        ),
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          textInputAction: TextInputAction.search,
                          onSubmitted: library.setAlbumsSearchQuery,
                          onChanged: (value) {
                            if (value.isEmpty &&
                                library.albumsSearchQuery.isNotEmpty) {
                              library.setAlbumsSearchQuery('');
                            }
                          },
                          decoration: InputDecoration(
                            hintText: 'Filter by album, artist, or year...',
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF0D0D16)
                                : theme.colorScheme.surfaceContainerHighest,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 20,
                            ),
                            suffixIcon:
                                (_searchController.text.isNotEmpty ||
                                    library.albumsSearchQuery.isNotEmpty)
                                ? IconButton(
                                    tooltip: 'Clear album filter',
                                    onPressed: () {
                                      _searchController.clear();
                                      library.setAlbumsSearchQuery('');
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                  )
                                : null,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: const Color(0xFF34343E)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: const Color(0xFF34343E)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                        ),
                      ),

                    // 2. Genre Filter Chips Carousel (real catalog genres only)
                    if (!payload.isVaultEmpty &&
                        payload.availableGenres.isNotEmpty) ...[
                      _AlbumGenreChips(
                        payload: payload,
                        activeGenre: library.albumsGenre,
                        onSelectGenre: library.selectAlbumsGenre,
                      ),
                      const SizedBox(height: AppDimensions.sm),
                    ],

                    // Subtle Progress Indicator During Re-Queries
                    if (library.isLoadingAlbums && library.hasLoadedAlbums)
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                          vertical: 4,
                        ),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: Color(0xFFA078FF),
                        ),
                      ),

                    // 3. Empty States or Sort/View Controls + Album Collection
                    if (payload.isVaultEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppDimensions.lg),
                        child: LibraryEmptyState(
                          icon: Icons.album_outlined,
                          title: 'No Saved Albums Yet',
                          subtitle:
                              'Save albums from the catalog to keep full '
                              'releases ready in your personal vault.',
                          primaryLabel: 'Save Albums',
                          onPrimaryAction: () => _showSaveAlbumSheet(library),
                          secondaryLabel: 'Explore Catalog',
                          onSecondaryAction: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.search),
                        ),
                      )
                    else if (payload.isFilteredEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppDimensions.lg),
                        child: LibraryEmptyState(
                          icon: Icons.filter_list_off_rounded,
                          title: 'No Matching Saved Albums',
                          subtitle:
                              'No saved albums match your current genre or '
                              'search filter.',
                          primaryLabel: 'Clear Filters',
                          onPrimaryAction: () {
                            _searchController.clear();
                            library.loadSavedAlbums(
                              clearGenre: true,
                              query: '',
                            );
                          },
                        ),
                      )
                    else ...[
                      // Sort & Grid/List View Controls (matches cadence_ai_main_library)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppDimensions.md,
                          AppDimensions.xs,
                          AppDimensions.md,
                          AppDimensions.sm,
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
                                          _sortLabel(library.albumsSort),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                color:
                                                    theme.colorScheme.onSurface,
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
                                  _AlbumViewToggleButton(
                                    tooltip: 'Grid View',
                                    icon: Icons.grid_view_rounded,
                                    active: library.isAlbumsGridView,
                                    onTap: () =>
                                        library.setAlbumsGridView(true),
                                  ),
                                  _AlbumViewToggleButton(
                                    tooltip: 'List View',
                                    icon: Icons.view_list_rounded,
                                    active: !library.isAlbumsGridView,
                                    onTap: () =>
                                        library.setAlbumsGridView(false),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Album Grid or High-Density List
                      if (library.isAlbumsGridView)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.md,
                          ),
                          child: GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: entries.length,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  childAspectRatio: 0.72,
                                ),
                            itemBuilder: (context, index) {
                              final entry = entries[index];
                              return _SavedAlbumGridCard(
                                entry: entry,
                                onTap: () => _openAlbumDetails(entry.album),
                                onUnsave: () => _handleRemoveSavedAlbum(
                                  library,
                                  entry.album,
                                ),
                                onMoreTap: () =>
                                    _showAlbumOptionsSheet(library, entry),
                              );
                            },
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.md,
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < entries.length; i++) ...[
                                _SavedAlbumListTile(
                                  entry: entries[i],
                                  onTap: () =>
                                      _openAlbumDetails(entries[i].album),
                                  onUnsave: () => _handleRemoveSavedAlbum(
                                    library,
                                    entries[i].album,
                                  ),
                                  onMoreTap: () => _showAlbumOptionsSheet(
                                    library,
                                    entries[i],
                                  ),
                                ),
                                if (i < entries.length - 1)
                                  const SizedBox(height: 8),
                              ],
                            ],
                          ),
                        ),

                      const SizedBox(height: AppDimensions.lg),

                      // 4. Honest Account Sync Footer Card
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                        ),
                        child: _AlbumsSyncFooterCard(
                          totalAlbums: payload.totalCount,
                          totalTracks: payload.totalTracks,
                          onSaveAlbum: () => _showSaveAlbumSheet(library),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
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
                      Navigator.of(context).pushNamed(RouteNames.fullPlayer),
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
      ),
    );
  }
}

class _SavedAlbumsHeader extends StatelessWidget {
  const _SavedAlbumsHeader({
    required this.payload,
    required this.isDark,
    required this.onSaveAlbum,
  });

  final SavedAlbumsPayload payload;
  final bool isDark;
  final VoidCallback onSaveAlbum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final albumWord = payload.totalCount == 1 ? 'Album' : 'Albums';
    final trackWord = payload.totalTracks == 1 ? 'Track' : 'Tracks';
    final summaryLine = payload.totalTracks > 0
        ? '${payload.totalCount} $albumWord • ${payload.totalTracks} $trackWord'
        : '${payload.totalCount} $albumWord';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.md,
        AppDimensions.md,
        AppDimensions.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'YOUR PERSONAL FREQUENCIES',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF4AE176),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      summaryLine,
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
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Saved Albums',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: onSaveAlbum,
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? const Color(0xFF292933)
                      : AppColors.cardLight,
                  foregroundColor: theme.colorScheme.onSurface,
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                ),
                icon: const Icon(
                  Icons.add_rounded,
                  size: 18,
                  color: Color(0xFFD0BCFF),
                ),
                label: Text(
                  'Save Album',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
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

class _AlbumGenreChips extends StatelessWidget {
  const _AlbumGenreChips({
    required this.payload,
    required this.activeGenre,
    required this.onSelectGenre,
  });

  final SavedAlbumsPayload payload;
  final String? activeGenre;
  final ValueChanged<String?> onSelectGenre;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final chips = <({String label, bool selected, VoidCallback onTap})>[
      (
        label: 'All (${payload.totalCount})',
        selected: activeGenre == null,
        onTap: () => onSelectGenre(null),
      ),
      for (final genre in payload.availableGenres.take(8))
        (
          label: genre,
          selected: activeGenre == genre,
          onTap: () => onSelectGenre(genre),
        ),
    ];

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final chip = chips[index];
          return InkWell(
            onTap: chip.onTap,
            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: chip.selected
                    ? const Color(0xFFA078FF)
                    : (isDark ? const Color(0xFF1B1B24) : AppColors.cardLight),
                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                border: Border.all(
                  color: chip.selected
                      ? const Color(0xFFA078FF)
                      : const Color(0xFF34343E).withValues(alpha: 0.45),
                ),
              ),
              child: Center(
                child: Text(
                  chip.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: chip.selected
                        ? const Color(0xFF13121C)
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: chip.selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SavedAlbumGridCard extends StatelessWidget {
  const _SavedAlbumGridCard({
    required this.entry,
    required this.onTap,
    required this.onUnsave,
    required this.onMoreTap,
  });

  final SavedAlbumEntry entry;
  final VoidCallback onTap;
  final VoidCallback onUnsave;
  final VoidCallback onMoreTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final album = entry.album;
    final trackCount = entry.resolvedTrackCount;
    final trackSummary = trackCount > 0
        ? '$trackCount ${trackCount == 1 ? 'track' : 'tracks'}'
        : (entry.genres.isNotEmpty ? entry.genres.first : 'Album');

    return Material(
      color: isDark ? const Color(0xFF1F1F28) : AppColors.cardLight,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Square Cover Artwork + Release Year Badge + Unsave Action
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _AlbumArtwork(coverUrl: album.coverUrl),
                  if (album.releaseYear != null)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D0D16).withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${album.releaseYear}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFD0BCFF),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Material(
                      color: const Color(0xFF0D0D16).withValues(alpha: 0.72),
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Remove from Saved Albums',
                        onPressed: onUnsave,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        icon: const Icon(
                          Icons.bookmark_rounded,
                          size: 17,
                          color: Color(0xFFD0BCFF),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Album Title, Artist & Metadata
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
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
                          album.artistName.isNotEmpty
                              ? album.artistName
                              : 'Cadence Artist',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Color(0xFFADC6FF),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                trackSummary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: const Color(0xFFADC6FF),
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
                  IconButton(
                    tooltip: 'Album options',
                    onPressed: onMoreTap,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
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

class _SavedAlbumListTile extends StatelessWidget {
  const _SavedAlbumListTile({
    required this.entry,
    required this.onTap,
    required this.onUnsave,
    required this.onMoreTap,
  });

  final SavedAlbumEntry entry;
  final VoidCallback onTap;
  final VoidCallback onUnsave;
  final VoidCallback onMoreTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final album = entry.album;
    final trackCount = entry.resolvedTrackCount;
    final metaParts = <String>[
      if (album.artistName.isNotEmpty) album.artistName,
      if (album.releaseYear != null) '${album.releaseYear}',
      if (trackCount > 0) '$trackCount ${trackCount == 1 ? 'track' : 'tracks'}',
    ];

    return Material(
      color: isDark ? const Color(0xFF1B1B24) : AppColors.cardLight,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 50,
                  height: 50,
                  child: _AlbumArtwork(coverUrl: album.coverUrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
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
                      metaParts.isNotEmpty ? metaParts.join(' • ') : 'Album',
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
                tooltip: 'Remove from Saved Albums',
                onPressed: onUnsave,
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.bookmark_rounded,
                  size: 20,
                  color: Color(0xFFD0BCFF),
                ),
              ),
              IconButton(
                tooltip: 'Album options',
                onPressed: onMoreTap,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 19,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlbumArtwork extends StatelessWidget {
  const _AlbumArtwork({this.coverUrl});

  final String? coverUrl;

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
      child: const Center(
        child: Icon(Icons.album_rounded, color: Color(0xFFE9DDFF), size: 32),
      ),
    );

    if (coverUrl == null || coverUrl!.isEmpty) {
      return fallback;
    }

    return Image.network(
      coverUrl!,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class _AlbumViewToggleButton extends StatelessWidget {
  const _AlbumViewToggleButton({
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: active ? const Color(0xFF292933) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(
            icon,
            size: 18,
            color: active
                ? const Color(0xFFD0BCFF)
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _AlbumsSyncFooterCard extends StatelessWidget {
  const _AlbumsSyncFooterCard({
    required this.totalAlbums,
    required this.totalTracks,
    required this.onSaveAlbum,
  });

  final int totalAlbums;
  final int totalTracks;
  final VoidCallback onSaveAlbum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final albumWord = totalAlbums == 1 ? 'album' : 'albums';
    final detail = totalTracks > 0
        ? '$totalAlbums $albumWord ($totalTracks tracks) synced to your library'
        : '$totalAlbums $albumWord synced to your Cadence AI library';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B1B24) : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF34343E).withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFF4AE176).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.cloud_done_outlined,
              size: 20,
              color: Color(0xFF4AE176),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Account Vault Synced',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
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
          TextButton(onPressed: onSaveAlbum, child: const Text('Save Album')),
        ],
      ),
    );
  }
}

class _SaveCatalogAlbumSheet extends StatefulWidget {
  const _SaveCatalogAlbumSheet({
    required this.library,
    required this.onBrowseCatalog,
  });

  final LibraryProvider library;
  final VoidCallback onBrowseCatalog;

  @override
  State<_SaveCatalogAlbumSheet> createState() => _SaveCatalogAlbumSheetState();
}

class _SaveCatalogAlbumSheetState extends State<_SaveCatalogAlbumSheet> {
  final TextEditingController _queryController = TextEditingController();
  List<AlbumModel> _results = const <AlbumModel>[];
  bool _searching = false;
  bool _hasSearched = false;
  String? _error;

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String raw) async {
    final query = raw.trim();
    if (query.isEmpty) {
      setState(() {
        _results = const <AlbumModel>[];
        _hasSearched = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final matches = await widget.library.searchCatalogAlbums(query);
      if (!mounted) return;
      setState(() {
        _results = matches;
        _hasSearched = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to search albums right now.';
      });
    } finally {
      if (mounted) {
        setState(() => _searching = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppDimensions.md,
          AppDimensions.md,
          AppDimensions.md,
          AppDimensions.md + bottomInset,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Save Catalog Album',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: widget.onBrowseCatalog,
                  child: const Text('Browse Catalog'),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.sm),
            TextField(
              controller: _queryController,
              textInputAction: TextInputAction.search,
              onSubmitted: _runSearch,
              decoration: InputDecoration(
                hintText: 'Search catalog albums by title or artist...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  tooltip: 'Search albums',
                  onPressed: () => _runSearch(_queryController.text),
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ),
            ),
            const SizedBox(height: AppDimensions.md),
            if (_searching)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppDimensions.lg),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppDimensions.md),
                child: Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              )
            else if (_results.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final album = _results[index];
                    final alreadySaved = widget.library.isAlbumSaved(album.id);
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      leading: const Icon(
                        Icons.album_rounded,
                        color: Color(0xFFD0BCFF),
                      ),
                      title: Text(
                        album.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        <String>[
                          if (album.artistName.isNotEmpty) album.artistName,
                          if (album.releaseYear != null) '${album.releaseYear}',
                        ].join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: alreadySaved
                            ? 'Already in Saved Albums'
                            : 'Save to Library',
                        onPressed: alreadySaved
                            ? null
                            : () async {
                                final saved = await widget.library.saveAlbum(
                                  album.id,
                                );
                                if (mounted && saved) {
                                  setState(() {});
                                }
                              },
                        icon: Icon(
                          alreadySaved
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_add_outlined,
                          color: alreadySaved
                              ? const Color(0xFFD0BCFF)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  },
                ),
              )
            else if (_hasSearched)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppDimensions.md),
                child: Text(
                  'No albums found. Try another keyword or browse the full '
                  'catalog.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SavedAlbumsLoadingSkeleton extends StatelessWidget {
  const _SavedAlbumsLoadingSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    return ListView(
      padding: const EdgeInsets.all(AppDimensions.md),
      children: [
        Container(height: 14, width: 140, color: surface),
        const SizedBox(height: 10),
        Container(height: 28, width: 200, color: surface),
        const SizedBox(height: 20),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 4,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.72,
          ),
          itemBuilder: (_, _) => Container(
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
          ),
        ),
      ],
    );
  }
}
