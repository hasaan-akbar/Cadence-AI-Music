import 'dart:math' as math;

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
      return _DiscographyLoadingSkeleton(isDark: isDark);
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
      return _DiscographyLoadingSkeleton(isDark: isDark);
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
          _DiscographyArtistHeader(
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
              child: _CatalogTimelineCard(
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
            _DiscographyFilterRibbon(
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
                        _LayoutToggleBtn(
                          tooltip: 'Grid layout',
                          icon: Icons.grid_view_rounded,
                          active: artistState.isDiscographyGridView,
                          onTap: () => artistState.setDiscographyGridView(true),
                        ),
                        _LayoutToggleBtn(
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
            _YearGroupedReleasesFeed(
              releases: payload.releases,
              isGridView: artistState.isDiscographyGridView,
              isDark: isDark,
              highlightFirst: artistState.discographySort == 'latest',
              onOpenRelease: _openAlbumDetails,
              onToggleSave: (r) => _handleToggleSaveRelease(artistState, r),
            )
          else
            _FlatReleasesFeed(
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

class _DiscographyArtistHeader extends StatelessWidget {
  const _DiscographyArtistHeader({
    required this.payload,
    required this.isDark,
    required this.showSearchBar,
    required this.onToggleSearch,
  });

  final ArtistDiscographyPayload payload;
  final bool isDark;
  final bool showSearchBar;
  final VoidCallback onToggleSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final artist = payload.artist;
    final counts = payload.counts;
    final releaseWord = counts.all == 1 ? 'Release' : 'Releases';
    final trackWord = counts.totalTracks == 1 ? 'Track' : 'Tracks';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.md,
        AppDimensions.md,
        AppDimensions.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (artist.verified) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD0BCFF).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                  ),
                  child: Text(
                    'VERIFIED ARTIST',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFFD0BCFF),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  'CATALOG ARCHIVE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF4AE176),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              Material(
                color: showSearchBar
                    ? const Color(0xFFA078FF)
                    : (isDark ? const Color(0xFF1F1F28) : AppColors.cardLight),
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Search discography',
                  onPressed: onToggleSearch,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: showSearchBar
                        ? const Color(0xFF13121C)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  artist.name.isNotEmpty ? artist.name : 'Artist',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '/ Discography',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${counts.all} $releaseWord • ${counts.totalTracks} $trackWord',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogTimelineCard extends StatelessWidget {
  const _CatalogTimelineCard({
    required this.eras,
    required this.isChronological,
    required this.isDark,
    required this.onBrowseChronologically,
  });

  final List<DiscographyEraSummary> eras;
  final bool isChronological;
  final bool isDark;
  final VoidCallback onBrowseChronologically;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayedEras = eras.length <= 3
        ? eras
        : <DiscographyEraSummary>[
            eras.first,
            eras[eras.length ~/ 2],
            eras.last,
          ];

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF34343E).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF34343E)
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.timeline_rounded,
                  size: 18,
                  color: Color(0xFFD0BCFF),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Catalog Progression',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'RELEASE TIMELINE',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 10,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF34343E)
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: Text(
                  '${eras.length} Years',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 44,
            child: CustomPaint(painter: _EraTimelinePainter(eras: eras)),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < displayedEras.length; i++)
                Expanded(
                  child: Column(
                    crossAxisAlignment: i == 0
                        ? CrossAxisAlignment.start
                        : (i == displayedEras.length - 1
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.center),
                    children: [
                      Text(
                        '${displayedEras[i].year}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: i == 0
                              ? const Color(0xFFADC6FF)
                              : (i == displayedEras.length - 1
                                    ? const Color(0xFFD0BCFF)
                                    : const Color(0xFF4AE176)),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        displayedEras[i].primaryGenre,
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
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: isChronological ? null : onBrowseChronologically,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD0BCFF),
              foregroundColor: const Color(0xFF3C0091),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
            ),
            icon: const Icon(Icons.history_rounded, size: 18),
            label: Text(
              isChronological
                  ? 'Viewing Chronologically'
                  : 'Browse Chronologically',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: const Color(0xFF3C0091),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EraTimelinePainter extends CustomPainter {
  const _EraTimelinePainter({required this.eras});

  final List<DiscographyEraSummary> eras;

  @override
  void paint(Canvas canvas, Size size) {
    if (eras.isEmpty) return;
    final maxCount = eras
        .map((e) => e.releaseCount)
        .fold<int>(1, math.max)
        .toDouble();
    final points = <Offset>[];
    final stepX = eras.length == 1
        ? size.width / 2
        : (size.width - 16) / (eras.length - 1);

    for (var i = 0; i < eras.length; i++) {
      final x = eras.length == 1 ? size.width / 2 : 8 + stepX * i;
      final normalized = (eras[i].releaseCount / maxCount).clamp(0.15, 1.0);
      final y = size.height - 8 - normalized * (size.height - 16);
      points.add(Offset(x, y));
    }

    if (points.length >= 2) {
      final strokePath = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        final prev = points[i - 1];
        final curr = points[i];
        final midX = (prev.dx + curr.dx) / 2;
        strokePath.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
      }

      final fillPath = Path.from(strokePath)
        ..lineTo(points.last.dx, size.height)
        ..lineTo(points.first.dx, size.height)
        ..close();

      canvas.drawPath(
        fillPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              const Color(0xFFD0BCFF).withValues(alpha: 0.25),
              const Color(0xFFD0BCFF).withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );

      canvas.drawPath(
        strokePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..shader = const LinearGradient(
            colors: <Color>[
              Color(0xFFADC6FF),
              Color(0xFF4AE176),
              Color(0xFFD0BCFF),
            ],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );
    }

    for (var i = 0; i < points.length; i++) {
      final dotColor = i == 0
          ? const Color(0xFFADC6FF)
          : (i == points.length - 1
                ? const Color(0xFFD0BCFF)
                : const Color(0xFF4AE176));
      canvas.drawCircle(points[i], 4, Paint()..color = dotColor);
    }
  }

  @override
  bool shouldRepaint(covariant _EraTimelinePainter oldDelegate) =>
      oldDelegate.eras != eras;
}

class _DiscographyFilterRibbon extends StatelessWidget {
  const _DiscographyFilterRibbon({
    required this.counts,
    required this.activeFilter,
    required this.onSelectFilter,
  });

  final DiscographyCounts counts;
  final String activeFilter;
  final ValueChanged<String> onSelectFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final items = <({String id, String label, int count})>[
      (id: 'all', label: 'All', count: counts.all),
      (id: 'albums', label: 'Albums', count: counts.albums),
      (id: 'singles_eps', label: 'EPs & Singles', count: counts.singlesEps),
      if (counts.compilations > 0)
        (id: 'compilations', label: 'Compilations', count: counts.compilations),
    ];

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final item = items[index];
          final selected = activeFilter == item.id;
          return InkWell(
            onTap: () => onSelectFilter(item.id),
            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFFD0BCFF)
                    : (isDark ? const Color(0xFF292933) : AppColors.cardLight),
                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
              ),
              child: Center(
                child: Text(
                  '${item.label} (${item.count})',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected
                        ? const Color(0xFF3C0091)
                        : theme.colorScheme.onSurface,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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

class _YearGroupedReleasesFeed extends StatelessWidget {
  const _YearGroupedReleasesFeed({
    required this.releases,
    required this.isGridView,
    required this.isDark,
    required this.highlightFirst,
    required this.onOpenRelease,
    required this.onToggleSave,
  });

  final List<DiscographyReleaseItem> releases;
  final bool isGridView;
  final bool isDark;
  final bool highlightFirst;
  final ValueChanged<DiscographyReleaseItem> onOpenRelease;
  final ValueChanged<DiscographyReleaseItem> onToggleSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = <({int? year, List<DiscographyReleaseItem> items})>[];
    for (final release in releases) {
      if (groups.isEmpty || groups.last.year != release.album.releaseYear) {
        groups.add((
          year: release.album.releaseYear,
          items: <DiscographyReleaseItem>[release],
        ));
      } else {
        groups.last.items.add(release);
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var g = 0; g < groups.length; g++) ...[
            if (g > 0) const SizedBox(height: AppDimensions.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      groups[g].year != null ? '${groups[g].year}' : 'Releases',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (g == 0 && highlightFirst) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFFD0BCFF),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  '${groups[g].items.length} '
                  '${groups[g].items.length == 1 ? 'WORK' : 'WORKS'}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.sm),
            if (!isGridView)
              Column(
                children: [
                  for (var i = 0; i < groups[g].items.length; i++) ...[
                    _ReleaseListTile(
                      release: groups[g].items[i],
                      isDark: isDark,
                      onTap: () => onOpenRelease(groups[g].items[i]),
                      onToggleSave: () => onToggleSave(groups[g].items[i]),
                    ),
                    if (i < groups[g].items.length - 1)
                      const SizedBox(height: 8),
                  ],
                ],
              )
            else ...[
              if (g == 0 && highlightFirst && groups[g].items.isNotEmpty) ...[
                _FeaturedReleaseCard(
                  release: groups[g].items.first,
                  isDark: isDark,
                  onTap: () => onOpenRelease(groups[g].items.first),
                  onToggleSave: () => onToggleSave(groups[g].items.first),
                ),
                if (groups[g].items.length > 1) ...[
                  const SizedBox(height: 12),
                  _ReleaseGridSection(
                    releases: groups[g].items.sublist(1),
                    isDark: isDark,
                    onOpenRelease: onOpenRelease,
                    onToggleSave: onToggleSave,
                  ),
                ],
              ] else
                _ReleaseGridSection(
                  releases: groups[g].items,
                  isDark: isDark,
                  onOpenRelease: onOpenRelease,
                  onToggleSave: onToggleSave,
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _FlatReleasesFeed extends StatelessWidget {
  const _FlatReleasesFeed({
    required this.releases,
    required this.isGridView,
    required this.isDark,
    required this.onOpenRelease,
    required this.onToggleSave,
  });

  final List<DiscographyReleaseItem> releases;
  final bool isGridView;
  final bool isDark;
  final ValueChanged<DiscographyReleaseItem> onOpenRelease;
  final ValueChanged<DiscographyReleaseItem> onToggleSave;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: isGridView
          ? _ReleaseGridSection(
              releases: releases,
              isDark: isDark,
              onOpenRelease: onOpenRelease,
              onToggleSave: onToggleSave,
            )
          : Column(
              children: [
                for (var i = 0; i < releases.length; i++) ...[
                  _ReleaseListTile(
                    release: releases[i],
                    isDark: isDark,
                    onTap: () => onOpenRelease(releases[i]),
                    onToggleSave: () => onToggleSave(releases[i]),
                  ),
                  if (i < releases.length - 1) const SizedBox(height: 8),
                ],
              ],
            ),
    );
  }
}

class _ReleaseGridSection extends StatelessWidget {
  const _ReleaseGridSection({
    required this.releases,
    required this.isDark,
    required this.onOpenRelease,
    required this.onToggleSave,
  });

  final List<DiscographyReleaseItem> releases;
  final bool isDark;
  final ValueChanged<DiscographyReleaseItem> onOpenRelease;
  final ValueChanged<DiscographyReleaseItem> onToggleSave;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: releases.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.72,
      ),
      itemBuilder: (context, index) {
        final release = releases[index];
        return _ReleaseGridCard(
          release: release,
          isDark: isDark,
          onTap: () => onOpenRelease(release),
          onToggleSave: () => onToggleSave(release),
        );
      },
    );
  }
}

class _FeaturedReleaseCard extends StatelessWidget {
  const _FeaturedReleaseCard({
    required this.release,
    required this.isDark,
    required this.onTap,
    required this.onToggleSave,
  });

  final DiscographyReleaseItem release;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final album = release.album;
    final trackCount = release.resolvedTrackCount;
    final trackSummary = '$trackCount ${trackCount == 1 ? 'Track' : 'Tracks'}';

    return Material(
      color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 112,
                  height: 112,
                  child: _ReleaseCover(coverUrl: album.coverUrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFA078FF)
                                .withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusFull,
                            ),
                          ),
                          child: Text(
                            release.displayReleaseType,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFFD0BCFF),
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (album.releaseYear != null)
                          Text(
                            '${album.releaseYear}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      album.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      <String>[
                        trackSummary,
                        if (album.genres.isNotEmpty) album.genres.first,
                      ].join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        IconButton(
                          tooltip: release.isSaved
                              ? 'Remove from Saved Albums'
                              : 'Save album',
                          onPressed: onToggleSave,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: Icon(
                            release.isSaved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_add_outlined,
                            size: 20,
                            color: release.isSaved
                                ? const Color(0xFFD0BCFF)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: const BoxDecoration(
                            color: Color(0xFFD0BCFF),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            size: 20,
                            color: Color(0xFF3C0091),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReleaseGridCard extends StatelessWidget {
  const _ReleaseGridCard({
    required this.release,
    required this.isDark,
    required this.onTap,
    required this.onToggleSave,
  });

  final DiscographyReleaseItem release;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final album = release.album;
    final trackCount = release.resolvedTrackCount;
    final eyebrow = <String>[
      release.displayReleaseType,
      if (album.releaseYear != null) '${album.releaseYear}',
    ].join(' • ');

    return Material(
      color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: _ReleaseCover(coverUrl: album.coverUrl),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Material(
                        color: const Color(0xFF0D0D16).withValues(alpha: 0.72),
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: release.isSaved
                              ? 'Remove from Saved Albums'
                              : 'Save album',
                          onPressed: onToggleSave,
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          icon: Icon(
                            release.isSaved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_add_outlined,
                            size: 16,
                            color: release.isSaved
                                ? const Color(0xFFD0BCFF)
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                eyebrow,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: const Color(0xFFD0BCFF),
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 2),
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
                '$trackCount ${trackCount == 1 ? 'Track' : 'Tracks'}',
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
  }
}

class _ReleaseListTile extends StatelessWidget {
  const _ReleaseListTile({
    required this.release,
    required this.isDark,
    required this.onTap,
    required this.onToggleSave,
  });

  final DiscographyReleaseItem release;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final album = release.album;
    final trackCount = release.resolvedTrackCount;
    final eyebrow = <String>[
      release.displayReleaseType,
      if (album.releaseYear != null) '${album.releaseYear}',
    ].join(' • ');

    return Material(
      color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 58,
                  height: 58,
                  child: _ReleaseCover(coverUrl: album.coverUrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      eyebrow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFFD0BCFF),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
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
                      <String>[
                        '$trackCount ${trackCount == 1 ? 'Track' : 'Tracks'}',
                        if (album.genres.isNotEmpty) album.genres.first,
                      ].join(' • '),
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
                tooltip: release.isSaved
                    ? 'Remove from Saved Albums'
                    : 'Save album',
                onPressed: onToggleSave,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  release.isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_add_outlined,
                  size: 19,
                  color: release.isSaved
                      ? const Color(0xFFD0BCFF)
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReleaseCover extends StatelessWidget {
  const _ReleaseCover({this.coverUrl});

  final String? coverUrl;

  @override
  Widget build(BuildContext context) {
    const fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF4C1D95), Color(0xFF0E7490)],
        ),
      ),
      child: Center(
        child: Icon(Icons.album_rounded, size: 32, color: Color(0xFFE9DDFF)),
      ),
    );

    if (coverUrl == null || coverUrl!.isEmpty) return fallback;
    return Image.network(
      coverUrl!,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class _LayoutToggleBtn extends StatelessWidget {
  const _LayoutToggleBtn({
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
            color: active ? const Color(0xFF34343E) : Colors.transparent,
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

class _DiscographyLoadingSkeleton extends StatelessWidget {
  const _DiscographyLoadingSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    return ListView(
      padding: const EdgeInsets.all(AppDimensions.md),
      children: [
        Container(height: 14, width: 120, color: surface),
        const SizedBox(height: 10),
        Container(height: 28, width: 220, color: surface),
        const SizedBox(height: 18),
        Container(
          height: 140,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        const SizedBox(height: 18),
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
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }
}
