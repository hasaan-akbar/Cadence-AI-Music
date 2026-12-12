import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/library_item_model.dart';
import '../providers/library_provider.dart';
import '../widgets/library_empty_state.dart';

/// Cadence AI Liked Songs screen (SRS Screen 21, FR-LIB-01, FR-LIB-02,
/// BR-001, BR-002) matching Stitch `cadence_ai_liked_songs` and backed by
/// `/api/v1/library/liked`.
class LikedSongsScreen extends StatefulWidget {
  const LikedSongsScreen({super.key, this.provider});

  /// Optional provider override for tests or route-level injection.
  final LibraryProvider? provider;

  @override
  State<LikedSongsScreen> createState() => _LikedSongsScreenState();
}

class _LikedSongsScreenState extends State<LikedSongsScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  LibraryProvider? _ownedProvider;
  LibraryProvider? _activeProvider;
  String? _lastObservedUserId;
  bool _hasObservedAuth = false;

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
      _searchController.text = provider.likedSearchQuery;
      if (!provider.hasLoadedLiked && !provider.isLoadingLiked) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadLikedSongs();
          }
        });
      }
      return;
    }

    // Re-sync private liked songs whenever the active user changes or signs out.
    if (_hasObservedAuth && currentUserId != _lastObservedUserId) {
      _lastObservedUserId = currentUserId;
      final provider = _activeProvider!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (currentUserId == null || currentUserId.isEmpty) {
          _searchController.clear();
          provider.clearForSignOut();
        } else {
          provider.loadLikedSongs();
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

  Future<void> _playTrackFromList(
    LibraryProvider library,
    LibraryItemModel item,
    List<LibraryItemModel> list,
  ) async {
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);
    final playable = list.map((e) => e.toTrackModel()).toList(growable: false);
    final index = playable.indexWhere((t) => t.id == item.id);

    if (queue != null && playable.isNotEmpty) {
      queue.setQueue(playable, initialIndex: index >= 0 ? index : 0);
    }
    if (player != null) {
      await player.playTrack(item.toTrackModel());
    }
    library.recordTrackPlay(item.id);
  }

  Future<void> _handleMasterPlayPause(
    LibraryProvider library,
    List<LibraryItemModel> tracks,
  ) async {
    if (tracks.isEmpty) return;
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);

    final activeId = player?.state.currentTrack?.id;
    final isPlayingFromList =
        player?.state.status.isActive == true &&
        activeId != null &&
        tracks.any((t) => t.id == activeId);

    if (isPlayingFromList && player != null) {
      await player.pause();
      return;
    }

    final models = tracks.map((e) => e.toTrackModel()).toList();
    if (library.isShuffleEnabled && models.length > 1) {
      models.shuffle(math.Random());
    }
    if (queue != null) {
      queue.setQueue(models, initialIndex: 0);
    }
    final first = models.first;
    if (player != null) {
      await player.playTrack(first);
    }
    library.recordTrackPlay(first.id);
  }

  Future<void> _handleRemoveLikedTrack(
    LibraryProvider library,
    LibraryItemModel track,
  ) async {
    final removed = await library.removeLikedTrack(track.id);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (!removed) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            library.sessionExpired
                ? 'Your session expired. Please sign in again.'
                : 'Could not remove "${track.title}". Please try again.',
          ),
        ),
      );
      return;
    }

    messenger.showSnackBar(
      SnackBar(
        content: Text('Removed "${track.title}" from Liked Songs.'),
        action: SnackBarAction(
          label: 'Undo',
          textColor: const Color(0xFFD0BCFF),
          onPressed: () {
            library.addLikedTrack(track.id);
          },
        ),
      ),
    );
  }

  void _addToQueue(LibraryItemModel item) {
    final queue = _maybeRead<QueueProvider>(context);
    queue?.addToQueue(item.toTrackModel());
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Added "${item.title}" to playing queue.')),
      );
  }

  void _showTrackOptionsSheet(
    LibraryProvider library,
    LibraryItemModel track,
    List<LibraryItemModel> currentList,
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
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        track.displayArtist.isNotEmpty
                            ? track.displayArtist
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
                    Icons.play_arrow_rounded,
                    color: Color(0xFFD0BCFF),
                  ),
                  title: const Text('Play Now'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _playTrackFromList(library, track, currentList);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.queue_music_rounded),
                  title: const Text('Add to Playing Queue'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _addToQueue(track);
                  },
                ),
                if (track.artistId.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.person_outline_rounded),
                    title: const Text('View Artist'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      Navigator.of(context).pushNamed(
                        RouteNames.artistProfile,
                        arguments: track.artistId,
                      );
                    },
                  ),
                if (track.albumId != null && track.albumId!.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.album_outlined),
                    title: const Text('View Album'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      Navigator.of(context).pushNamed(
                        RouteNames.albumDetails,
                        arguments: track.albumId,
                      );
                    },
                  ),
                ListTile(
                  leading: Icon(
                    Icons.heart_broken_outlined,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    'Remove from Liked Songs',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _handleRemoveLikedTrack(library, track);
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
      (id: 'recent', label: 'Recently Liked', icon: Icons.schedule_rounded),
      (
        id: 'alphabetical',
        label: 'Title (A–Z)',
        icon: Icons.sort_by_alpha_rounded,
      ),
      (id: 'artist', label: 'Artist (A–Z)', icon: Icons.person_outline_rounded),
      (id: 'duration', label: 'Duration (Longest)', icon: Icons.timer_outlined),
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
                    'Sort Liked Songs',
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
                      color: library.likedSort == opt.id
                          ? const Color(0xFFD0BCFF)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    title: Text(
                      opt.label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: library.likedSort == opt.id
                            ? const Color(0xFFD0BCFF)
                            : theme.colorScheme.onSurface,
                        fontWeight: library.likedSort == opt.id
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    trailing: library.likedSort == opt.id
                        ? const Icon(
                            Icons.check_rounded,
                            color: Color(0xFFD0BCFF),
                          )
                        : null,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      library.selectLikedSort(opt.id);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddSongsSheet(LibraryProvider library) {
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
        return _AddLikedSongSheet(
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
        return 'A–Z';
      case 'artist':
        return 'Artist';
      case 'duration':
        return 'Duration';
      default:
        return 'Recent';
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
    final isPlayerActive = player?.state.status.isActive == true;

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
                    Icons.favorite_rounded,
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
                'Liked Songs',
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
                tooltip: 'Add songs',
                onPressed: () => _showAddSongsSheet(provider),
                icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
              ),
            IconButton(
              tooltip: 'Filter liked songs',
              onPressed: () => _searchFocusNode.requestFocus(),
              icon: const Icon(Icons.search_rounded, size: 22),
            ),
            PopupMenuButton<String>(
              tooltip: 'More options',
              icon: const Icon(Icons.more_vert_rounded, size: 22),
              onSelected: (value) {
                switch (value) {
                  case 'refresh':
                    provider.loadLikedSongs();
                  case 'library':
                    Navigator.of(context).pushNamed(RouteNames.library);
                  case 'explore':
                    Navigator.of(context).pushNamed(RouteNames.search);
                }
              },
              itemBuilder: (_) => const <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'refresh',
                  child: Text('Refresh Liked Songs'),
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
              final payload = library.likedSongsPayload;
              final tracks = payload.tracks;
              final isPlayingCurrentList =
                  isPlayerActive &&
                  activeTrack != null &&
                  tracks.any((t) => t.id == activeTrack.id);

              if (library.requiresAuth) {
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppDimensions.lg),
                    child: LibraryEmptyState(
                      icon: Icons.lock_outline_rounded,
                      title: 'Sign in to view Liked Songs',
                      subtitle:
                          'Your liked tracks are saved privately to your '
                          'Cadence AI account and sync across your library.',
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

              if (library.isLoadingLiked && !library.hasLoadedLiked) {
                return _LikedSongsLoadingSkeleton(isDark: isDark);
              }

              if (library.likedFailure != null && !library.hasLoadedLiked) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppDimensions.md),
                    child: AppErrorWidget(
                      message: library.sessionExpired
                          ? 'Your session expired. Sign in again to access '
                                'your liked songs.'
                          : library.likedFailure!.message,
                      onRetry: library.sessionExpired
                          ? () =>
                                Navigator.of(context)
                                    .pushNamed(RouteNames.signIn)
                          : () => library.loadLikedSongs(),
                    ),
                  ),
                );
              }

              return RefreshIndicator(
                color: const Color(0xFFA078FF),
                onRefresh: () => library.loadLikedSongs(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 112),
                  children: [
                    // 1. Editorial Hero Header
                    _LikedHeroHeader(payload: payload, isDark: isDark),

                    // 2. Playback & Controls Bar + Inline Search
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppDimensions.md,
                        AppDimensions.md,
                        AppDimensions.md,
                        AppDimensions.sm,
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              // Master Play / Pause CTA (56x56)
                              Semantics(
                                button: true,
                                label: isPlayingCurrentList
                                    ? 'Pause liked songs'
                                    : 'Play liked songs',
                                child: Material(
                                  color: tracks.isEmpty
                                      ? const Color(0xFFA078FF)
                                            .withValues(alpha: 0.35)
                                      : const Color(0xFFA078FF),
                                  shape: const CircleBorder(),
                                  elevation: tracks.isEmpty ? 0 : 6,
                                  shadowColor: const Color(0xFFA078FF)
                                      .withValues(alpha: 0.4),
                                  child: InkWell(
                                    onTap: tracks.isEmpty
                                        ? null
                                        : () => _handleMasterPlayPause(
                                            library,
                                            tracks,
                                          ),
                                    customBorder: const CircleBorder(),
                                    child: SizedBox(
                                      width: 54,
                                      height: 54,
                                      child: Icon(
                                        isPlayingCurrentList
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        size: 32,
                                        color: const Color(0xFF13121C),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),

                              // Shuffle Toggle
                              Tooltip(
                                message: library.isShuffleEnabled
                                    ? 'Shuffle enabled'
                                    : 'Enable shuffle',
                                child: Material(
                                  color: isDark
                                      ? const Color(0xFF292933)
                                      : AppColors.cardLight,
                                  shape: CircleBorder(
                                    side: BorderSide(
                                      color: library.isShuffleEnabled
                                          ? const Color(0xFFD0BCFF)
                                          : Colors.transparent,
                                      width: 1.2,
                                    ),
                                  ),
                                  child: InkWell(
                                    onTap: library.toggleShuffle,
                                    customBorder: const CircleBorder(),
                                    child: SizedBox(
                                      width: 40,
                                      height: 40,
                                      child: Icon(
                                        Icons.shuffle_rounded,
                                        size: 20,
                                        color: library.isShuffleEnabled
                                            ? const Color(0xFFD0BCFF)
                                            : theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              Expanded(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    // Honest Account Sync Indicator
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? const Color(0xFF1B1B24)
                                              : AppColors.cardLight,
                                          borderRadius: BorderRadius.circular(
                                            AppDimensions.radiusFull,
                                          ),
                                          border: Border.all(
                                            color: const Color(0xFF34343E)
                                                .withValues(alpha: 0.4),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.cloud_done_outlined,
                                              size: 15,
                                              color: Color(0xFF4AE176),
                                            ),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: Text(
                                                'Synced',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // Sort Pill
                                    Flexible(
                                      child: InkWell(
                                        onTap: () => _showSortSheet(library),
                                        borderRadius: BorderRadius.circular(
                                          AppDimensions.radiusFull,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 11,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isDark
                                                ? const Color(0xFF1B1B24)
                                                : AppColors.cardLight,
                                            borderRadius: BorderRadius.circular(
                                              AppDimensions.radiusFull,
                                            ),
                                            border: Border.all(
                                              color: const Color(0xFF34343E)
                                                  .withValues(alpha: 0.4),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.sort_rounded,
                                                size: 16,
                                                color: Color(0xFFD0BCFF),
                                              ),
                                              const SizedBox(width: 5),
                                              Flexible(
                                                child: Text(
                                                  _sortLabel(library.likedSort),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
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
                          ),
                          const SizedBox(height: 14),

                          // Inline Search / Filter Input
                          TextField(
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            textInputAction: TextInputAction.search,
                            onSubmitted: library.setLikedSearchQuery,
                            onChanged: (value) {
                              if (value.isEmpty &&
                                  library.likedSearchQuery.isNotEmpty) {
                                library.setLikedSearchQuery('');
                              }
                            },
                            decoration: InputDecoration(
                              hintText: 'Filter by title, artist, or genre...',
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
                                      library.likedSearchQuery.isNotEmpty)
                                  ? IconButton(
                                      tooltip: 'Clear filter',
                                      onPressed: () {
                                        _searchController.clear();
                                        library.setLikedSearchQuery('');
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
                        ],
                      ),
                    ),

                    // 3. Dynamic Real Filter Chips Carousel
                    if (!payload.isVaultEmpty) ...[
                      _LikedFilterChips(
                        payload: payload,
                        activeFilter: library.likedFilter,
                        activeGenre: library.likedGenre,
                        onSelect: (filter, {String? genre}) =>
                            library.selectLikedFilter(filter, genre: genre),
                      ),
                      const SizedBox(height: AppDimensions.sm),
                    ],

                    // Subtle Progress Indicator During Re-Queries
                    if (library.isLoadingLiked && library.hasLoadedLiked)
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

                    // 4. Track List or Honest Empty State
                    if (payload.isVaultEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppDimensions.lg),
                        child: LibraryEmptyState(
                          icon: Icons.favorite_border_rounded,
                          title: 'No Liked Songs Yet',
                          subtitle:
                              'Tap the heart icon on any track across Cadence '
                              'AI or add songs directly from the catalog.',
                          primaryLabel: 'Add Songs',
                          onPrimaryAction: () => _showAddSongsSheet(library),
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
                          title: 'No Matching Liked Songs',
                          subtitle:
                              'No liked tracks match your current filter or '
                              'search query.',
                          primaryLabel: 'Clear Filters',
                          onPrimaryAction: () {
                            _searchController.clear();
                            library.loadLikedSongs(
                              filter: 'all',
                              clearGenre: true,
                              query: '',
                            );
                          },
                        ),
                      )
                    else ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < tracks.length; i++) ...[
                              _LikedTrackRow(
                                track: tracks[i],
                                isCurrentTrack: activeTrack?.id == tracks[i].id,
                                isPlaying:
                                    isPlayerActive &&
                                    activeTrack?.id == tracks[i].id,
                                onTap: () => _playTrackFromList(
                                  library,
                                  tracks[i],
                                  tracks,
                                ),
                                onUnlike: () =>
                                    _handleRemoveLikedTrack(library, tracks[i]),
                                onMoreTap: () => _showTrackOptionsSheet(
                                  library,
                                  tracks[i],
                                  tracks,
                                ),
                              ),
                              if (i < tracks.length - 1)
                                const SizedBox(height: 6),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppDimensions.lg),

                      // 5. Honest Vault Sync Footer Card
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                        ),
                        child: _VaultSyncFooterCard(
                          totalCount: payload.totalCount,
                          formattedDuration: payload.formattedTotalDuration,
                          onAddSongs: () => _showAddSongsSheet(library),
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

class _LikedHeroHeader extends StatelessWidget {
  const _LikedHeroHeader({required this.payload, required this.isDark});

  final LikedSongsPayload payload;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trackWord = payload.totalCount == 1 ? 'Track' : 'Tracks';
    final metadataParts = <String>[
      '${payload.totalCount} $trackWord',
      if (payload.formattedTotalDuration.isNotEmpty)
        payload.formattedTotalDuration,
    ];

    final insightText = _buildHonestInsightText(payload);

    return Container(
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0xFF231F35), Color(0xFF13121C)],
              )
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
                  theme.scaffoldBackgroundColor,
                ],
              ),
      ),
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
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Editorial Heart Emblem
              Container(
                width: 80,
                height: 80,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xFFA078FF),
                      Color(0xFFADC6FF),
                      Color(0xFF4AE176),
                    ],
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: const Color(0xFFA078FF).withValues(alpha: 0.25),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0D0D16)
                        : theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    size: 36,
                    color: Color(0xFFD0BCFF),
                  ),
                ),
              ),
              const SizedBox(width: 16),

              // Title & Real Aggregate Metadata
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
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
                        Flexible(
                          child: Text(
                            'PERSONAL VAULT',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFFD0BCFF),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Liked Songs',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      metadataParts.join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Honest Metadata Summary Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1B1B24) : AppColors.cardLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFF34343E).withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome,
                  size: 16,
                  color: Color(0xFFD0BCFF),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    insightText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _buildHonestInsightText(LikedSongsPayload payload) {
    if (payload.totalCount == 0) {
      return 'Save tracks you love to build your personal vault and sync '
          'them across your Cadence AI library.';
    }
    final segments = <String>[];
    if (payload.topGenres.isNotEmpty) {
      segments.add('Top genres: ${payload.topGenres.join(' & ')}');
    }
    if (payload.aiCount > 0) {
      final label = payload.aiCount == 1 ? 'AI synthesis' : 'AI syntheses';
      segments.add('${payload.aiCount} $label');
    }
    if (segments.isEmpty) {
      return 'Private collection synced with your Cadence AI library.';
    }
    return segments.join(' • ');
  }
}

class _LikedFilterChips extends StatelessWidget {
  const _LikedFilterChips({
    required this.payload,
    required this.activeFilter,
    required this.activeGenre,
    required this.onSelect,
  });

  final LikedSongsPayload payload;
  final String activeFilter;
  final String? activeGenre;
  final void Function(String filter, {String? genre}) onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final chips = <({String label, bool selected, VoidCallback onTap})>[
      (
        label: 'All (${payload.totalCount})',
        selected: activeFilter == 'all',
        onTap: () => onSelect('all'),
      ),
      if (payload.aiCount > 0)
        (
          label: 'AI Synthesized (${payload.aiCount})',
          selected: activeFilter == 'ai_synthesized',
          onTap: () => onSelect('ai_synthesized'),
        ),
      for (final genre in payload.availableGenres.take(8))
        (
          label: genre,
          selected: activeFilter == 'genre' && activeGenre == genre,
          onTap: () => onSelect('genre', genre: genre),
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
                    ? const Color(0xFFD0BCFF)
                    : (isDark ? const Color(0xFF1B1B24) : AppColors.cardLight),
                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                border: Border.all(
                  color: chip.selected
                      ? const Color(0xFFD0BCFF)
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

class _LikedTrackRow extends StatelessWidget {
  const _LikedTrackRow({
    required this.track,
    required this.isCurrentTrack,
    required this.isPlaying,
    required this.onTap,
    required this.onUnlike,
    required this.onMoreTap,
  });

  final LibraryItemModel track;
  final bool isCurrentTrack;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onUnlike;
  final VoidCallback onMoreTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final rowColor = isCurrentTrack
        ? (isDark
              ? const Color(0xFF292933)
              : theme.colorScheme.primaryContainer.withValues(alpha: 0.4))
        : (isDark ? const Color(0xFF1B1B24) : AppColors.cardLight);

    final subtitleParts = <String>[
      if (track.displayArtist.isNotEmpty) track.displayArtist,
      if (track.genres.isNotEmpty) track.genres.first,
    ];
    final badgeText = track.isAiSynthesized
        ? 'AI'
        : (track.bpm != null ? '${track.bpm} BPM' : null);

    return Material(
      color: rowColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isCurrentTrack
                  ? const Color(0xFFD0BCFF).withValues(alpha: 0.45)
                  : Colors.transparent,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              // Artwork Thumbnail (44x44)
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[Color(0xFF4C1D95), Color(0xFF0E7490)],
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child:
                        (track.artworkUrl != null &&
                            track.artworkUrl!.isNotEmpty)
                        ? Image.network(
                            track.artworkUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.music_note_rounded,
                              color: Color(0xFFE9DDFF),
                              size: 20,
                            ),
                          )
                        : const Icon(
                            Icons.music_note_rounded,
                            color: Color(0xFFE9DDFF),
                            size: 20,
                          ),
                  ),
                  if (isCurrentTrack)
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF13121C).withValues(alpha: 0.58),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        isPlaying
                            ? Icons.graphic_eq_rounded
                            : Icons.play_arrow_rounded,
                        size: 20,
                        color: const Color(0xFFD0BCFF),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),

              // Title, Optional Honest Metadata Chip & Artist Subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: isCurrentTrack
                                  ? const Color(0xFFD0BCFF)
                                  : theme.colorScheme.onSurface,
                              fontWeight: isCurrentTrack
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (badgeText != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFADC6FF)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              badgeText,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: track.isAiSynthesized
                                    ? const Color(0xFFD0BCFF)
                                    : const Color(0xFFADC6FF),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.isNotEmpty
                          ? subtitleParts.join(' • ')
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
              const SizedBox(width: 6),

              // Heart Remove Button
              IconButton(
                tooltip: 'Remove from Liked Songs',
                onPressed: onUnlike,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                icon: const Icon(
                  Icons.favorite_rounded,
                  size: 19,
                  color: Color(0xFFD0BCFF),
                ),
              ),

              // Duration
              if (track.formattedDuration.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    track.formattedDuration,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),

              // Overflow Sheet Trigger
              IconButton(
                tooltip: 'Track options',
                onPressed: onMoreTap,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 34),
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

class _VaultSyncFooterCard extends StatelessWidget {
  const _VaultSyncFooterCard({
    required this.totalCount,
    required this.formattedDuration,
    required this.onAddSongs,
  });

  final int totalCount;
  final String formattedDuration;
  final VoidCallback onAddSongs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final trackWord = totalCount == 1 ? 'track' : 'tracks';
    final detail = formattedDuration.isNotEmpty
        ? '$totalCount $trackWord ($formattedDuration) synced to your account'
        : '$totalCount $trackWord synced to your Cadence AI account';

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
          TextButton(onPressed: onAddSongs, child: const Text('Add Songs')),
        ],
      ),
    );
  }
}

class _AddLikedSongSheet extends StatefulWidget {
  const _AddLikedSongSheet({
    required this.library,
    required this.onBrowseCatalog,
  });

  final LibraryProvider library;
  final VoidCallback onBrowseCatalog;

  @override
  State<_AddLikedSongSheet> createState() => _AddLikedSongSheetState();
}

class _AddLikedSongSheetState extends State<_AddLikedSongSheet> {
  final TextEditingController _queryController = TextEditingController();
  List<LibraryItemModel> _results = const <LibraryItemModel>[];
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
        _results = const <LibraryItemModel>[];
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
      final matches = await widget.library.searchCatalogTracks(query);
      if (!mounted) return;
      setState(() {
        _results = matches;
        _hasSearched = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to search catalog right now.';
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
                    'Add to Liked Songs',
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
                hintText: 'Search catalog tracks by title or artist...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  tooltip: 'Search catalog',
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
                    final track = _results[index];
                    final alreadyLiked = widget.library.isTrackLiked(track.id);
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      leading: const Icon(
                        Icons.music_note_rounded,
                        color: Color(0xFFD0BCFF),
                      ),
                      title: Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        track.displayArtist.isNotEmpty
                            ? track.displayArtist
                            : 'Cadence Artist',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: alreadyLiked
                            ? 'Already in Liked Songs'
                            : 'Add to Liked Songs',
                        onPressed: alreadyLiked
                            ? null
                            : () async {
                                final added = await widget.library
                                    .addLikedTrack(track.id);
                                if (mounted && added) {
                                  setState(() {});
                                }
                              },
                        icon: Icon(
                          alreadyLiked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: alreadyLiked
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
                  'No tracks found. Try another keyword or browse the full '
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

class _LikedSongsLoadingSkeleton extends StatelessWidget {
  const _LikedSongsLoadingSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    return ListView(
      padding: const EdgeInsets.all(AppDimensions.md),
      children: [
        Row(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 12, width: 100, color: surface),
                  const SizedBox(height: 10),
                  Container(height: 26, width: 180, color: surface),
                  const SizedBox(height: 8),
                  Container(height: 12, width: 130, color: surface),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          height: 44,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        const SizedBox(height: 18),
        for (var i = 0; i < 6; i++) ...[
          Container(
            height: 62,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
