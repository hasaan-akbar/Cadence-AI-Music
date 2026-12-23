import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/artist_model.dart';
import '../providers/artist_provider.dart';
import '../widgets/artist_discography_widgets.dart';

/// Cadence AI Artist Discography screen (SRS FR-ART-01, FR-ALB-01, BR-001,
/// BR-002) matching Stitch `cadence_ai_discography` and backed by
/// `GET /api/v1/artists/<artistId>/discography`.
class ArtistDiscographyScreen extends StatefulWidget {
  const ArtistDiscographyScreen({super.key, this.artistId, this.provider});

  /// Optional artist ID override (otherwise read from route arguments).
  final String? artistId;

  /// Optional provider override for tests or route-level injection.
  final ArtistProvider? provider;

  @override
  State<ArtistDiscographyScreen> createState() =>
      _ArtistDiscographyScreenState();
}

class _ArtistDiscographyScreenState extends State<ArtistDiscographyScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  ArtistProvider? _ownedProvider;
  ArtistProvider? _activeProvider;
  String? _resolvedArtistId;
  String? _lastObservedUserId;
  bool _hasObservedAuth = false;
  bool _showSearchBar = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = _maybeWatch<AuthProvider>(context);
    final currentUserId = auth?.user?.id;
    final routeArtistId = _extractArtistId(context);

    if (_activeProvider == null) {
      final inherited = _maybeRead<ArtistProvider>(context);
      if (widget.provider != null) {
        _activeProvider = widget.provider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = ArtistProvider(readAccessToken: auth?.getAccessToken);
        _activeProvider = _ownedProvider;
      }
      _lastObservedUserId = currentUserId;
      _hasObservedAuth = auth != null;
      _resolvedArtistId = routeArtistId;

      final provider = _activeProvider!;
      _searchController.text = provider.discographyQuery;
      _showSearchBar = provider.discographyQuery.isNotEmpty;
      if (routeArtistId != null &&
          routeArtistId.isNotEmpty &&
          provider.loadedDiscographyArtistId != routeArtistId &&
          !provider.isLoadingDiscography) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadDiscography(routeArtistId);
          }
        });
      }
      return;
    }

    // Re-sync authenticated save states whenever user auth changes.
    if (_hasObservedAuth &&
        currentUserId != _lastObservedUserId &&
        _resolvedArtistId != null &&
        _resolvedArtistId!.isNotEmpty) {
      _lastObservedUserId = currentUserId;
      final provider = _activeProvider!;
      final id = _resolvedArtistId!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadDiscography(id);
        }
      });
    }
  }

  String? _extractArtistId(BuildContext context) {
    if (widget.artistId != null && widget.artistId!.trim().isNotEmpty) {
      return widget.artistId!.trim();
    }
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is String && args.trim().isNotEmpty) {
      return args.trim();
    }
    if (args is ArtistModel && args.id.trim().isNotEmpty) {
      return args.id.trim();
    }
    return null;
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

  void _openAlbumDetails(DiscographyReleaseItem release) {
    Navigator.of(context)
        .pushNamed(RouteNames.albumDetails, arguments: release.album.id);
  }

  Future<void> _handleToggleSaveRelease(
    ArtistProvider artistProvider,
    DiscographyReleaseItem release,
  ) async {
    final status = await artistProvider.toggleDiscographyAlbumSave(
      release.album.id,
    );
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    switch (status) {
      case ArtistActionStatus.added:
        _syncLibraryAlbums();
        messenger.showSnackBar(
          SnackBar(content: Text('Saved "${release.album.title}" to library.')),
        );
      case ArtistActionStatus.removed:
        _syncLibraryAlbums();
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Removed "${release.album.title}" from Saved Albums.',
            ),
          ),
        );
      case ArtistActionStatus.requiresAuth:
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Sign in to save releases to your library.'),
            action: SnackBarAction(
              label: 'Sign In',
              textColor: const Color(0xFFD0BCFF),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
            ),
          ),
        );
      case ArtistActionStatus.sessionExpired:
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Your session expired. Sign in again.'),
            action: SnackBarAction(
              label: 'Sign In',
              textColor: const Color(0xFFD0BCFF),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
            ),
          ),
        );
      case ArtistActionStatus.failed:
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not update saved release. Please try again.'),
          ),
        );
    }
  }

  void _syncLibraryAlbums() {
    final library = _maybeRead<LibraryProvider>(context);
    if (library == null) return;
    if (library.hasLoadedAlbums) {
      library.loadSavedAlbums();
    }
    if (library.hasLoadedOnce) {
      library.loadLibrary();
    }
  }

  Future<void> _shareDiscographySummary(
    ArtistDiscographyPayload payload,
  ) async {
    final summary =
        '${payload.artist.name} Discography (${payload.counts.all} releases) '
        'on Cadence AI';
    await Clipboard.setData(ClipboardData(text: summary));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Discography info copied to clipboard.')),
      );
  }

  void _showSortSheet(ArtistProvider artistProvider) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const options = <({String id, String label, IconData icon})>[
      (id: 'latest', label: 'Latest First', icon: Icons.south_rounded),
      (id: 'oldest', label: 'Oldest First', icon: Icons.north_rounded),
      (
        id: 'alphabetical',
        label: 'Title (A–Z)',
        icon: Icons.sort_by_alpha_rounded,
      ),
      (id: 'most_tracks', label: 'Most Tracks', icon: Icons.bar_chart_rounded),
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
                    'Sort Discography',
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
                      color: artistProvider.discographySort == opt.id
                          ? const Color(0xFFD0BCFF)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    title: Text(
                      opt.label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: artistProvider.discographySort == opt.id
                            ? const Color(0xFFD0BCFF)
                            : theme.colorScheme.onSurface,
                        fontWeight: artistProvider.discographySort == opt.id
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    trailing: artistProvider.discographySort == opt.id
                        ? const Icon(
                            Icons.check_rounded,
                            color: Color(0xFFD0BCFF),
                          )
                        : null,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      artistProvider.selectDiscographySort(opt.id);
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
      case 'oldest':
        return 'Oldest First';
      case 'alphabetical':
        return 'Title (A–Z)';
      case 'most_tracks':
        return 'Most Tracks';
      default:
        return 'Latest First';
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

    return ChangeNotifierProvider<ArtistProvider>.value(
      value: provider,
      child: Consumer<ArtistProvider>(
        builder: (context, artistState, _) {
          final payload = artistState.discography;

          return Scaffold(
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
                    'CADENCE STACK',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFFD0BCFF),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                    ),
                  ),
                  Text(
                    'Discography',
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
                if (payload != null)
                  IconButton(
                    tooltip: 'Share discography',
                    onPressed: () => _shareDiscographySummary(payload),
                    icon: const Icon(Icons.share_outlined, size: 21),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'More options',
                  icon: const Icon(Icons.more_vert_rounded, size: 22),
                  onSelected: (value) {
                    switch (value) {
                      case 'refresh':
                        if (_resolvedArtistId != null) {
                          artistState.loadDiscography(_resolvedArtistId!);
                        }
                      case 'artist':
                        if (payload != null) {
                          Navigator.of(context).pushNamed(
                            RouteNames.artistProfile,
                            arguments: payload.artist.id,
                          );
                        }
                      case 'saved_albums':
                        Navigator.of(context).pushNamed(RouteNames.savedAlbums);
                    }
                  },
                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                    const PopupMenuItem<String>(
                      value: 'refresh',
                      child: Text('Refresh Discography'),
                    ),
                    if (payload != null)
                      const PopupMenuItem<String>(
                        value: 'artist',
                        child: Text('View Artist Profile'),
                      ),
                    const PopupMenuItem<String>(
                      value: 'saved_albums',
                      child: Text('Open Saved Albums'),
                    ),
                  ],
                ),
              ],
            ),
            body: SafeArea(
              child: _buildBody(
                context: context,
                artistState: artistState,
                isDark: isDark,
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
                          Navigator.of(context)
                              .pushNamed(RouteNames.fullPlayer),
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
          );
        },
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required ArtistProvider artistState,
    required bool isDark,
  }) {
    if (_resolvedArtistId == null && artistState.discography == null) {
      return AppEmptyState(
        title: 'No Artist Selected',
        subtitle:
            'Open an artist profile to browse their complete albums, EPs, and '
            'singles.',
        icon: Icons.album_outlined,
        action: FilledButton(
          onPressed: () => Navigator.of(context).pushNamed(RouteNames.search),
          child: const Text('Explore Catalog'),
        ),
      );
    }

    if (artistState.isLoadingDiscography && artistState.discography == null) {
      return DiscographyLoadingSkeleton(isDark: isDark);
    }

    if (artistState.discographyNotFound) {
      return AppEmptyState(
        title: 'Artist Not Found',
        subtitle:
            'No discography could be loaded because this artist does not exist '
            'in the catalog.',
        icon: Icons.person_off_outlined,
        action: FilledButton(
          onPressed: () => Navigator.of(context).pushNamed(RouteNames.search),
          child: const Text('Explore Catalog'),
        ),
      );
    }

    if (artistState.discographyFailure != null &&
        artistState.discography == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.md),
          child: AppErrorWidget(
            message: artistState.sessionExpired
                ? 'Your session expired. Sign in again to view your saved '
                      'release states.'
                : artistState.discographyFailure!.message,
            onRetry: artistState.sessionExpired
                ? () => Navigator.of(context).pushNamed(RouteNames.signIn)
                : () {
                    if (_resolvedArtistId != null) {
                      artistState.loadDiscography(_resolvedArtistId!);
                    }
                  },
          ),
        ),
      );
    }

    final payload = artistState.discography;
    if (payload == null) {
      return DiscographyLoadingSkeleton(isDark: isDark);
    }

    final groupByYear =
        artistState.discographySort == 'latest' ||
        artistState.discographySort == 'oldest';

    return RefreshIndicator(
      color: const Color(0xFFA078FF),
      onRefresh: () async {
        final targetId = _resolvedArtistId ?? payload.artist.id;
        await artistState.loadDiscography(targetId);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 112),
        children: [
          // 1. Artist Discography Header Banner
          DiscographyArtistHeader(
            payload: payload,
            isDark: isDark,
            showSearchBar: _showSearchBar,
            onToggleSearch: () {
              setState(() => _showSearchBar = !_showSearchBar);
              if (_showSearchBar) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _searchFocusNode.requestFocus();
                });
              } else if (_searchController.text.isNotEmpty) {
                _searchController.clear();
                artistState.setDiscographySearchQuery('');
              }
            },
          ),

          // Optional Inline Search Input
          if (_showSearchBar)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.md,
                0,
                AppDimensions.md,
                AppDimensions.sm,
              ),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                textInputAction: TextInputAction.search,
                onSubmitted: artistState.setDiscographySearchQuery,
                onChanged: (value) {
                  if (value.isEmpty &&
                      artistState.discographyQuery.isNotEmpty) {
                    artistState.setDiscographySearchQuery('');
                  }
                },
                decoration: InputDecoration(
                  hintText: 'Filter releases by title, year, or genre...',
                  filled: true,
                  fillColor: isDark
                      ? const Color(0xFF0D0D16)
                      : Theme.of(context).colorScheme.surfaceContainerHighest,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon:
                      (_searchController.text.isNotEmpty ||
                          artistState.discographyQuery.isNotEmpty)
                      ? IconButton(
                          tooltip: 'Clear discography filter',
                          onPressed: () {
                            _searchController.clear();
                            artistState.setDiscographySearchQuery('');
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: const Color(0xFF34343E).withValues(alpha: 0.35),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: const Color(0xFF34343E).withValues(alpha: 0.35),
                    ),
                  ),
                ),
              ),
            ),

          // 2. Honest Multi-Year Catalog Timeline Card (when >= 2 distinct years)
          if (payload.eras.length >= 2) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.md,
                AppDimensions.xs,
                AppDimensions.md,
                AppDimensions.md,
              ),
              child: CatalogTimelineCard(
                eras: payload.eras,
                isChronological: artistState.discographySort == 'oldest',
                isDark: isDark,
                onBrowseChronologically: () =>
                    artistState.selectDiscographySort('oldest'),
              ),
            ),
          ],

          // 3. Category Filter Ribbon
          if (!payload.isCatalogEmpty) ...[
            DiscographyFilterRibbon(
              counts: payload.counts,
              activeFilter: artistState.discographyFilter,
              onSelectFilter: artistState.selectDiscographyFilter,
            ),
            const SizedBox(height: AppDimensions.sm),

            // 4. Sort & Grid/List Layout Controls
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: InkWell(
                      onTap: () => _showSortSheet(artistState),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1F1F28)
                              : AppColors.cardLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.sort_rounded,
                              size: 16,
                              color: Color(0xFFD0BCFF),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _sortLabel(artistState.discographySort),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(Icons.expand_more_rounded, size: 16),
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
                          ? const Color(0xFF1F1F28)
                          : AppColors.cardLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DiscographyLayoutToggleBtn(
                          tooltip: 'Grid layout',
                          icon: Icons.grid_view_rounded,
                          active: artistState.isDiscographyGridView,
                          onTap: () => artistState.setDiscographyGridView(true),
                        ),
                        DiscographyLayoutToggleBtn(
                          tooltip: 'List layout',
                          icon: Icons.view_agenda_outlined,
                          active: !artistState.isDiscographyGridView,
                          onTap: () =>
                              artistState.setDiscographyGridView(false),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppDimensions.sm),
          ],

          // Re-query Progress Bar
          if (artistState.isLoadingDiscography &&
              artistState.discography != null)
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

          // 5. Releases Feed or Empty States
          if (payload.isCatalogEmpty)
            const Padding(
              padding: EdgeInsets.all(AppDimensions.lg),
              child: AppEmptyState(
                title: 'No Releases Yet',
                subtitle:
                    'No albums, EPs, or singles are listed for this '
                    'artist in the catalog yet.',
                icon: Icons.album_outlined,
              ),
            )
          else if (payload.isFilteredEmpty)
            Padding(
              padding: const EdgeInsets.all(AppDimensions.lg),
              child: AppEmptyState(
                title: 'No Matching Releases',
                subtitle: 'Try another release category or clear your filter.',
                icon: Icons.filter_list_off_rounded,
                action: FilledButton(
                  onPressed: () {
                    _searchController.clear();
                    final id = _resolvedArtistId ?? payload.artist.id;
                    artistState.loadDiscography(
                      id,
                      type: 'all',
                      query: '',
                      page: 1,
                    );
                  },
                  child: const Text('Clear Filters'),
                ),
              ),
            )
          else if (groupByYear)
            YearGroupedReleasesFeed(
              releases: payload.releases,
              isGridView: artistState.isDiscographyGridView,
              isDark: isDark,
              highlightFirst: artistState.discographySort == 'latest',
              onOpenRelease: _openAlbumDetails,
              onToggleSave: (r) => _handleToggleSaveRelease(artistState, r),
            )
          else
            FlatReleasesFeed(
              releases: payload.releases,
              isGridView: artistState.isDiscographyGridView,
              isDark: isDark,
              onOpenRelease: _openAlbumDetails,
              onToggleSave: (r) => _handleToggleSaveRelease(artistState, r),
            ),

          // 6. Pagination Load More Trigger
          if (payload.pagination.hasMore) ...[
            const SizedBox(height: AppDimensions.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              child: OutlinedButton(
                onPressed: artistState.isLoadingMoreDiscography
                    ? null
                    : artistState.loadMoreDiscography,
                style: OutlinedButton.styleFrom(
                  backgroundColor: isDark
                      ? const Color(0xFF1B1B24)
                      : AppColors.cardLight,
                  side: BorderSide(
                    color: const Color(0xFF34343E).withValues(alpha: 0.5),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: artistState.isLoadingMoreDiscography
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        'Load More Releases (${payload.releases.length} of '
                        '${payload.pagination.totalItems})',
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
