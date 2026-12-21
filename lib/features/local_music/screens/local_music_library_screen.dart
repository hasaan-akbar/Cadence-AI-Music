import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../../playlists/models/playlist_model.dart';
import '../../playlists/providers/playlist_provider.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../../settings/providers/permissions_provider.dart';
import '../models/local_track_model.dart';
import '../providers/local_music_provider.dart';
import '../widgets/local_track_tile.dart';
import 'local_collection_detail_screen.dart';

/// Dedicated on-device Local Music Library screen for importing, browsing,
/// sorting, searching, and playing local audio files stored on the device.
///
/// Local audio references and metadata remain strictly on-device and are never
/// uploaded to MongoDB Atlas.
class LocalMusicLibraryScreen extends StatefulWidget {
  const LocalMusicLibraryScreen({super.key, this.provider});

  final LocalMusicProvider? provider;

  @override
  State<LocalMusicLibraryScreen> createState() =>
      _LocalMusicLibraryScreenState();
}

class _LocalMusicLibraryScreenState extends State<LocalMusicLibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  LocalMusicProvider? _ownedProvider;
  LocalMusicProvider? _activeProvider;
  bool _showSearchBar = false;
  LocalLibraryCategory _selectedCategory = LocalLibraryCategory.allSongs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_activeProvider != null) return;

    final inherited = _maybeRead<LocalMusicProvider>(context);
    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      _ownedProvider = LocalMusicProvider();
      _activeProvider = _ownedProvider;
    }

    final provider = _activeProvider!;
    if (!provider.hasLoaded && !provider.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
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

  Future<void> _handleImport(LocalMusicProvider localMusic) async {
    final permissions = _maybeRead<PermissionsProvider>(context);
    if (!kIsWeb && Platform.isAndroid && permissions != null) {
      await permissions.refreshAll(silent: true);
      if (!mounted) return;
      var status = permissions.statusFor(AppPermissionType.storage);
      if (!status.isGrantedLike && status != AppPermissionStatus.unavailable) {
        if (status == AppPermissionStatus.permanentlyDenied) {
          _showPermissionRecoverySnackBar(
            permissions: permissions,
            permanentlyDenied: true,
            localMusic: localMusic,
          );
          return;
        }
        status = await permissions.requestPermission(AppPermissionType.storage);
        if (!mounted) return;
        if (!status.isGrantedLike) {
          _showPermissionRecoverySnackBar(
            permissions: permissions,
            permanentlyDenied: status == AppPermissionStatus.permanentlyDenied,
            localMusic: localMusic,
          );
          return;
        }
      }
    }

    final result = await localMusic.importSongs();
    if (!mounted) return;
    if (result.cancelled && !result.hasErrors) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        content: Text(result.buildSummaryMessage()),
        action: result.permissionPermanentlyDenied && permissions != null
            ? SnackBarAction(
                label: 'Settings',
                onPressed: () => permissions.openSystemSettings(
                  permission: AppPermissionType.storage,
                ),
              )
            : (result.hasErrors
                  ? SnackBarAction(
                      label: 'Retry',
                      onPressed: () => _handleImport(localMusic),
                    )
                  : null),
      ),
    );
  }

  void _showPermissionRecoverySnackBar({
    required PermissionsProvider permissions,
    required bool permanentlyDenied,
    required LocalMusicProvider localMusic,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text(
          permanentlyDenied
              ? 'Audio permission is disabled. Open Settings to allow Cadence AI to scan your device music.'
              : 'Audio permission is required to automatically scan and import songs from your device.',
        ),
        action: permanentlyDenied
            ? SnackBarAction(
                label: 'Open Settings',
                onPressed: () => permissions.openSystemSettings(
                  permission: AppPermissionType.storage,
                ),
              )
            : SnackBarAction(
                label: 'Retry',
                onPressed: () => _handleImport(localMusic),
              ),
      ),
    );
  }

  Future<void> _playTrack(
    LocalMusicProvider localMusic,
    LocalTrackModel track, {
    List<LocalTrackModel>? contextTracks,
  }) async {
    final accessible = await localMusic.ensureTrackAccessible(track.id);
    if (!mounted) return;
    if (!accessible) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '"${track.title}" could not be accessed. The file may have been '
            'moved or deleted from your device.',
          ),
        ),
      );
      return;
    }

    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;

    final sourceList = (contextTracks ?? localMusic.visibleTracks)
        .where((t) => t.isAccessible)
        .map((t) => t.toTrackModel())
        .toList(growable: false);
    final selectedModel = track.toTrackModel();
    final queue = sourceList.any((t) => t.id == selectedModel.id)
        ? sourceList
        : <LocalTrackModel>[track].map((t) => t.toTrackModel()).toList();
    final index = queue.indexWhere((t) => t.id == selectedModel.id);

    await player.playTrack(
      selectedModel,
      queue: queue,
      queueIndex: index >= 0 ? index : 0,
      contextLabel: 'Local Music',
    );
  }

  Future<void> _playAll(
    LocalMusicProvider localMusic, {
    required bool shuffle,
  }) async {
    final playable = localMusic.playableTracks;
    if (playable.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No accessible local songs available to play.'),
        ),
      );
      return;
    }
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;

    final startIndex = shuffle ? Random().nextInt(playable.length) : 0;
    if (shuffle && !player.state.isShuffleEnabled) {
      player.toggleShuffle();
    } else if (!shuffle && player.state.isShuffleEnabled) {
      player.toggleShuffle();
    }

    await player.playTrack(
      playable[startIndex],
      queue: playable,
      queueIndex: startIndex,
      contextLabel: 'Local Music',
    );
  }

  void _showSortSheet(LocalMusicProvider localMusic) {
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
                  child: Text(
                    'Sort Local Songs',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: AppDimensions.sm),
                for (final option in LocalMusicSortOption.values)
                  ListTile(
                    leading: Icon(
                      _sortIcon(option),
                      color: localMusic.sortOption == option
                          ? const Color(0xFFD0BCFF)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    title: Text(
                      option.label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: localMusic.sortOption == option
                            ? const Color(0xFFD0BCFF)
                            : theme.colorScheme.onSurface,
                        fontWeight: localMusic.sortOption == option
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    trailing: localMusic.sortOption == option
                        ? const Icon(
                            Icons.check_rounded,
                            color: Color(0xFFD0BCFF),
                          )
                        : null,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      localMusic.setSortOption(option);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showTrackOptionsSheet(
    LocalMusicProvider localMusic,
    LocalTrackModel track,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final queue = _maybeRead<QueueProvider>(context);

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
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              AppDimensions.md,
              AppDimensions.md,
              AppDimensions.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  '${track.artist} • ${track.fileName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Divider(height: 24),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.play_arrow_rounded,
                    color: Color(0xFFD0BCFF),
                  ),
                  title: const Text('Play Now'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _playTrack(localMusic, track);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.queue_play_next_rounded),
                  title: const Text('Play Next'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    queue?.insertNext(track.toTrackModel());
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('"${track.title}" will play next.'),
                      ),
                    );
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.add_to_queue_rounded),
                  title: const Text('Add to Queue'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    queue?.addToQueue(track.toTrackModel());
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Added "${track.title}" to queue.'),
                      ),
                    );
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.playlist_add_rounded,
                    color: Color(0xFFADC6FF),
                  ),
                  title: const Text('Add to Playlist'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _showAddToPlaylistSheet(localMusic, track);
                  },
                ),
                ListTile(
                  key: Key('remove_local_track_${track.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.remove_circle_outline_rounded,
                    color: Color(0xFFFFB4AB),
                  ),
                  title: const Text(
                    'Remove from Library',
                    style: TextStyle(color: Color(0xFFFFB4AB)),
                  ),
                  subtitle: Text(
                    'Keeps the original audio file on your device',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await localMusic.removeTrack(track.id);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Removed "${track.title}" from library (device file kept).',
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddToPlaylistSheet(
    LocalMusicProvider localMusic,
    LocalTrackModel track,
  ) {
    final playlistProvider = _maybeRead<PlaylistProvider>(context);
    if (playlistProvider != null &&
        !playlistProvider.hasLoaded &&
        !playlistProvider.isLoading) {
      playlistProvider.loadPlaylists();
    }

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
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              AppDimensions.md,
              AppDimensions.md,
              AppDimensions.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Add "${track.title}" to Playlist',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _showCreateLocalPlaylistDialog(
                          localMusic,
                          initialTrack: track,
                        );
                      },
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('New Local'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Local song links stay on your device and are never uploaded.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                ...localMusic.localPlaylists.map((pl) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF292933),
                      child: Icon(
                        Icons.queue_music_rounded,
                        color: Color(0xFFADC6FF),
                        size: 20,
                      ),
                    ),
                    title: Text(pl.name),
                    subtitle: Text(
                      'Local Playlist • ${pl.trackIds.length} '
                      '${pl.trackIds.length == 1 ? 'song' : 'songs'}',
                    ),
                    trailing: const Icon(
                      Icons.add_circle_outline_rounded,
                      color: Color(0xFFD0BCFF),
                    ),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      await localMusic.addLocalTrackToPlaylist(
                        playlistId: pl.id,
                        localTrackId: track.id,
                      );
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Added "${track.title}" to "${pl.name}".',
                          ),
                        ),
                      );
                    },
                  );
                }),
                if (playlistProvider != null)
                  ...playlistProvider.playlists
                      .where((PlaylistModel p) => p.isOwned)
                      .map((playlist) {
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: PlaylistCover(
                            coverUrl: playlist.coverUrl,
                            size: 40,
                            borderRadius: 8,
                            seedKey: playlist.id,
                          ),
                          title: Text(playlist.title),
                          subtitle: Text(playlist.trackCountLabel),
                          trailing: const Icon(
                            Icons.add_circle_outline_rounded,
                            color: Color(0xFFD0BCFF),
                          ),
                          onTap: () async {
                            Navigator.of(sheetContext).pop();
                            await playlistProvider.addLocalTrackToPlaylist(
                              playlistId: playlist.id,
                              localTrackId: track.id,
                            );
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Added "${track.title}" to "${playlist.title}".',
                                ),
                              ),
                            );
                          },
                        );
                      }),
                if (localMusic.localPlaylists.isEmpty &&
                    (playlistProvider == null ||
                        playlistProvider.playlists
                            .where((p) => p.isOwned)
                            .isEmpty))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _showCreateLocalPlaylistDialog(
                          localMusic,
                          initialTrack: track,
                        );
                      },
                      icon: const Icon(Icons.playlist_add_rounded),
                      label: const Text('Create On-Device Playlist'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showCreateLocalPlaylistDialog(
    LocalMusicProvider localMusic, {
    LocalTrackModel? initialTrack,
  }) async {
    final nameController = TextEditingController();
    final createdName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('New Local Playlist'),
        content: TextField(
          controller: nameController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Playlist Name',
            hintText: 'e.g. Offline Commute',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final text = nameController.text.trim();
              if (text.isNotEmpty) {
                Navigator.of(dialogContext).pop(text);
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    nameController.dispose();

    if (createdName == null || createdName.isEmpty || !mounted) return;
    final created = await localMusic.createLocalPlaylist(
      name: createdName,
      initialTrackIds: initialTrack != null
          ? <String>[initialTrack.id]
          : const <String>[],
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          initialTrack != null
              ? 'Created "${created.name}" and added "${initialTrack.title}".'
              : 'Created local playlist "${created.name}".',
        ),
      ),
    );
  }

  static IconData _sortIcon(LocalMusicSortOption option) {
    switch (option) {
      case LocalMusicSortOption.recentlyAdded:
        return Icons.schedule_rounded;
      case LocalMusicSortOption.title:
        return Icons.sort_by_alpha_rounded;
      case LocalMusicSortOption.artist:
        return Icons.person_outline_rounded;
      case LocalMusicSortOption.album:
        return Icons.album_outlined;
    }
  }

  static String _formatTotalDuration(Duration duration) {
    final totalMinutes = duration.inMinutes;
    if (totalMinutes < 1) return '${duration.inSeconds}s';
    if (totalMinutes < 60) return '$totalMinutes min';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    return mins == 0 ? '${hours}h' : '${hours}h ${mins}m';
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;
    final playerProvider = _maybeWatch<PlayerProvider>(context);
    final activeTrackId = playerProvider?.state.currentTrack?.id;
    final isActivelyPlaying = playerProvider?.state.status.isActive ?? false;
    final visualizerBands = playerProvider?.visualizerService.bandsListenable;
    final hasActiveTrack = playerProvider?.state.currentTrack != null;

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final barColor = isDark
        ? const Color(0xFF0D0D16)
        : theme.colorScheme.surface;

    return ChangeNotifierProvider<LocalMusicProvider>.value(
      value: provider,
      child: Scaffold(
        backgroundColor: canvasColor,
        appBar: AppBar(
          backgroundColor: barColor,
          title: const Text('Local Music'),
          actions: [
            IconButton(
              key: const Key('local_music_search_toggle'),
              tooltip: 'Search local songs',
              onPressed: () {
                setState(() => _showSearchBar = !_showSearchBar);
                if (!_showSearchBar && _searchController.text.isNotEmpty) {
                  _searchController.clear();
                  provider.setSearchQuery('');
                }
              },
              icon: Icon(
                _showSearchBar ? Icons.search_off_rounded : Icons.search_rounded,
              ),
            ),
            IconButton(
              key: const Key('local_music_sort_button'),
              tooltip: 'Sort songs',
              onPressed: () => _showSortSheet(provider),
              icon: const Icon(Icons.sort_rounded),
            ),
            Padding(
              padding: const EdgeInsets.only(right: AppDimensions.sm),
              child: FilledButton.icon(
                key: const Key('local_music_import_appbar_button'),
                onPressed: provider.isImporting
                    ? null
                    : () => _handleImport(provider),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFA078FF),
                  foregroundColor: const Color(0xFF23005C),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 36),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Import'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Consumer<LocalMusicProvider>(
            builder: (context, localMusic, _) {
              final visible = localMusic.visibleTracks;
              final recent = localMusic.recentlyAddedTracks;

              return Column(
                children: [
                  if (localMusic.isImporting)
                    _ScanProgressBanner(
                      progress: localMusic.scanProgress,
                      isDark: isDark,
                    ),
                  if (_showSearchBar)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppDimensions.md,
                        AppDimensions.sm,
                        AppDimensions.md,
                        AppDimensions.xs,
                      ),
                      child: TextField(
                        key: const Key('local_music_search_field'),
                        controller: _searchController,
                        onChanged: localMusic.setSearchQuery,
                        decoration: InputDecoration(
                          hintText:
                              'Search title, artist, album, filename, or folder...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    _searchController.clear();
                                    localMusic.setSearchQuery('');
                                  },
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                )
                              : null,
                        ),
                      ),
                    ),
                  if (!localMusic.isEmpty)
                    SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                          vertical: 4,
                        ),
                        itemCount: LocalLibraryCategory.values.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final category = LocalLibraryCategory.values[index];
                          final isSelected = _selectedCategory == category;
                          return ChoiceChip(
                            key: Key('local_category_${category.name}'),
                            label: Text(category.label),
                            selected: isSelected,
                            onSelected: (_) {
                              setState(() => _selectedCategory = category);
                            },
                          );
                        },
                      ),
                    ),
                  Expanded(
                    child: RefreshIndicator(
                      color: const Color(0xFFA078FF),
                      onRefresh: () => localMusic.verifyAllTracksAccessible(),
                      child: _buildBodyContent(
                        context,
                        localMusic: localMusic,
                        visibleTracks: visible,
                        recentTracks: recent,
                        activeTrackId: activeTrackId,
                        isActivelyPlaying: isActivelyPlaying,
                        visualizerBands: visualizerBands,
                        isDark: isDark,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        bottomNavigationBar: hasActiveTrack
            ? const SafeArea(top: false, child: MiniPlayer())
            : null,
      ),
    );
  }

  Widget _buildBodyContent(
    BuildContext context, {
    required LocalMusicProvider localMusic,
    required List<LocalTrackModel> visibleTracks,
    required List<LocalTrackModel> recentTracks,
    required String? activeTrackId,
    required bool isActivelyPlaying,
    required ValueListenable<List<double>>? visualizerBands,
    required bool isDark,
  }) {
    final theme = Theme.of(context);

    if (localMusic.isLoading && !localMusic.hasLoaded) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Color(0xFFA078FF)),
            SizedBox(height: 12),
            Text('Loading your local music library...'),
          ],
        ),
      );
    }

    if (localMusic.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.lg),
        children: [
          const SizedBox(height: 24),
          AppEmptyState(
            icon: Icons.library_music_outlined,
            title: 'No Local Songs Imported Yet',
            subtitle:
                'Import MP3, M4A, AAC, WAV, FLAC, OGG, or OPUS audio files '
                'stored on your device. Files stay on your phone and are never '
                'uploaded to the cloud.',
            action: FilledButton.icon(
              key: const Key('local_music_empty_import_button'),
              onPressed: localMusic.isImporting
                  ? null
                  : () => _handleImport(localMusic),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFA078FF),
                foregroundColor: const Color(0xFF23005C),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
              icon: const Icon(Icons.folder_open_rounded),
              label: Text(
                localMusic.isImporting ? 'Importing...' : 'Import Music',
              ),
            ),
          ),
        ],
      );
    }

    if (_selectedCategory == LocalLibraryCategory.favorites) {
      return _buildFavoritesView(
        context,
        localMusic: localMusic,
        activeTrackId: activeTrackId,
        isActivelyPlaying: isActivelyPlaying,
        visualizerBands: visualizerBands,
      );
    }
    if (_selectedCategory == LocalLibraryCategory.recentlyPlayed) {
      return _buildRecentlyPlayedView(
        context,
        localMusic: localMusic,
        activeTrackId: activeTrackId,
        isActivelyPlaying: isActivelyPlaying,
        visualizerBands: visualizerBands,
      );
    }
    if (_selectedCategory == LocalLibraryCategory.albums) {
      return _buildAlbumsView(context, localMusic: localMusic, isDark: isDark);
    }
    if (_selectedCategory == LocalLibraryCategory.artists) {
      return _buildArtistsView(context, localMusic: localMusic, isDark: isDark);
    }
    if (_selectedCategory == LocalLibraryCategory.folders) {
      return _buildFoldersView(context, localMusic: localMusic, isDark: isDark);
    }
    if (_selectedCategory == LocalLibraryCategory.recentlyAdded) {
      return _buildRecentlyAddedView(
        context,
        localMusic: localMusic,
        activeTrackId: activeTrackId,
        isActivelyPlaying: isActivelyPlaying,
        visualizerBands: visualizerBands,
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 100),
      children: [
        // Header Summary & Playback Actions
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            AppDimensions.md,
            AppDimensions.md,
            AppDimensions.sm,
          ),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1F1F28) : AppColors.cardLight,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              border: Border.all(
                color: isDark ? const Color(0xFF28283F) : AppColors.borderLight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFADC6FF).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.smartphone_rounded,
                        color: Color(0xFFADC6FF),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'On-Device Music Vault',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${localMusic.totalCount} '
                            '${localMusic.totalCount == 1 ? 'song' : 'songs'} • '
                            '${_formatTotalDuration(localMusic.totalDuration)} • '
                            'Sorted by ${localMusic.sortOption.label}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('local_music_play_all_button'),
                        onPressed: () => _playAll(localMusic, shuffle: false),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFD0BCFF),
                          foregroundColor: const Color(0xFF23005C),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play All'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('local_music_shuffle_button'),
                        onPressed: () => _playAll(localMusic, shuffle: true),
                        icon: const Icon(Icons.shuffle_rounded),
                        label: const Text('Shuffle'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        if (localMusic.unavailableCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              0,
              AppDimensions.md,
              AppDimensions.sm,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF331D24),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFFFB4AB).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: Color(0xFFFFB4AB),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${localMusic.unavailableCount} '
                      '${localMusic.unavailableCount == 1 ? 'file is' : 'files are'} '
                      'currently missing or inaccessible on this device.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFE4E1EE),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // Local Playlists strip if user created any
        if (localMusic.localPlaylists.isNotEmpty &&
            localMusic.searchQuery.isEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              AppDimensions.sm,
              AppDimensions.md,
              AppDimensions.xs,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'LOCAL PLAYLISTS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFADC6FF),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _showCreateLocalPlaylistDialog(localMusic),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('New'),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              itemCount: localMusic.localPlaylists.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final pl = localMusic.localPlaylists[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).pushNamed(
                    RouteNames.playlistDetails,
                    arguments: pl.id,
                  ),
                  child: Container(
                    width: 180,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1F1F28)
                          : AppColors.cardLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF28283F)
                            : AppColors.borderLight,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          pl.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${pl.trackIds.length} '
                          '${pl.trackIds.length == 1 ? 'song' : 'songs'} • Local',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppDimensions.sm),
        ],

        // Recently Added section (only when not searching)
        if (recentTracks.isNotEmpty &&
            localMusic.searchQuery.isEmpty &&
            localMusic.totalCount > 1) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              AppDimensions.sm,
              AppDimensions.md,
              AppDimensions.xs,
            ),
            child: Text(
              'RECENTLY ADDED',
              style: theme.textTheme.labelSmall?.copyWith(
                color: const Color(0xFFD0BCFF),
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
          ),
          SizedBox(
            height: 152,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
              itemCount: recentTracks.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final track = recentTracks[index];
                return _RecentlyAddedLocalCard(
                  track: track,
                  isDark: isDark,
                  onTap: () => _playTrack(
                    localMusic,
                    track,
                    contextTracks: recentTracks,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppDimensions.md),
        ],

        // All Imported Songs Header
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            AppDimensions.xs,
            AppDimensions.md,
            AppDimensions.xs,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                localMusic.searchQuery.isEmpty
                    ? 'ALL LOCAL SONGS (${visibleTracks.length})'
                    : 'MATCHING SONGS (${visibleTracks.length})',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => _showSortSheet(localMusic),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.swap_vert_rounded,
                        size: 14,
                        color: Color(0xFFD0BCFF),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        localMusic.sortOption.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFFD0BCFF),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        if (visibleTracks.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppDimensions.lg),
            child: AppEmptyState(
              icon: Icons.search_off_rounded,
              title: 'No Matching Local Songs',
              subtitle:
                  'Try searching a different song title, artist, album, or filename.',
              action: TextButton(
                onPressed: () {
                  _searchController.clear();
                  localMusic.setSearchQuery('');
                },
                child: const Text('Clear Search'),
              ),
            ),
          )
        else
          for (final track in visibleTracks)
            LocalTrackTile(
              track: track,
              isPlaying: activeTrackId == track.id,
              isActivelyPlaying: isActivelyPlaying,
              visualizerBands: visualizerBands,
              isFavorite: localMusic.isFavorite(track.id),
              onFavoriteTap: () => localMusic.toggleFavorite(track.id),
              onTap: () => _playTrack(
                localMusic,
                track,
                contextTracks: visibleTracks,
              ),
              onMoreTap: () => _showTrackOptionsSheet(localMusic, track),
            ),
      ],
    );
  }

  Future<void> _playCollection(
    List<LocalTrackModel> tracks, {
    required String contextLabel,
  }) async {
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;
    final playable = tracks
        .where((t) => t.isAccessible)
        .map((t) => t.toTrackModel())
        .toList(growable: false);
    if (playable.isEmpty) return;
    await player.playTrack(
      playable.first,
      queue: playable,
      queueIndex: 0,
      contextLabel: contextLabel,
    );
  }

  void _addCollectionToQueue(List<LocalTrackModel> tracks, String label) {
    final queue = _maybeRead<QueueProvider>(context);
    if (queue == null) return;
    final playable = tracks.where((t) => t.isAccessible).toList(growable: false);
    if (playable.isEmpty) return;
    for (final track in playable) {
      queue.addToQueue(track.toTrackModel());
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Added ${playable.length} ${playable.length == 1 ? 'track' : 'tracks'} from "$label" to queue.',
        ),
      ),
    );
  }

  Widget _buildAlbumsView(
    BuildContext context, {
    required LocalMusicProvider localMusic,
    required bool isDark,
  }) {
    final albums = localMusic.visibleAlbums;
    final theme = Theme.of(context);
    final cardBg = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    if (albums.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.lg),
        children: [
          AppEmptyState(
            icon: Icons.album_outlined,
            title: 'No Matching Local Albums',
            subtitle: 'Try clearing your search or importing local songs.',
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.sm,
        AppDimensions.md,
        100,
      ),
      itemCount: albums.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final album = albums[index];
        return Material(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          child: ListTile(
            key: Key('local_album_tile_${album.id}'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
            leading: AppNetworkImage(
              imageUrl: album.artworkPath,
              width: 52,
              height: 52,
              borderRadius: 10,
            ),
            title: Text(
              album.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              '${album.artistDisplay} • ${album.trackCount} ${album.trackCount == 1 ? 'song' : 'songs'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Album actions',
              onSelected: (value) {
                if (value == 'play') {
                  _playCollection(
                    album.tracks,
                    contextLabel: 'Album • ${album.title}',
                  );
                } else if (value == 'queue') {
                  _addCollectionToQueue(album.tracks, album.title);
                }
              },
              itemBuilder: (_) => const <PopupMenuEntry<String>>[
                PopupMenuItem<String>(value: 'play', child: Text('Play Album')),
                PopupMenuItem<String>(
                  value: 'queue',
                  child: Text('Add Album to Queue'),
                ),
              ],
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LocalCollectionDetailScreen(
                    title: album.title,
                    subtitle:
                        '${album.artistDisplay} • ${album.trackCount} ${album.trackCount == 1 ? 'song' : 'songs'}',
                    tracks: album.tracks,
                    artworkPath: album.artworkPath,
                    contextLabel: 'Album • ${album.title}',
                    playActionLabel: 'Play Album',
                    queueActionLabel: 'Queue Album',
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildArtistsView(
    BuildContext context, {
    required LocalMusicProvider localMusic,
    required bool isDark,
  }) {
    final artists = localMusic.visibleArtists;
    final theme = Theme.of(context);
    final cardBg = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    if (artists.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.lg),
        children: [
          AppEmptyState(
            icon: Icons.person_outline_rounded,
            title: 'No Matching Local Artists',
            subtitle: 'Try clearing your search or importing local songs.',
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.sm,
        AppDimensions.md,
        100,
      ),
      itemCount: artists.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final artist = artists[index];
        return Material(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          child: ListTile(
            key: Key('local_artist_tile_${artist.id}'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
            leading: ClipOval(
              child: AppNetworkImage(
                imageUrl: artist.artworkPath,
                width: 48,
                height: 48,
                borderRadius: 24,
              ),
            ),
            title: Text(
              artist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              '${artist.trackCount} ${artist.trackCount == 1 ? 'song' : 'songs'}'
              '${artist.albumCount > 0 ? ' • ${artist.albumCount} ${artist.albumCount == 1 ? 'album' : 'albums'}' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Artist actions',
              onSelected: (value) {
                if (value == 'play') {
                  _playCollection(
                    artist.tracks,
                    contextLabel: 'Artist • ${artist.name}',
                  );
                } else if (value == 'queue') {
                  _addCollectionToQueue(artist.tracks, artist.name);
                }
              },
              itemBuilder: (_) => const <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'play',
                  child: Text('Play Artist'),
                ),
                PopupMenuItem<String>(
                  value: 'queue',
                  child: Text('Add Artist to Queue'),
                ),
              ],
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LocalCollectionDetailScreen(
                    title: artist.name,
                    subtitle:
                        '${artist.trackCount} ${artist.trackCount == 1 ? 'song' : 'songs'}',
                    tracks: artist.tracks,
                    artworkPath: artist.artworkPath,
                    isCircularArtwork: true,
                    contextLabel: 'Artist • ${artist.name}',
                    playActionLabel: 'Play Artist',
                    queueActionLabel: 'Queue Artist',
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildFoldersView(
    BuildContext context, {
    required LocalMusicProvider localMusic,
    required bool isDark,
  }) {
    final folders = localMusic.visibleFolders;
    final theme = Theme.of(context);
    final cardBg = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    if (folders.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.lg),
        children: [
          AppEmptyState(
            icon: Icons.folder_off_outlined,
            title: 'No Matching Device Folders',
            subtitle: 'Try clearing your search or importing local songs.',
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.sm,
        AppDimensions.md,
        100,
      ),
      itemCount: folders.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final folder = folders[index];
        return Material(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          child: ListTile(
            key: Key('local_folder_tile_${folder.id}'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
            leading: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFA078FF).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.folder_rounded,
                color: Color(0xFFD0BCFF),
              ),
            ),
            title: Text(
              folder.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              '${folder.fullPath} • ${folder.trackCount} ${folder.trackCount == 1 ? 'song' : 'songs'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Folder actions',
              onSelected: (value) {
                if (value == 'play') {
                  _playCollection(
                    folder.tracks,
                    contextLabel: 'Folder • ${folder.name}',
                  );
                } else if (value == 'queue') {
                  _addCollectionToQueue(folder.tracks, folder.name);
                }
              },
              itemBuilder: (_) => const <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'play',
                  child: Text('Play Folder'),
                ),
                PopupMenuItem<String>(
                  value: 'queue',
                  child: Text('Add Folder to Queue'),
                ),
              ],
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LocalCollectionDetailScreen(
                    title: folder.name,
                    subtitle:
                        '${folder.fullPath} • ${folder.trackCount} ${folder.trackCount == 1 ? 'song' : 'songs'}',
                    tracks: folder.tracks,
                    artworkPath: folder.artworkPath,
                    contextLabel: 'Folder • ${folder.name}',
                    playActionLabel: 'Play Folder',
                    queueActionLabel: 'Queue Folder',
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildRecentlyAddedView(
    BuildContext context, {
    required LocalMusicProvider localMusic,
    required String? activeTrackId,
    required bool isActivelyPlaying,
    required ValueListenable<List<double>>? visualizerBands,
  }) {
    final recent = localMusic.visibleRecentlyAddedTracks;
    if (recent.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.lg),
        children: [
          AppEmptyState(
            icon: Icons.history_rounded,
            title: 'No Recently Added Songs',
            subtitle: 'Try clearing your search or importing local songs.',
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 6, bottom: 100),
      itemCount: recent.length,
      itemBuilder: (context, index) {
        final track = recent[index];
        return LocalTrackTile(
          track: track,
          isPlaying: activeTrackId == track.id,
          isActivelyPlaying: isActivelyPlaying,
          visualizerBands: visualizerBands,
          isFavorite: localMusic.isFavorite(track.id),
          onFavoriteTap: () => localMusic.toggleFavorite(track.id),
          onTap: () => _playTrack(
            localMusic,
            track,
            contextTracks: recent,
          ),
          onMoreTap: () => _showTrackOptionsSheet(localMusic, track),
        );
      },
    );
  }

  Widget _buildFavoritesView(
    BuildContext context, {
    required LocalMusicProvider localMusic,
    required String? activeTrackId,
    required bool isActivelyPlaying,
    required ValueListenable<List<double>>? visualizerBands,
  }) {
    final favorites = localMusic.visibleFavoriteTracks;
    if (favorites.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.lg),
        children: [
          AppEmptyState(
            icon: Icons.favorite_border_rounded,
            title: localMusic.searchQuery.trim().isNotEmpty
                ? 'No Matching Favorite Songs'
                : 'No Favorite Local Songs Yet',
            subtitle: localMusic.searchQuery.trim().isNotEmpty
                ? 'Try clearing your search to view all favorited songs.'
                : 'Tap the heart icon on any local song to save it to your on-device Favorites.',
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 100),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.md,
            vertical: 6,
          ),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('local_favorites_play_all'),
                  onPressed: () => _playCollection(
                    favorites,
                    contextLabel: 'Local Favorites',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFA078FF),
                    foregroundColor: const Color(0xFF23005C),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Play Favorites'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                key: const Key('local_favorites_queue_all'),
                onPressed: () =>
                    _addCollectionToQueue(favorites, 'Local Favorites'),
                icon: const Icon(Icons.queue_music_rounded, size: 18),
                label: const Text('Add to Queue'),
              ),
            ],
          ),
        ),
        for (final track in favorites)
          LocalTrackTile(
            track: track,
            isPlaying: activeTrackId == track.id,
            isActivelyPlaying: isActivelyPlaying,
            visualizerBands: visualizerBands,
            isFavorite: true,
            onFavoriteTap: () => localMusic.toggleFavorite(track.id),
            onTap: () => _playTrack(
              localMusic,
              track,
              contextTracks: favorites,
            ),
            onMoreTap: () => _showTrackOptionsSheet(localMusic, track),
          ),
      ],
    );
  }

  Widget _buildRecentlyPlayedView(
    BuildContext context, {
    required LocalMusicProvider localMusic,
    required String? activeTrackId,
    required bool isActivelyPlaying,
    required ValueListenable<List<double>>? visualizerBands,
  }) {
    final played = localMusic.visibleRecentlyPlayedTracks;
    if (played.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.lg),
        children: [
          AppEmptyState(
            icon: Icons.history_rounded,
            title: localMusic.searchQuery.trim().isNotEmpty
                ? 'No Matching Recently Played Songs'
                : 'No Recently Played Local Songs Yet',
            subtitle: localMusic.searchQuery.trim().isNotEmpty
                ? 'Try clearing your search to view your recent playback history.'
                : 'Local songs you play will appear here automatically.',
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 100),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.md,
            vertical: 6,
          ),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('local_recent_played_play_all'),
                  onPressed: () => _playCollection(
                    played,
                    contextLabel: 'Recently Played Local',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFA078FF),
                    foregroundColor: const Color(0xFF23005C),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Play Recent'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                key: const Key('local_recent_played_queue_all'),
                onPressed: () =>
                    _addCollectionToQueue(played, 'Recently Played'),
                icon: const Icon(Icons.queue_music_rounded, size: 18),
                label: const Text('Add to Queue'),
              ),
            ],
          ),
        ),
        for (final track in played)
          LocalTrackTile(
            track: track,
            isPlaying: activeTrackId == track.id,
            isActivelyPlaying: isActivelyPlaying,
            visualizerBands: visualizerBands,
            isFavorite: localMusic.isFavorite(track.id),
            onFavoriteTap: () => localMusic.toggleFavorite(track.id),
            onTap: () => _playTrack(
              localMusic,
              track,
              contextTracks: played,
            ),
            onMoreTap: () => _showTrackOptionsSheet(localMusic, track),
          ),
      ],
    );
  }
}

class _RecentlyAddedLocalCard extends StatelessWidget {
  const _RecentlyAddedLocalCard({
    required this.track,
    required this.isDark,
    required this.onTap,
  });

  final LocalTrackModel track;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trimmedArt = track.artworkPath?.trim();
    final hasFileArt = !kIsWeb && trimmedArt != null && trimmedArt.isNotEmpty;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 124,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1F1F28) : AppColors.cardLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? const Color(0xFF28283F) : AppColors.borderLight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 108,
                height: 86,
                child: hasFileArt
                    ? Image.file(
                        File(trimmedArt),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _placeholder(),
                      )
                    : _placeholder(),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              track.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF39286A), Color(0xFF17182B)],
        ),
      ),
      child: const Icon(
        Icons.music_note_rounded,
        size: 28,
        color: Color(0xFFD0BCFF),
      ),
    );
  }
}

class _ScanProgressBanner extends StatelessWidget {
  const _ScanProgressBanner({
    required this.progress,
    required this.isDark,
  });

  final LocalScanProgress? progress;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = progress ?? const LocalScanProgress();
    final details = <String>[
      if (current.totalDiscovered > 0)
        '${current.processedCount}/${current.totalDiscovered} processed',
      if (current.importedCount > 0) '${current.importedCount} imported',
      if (current.skippedCount > 0) '${current.skippedCount} skipped',
      if (current.failedCount > 0) '${current.failedCount} failed',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.sm,
        AppDimensions.md,
        AppDimensions.sm,
      ),
      color: isDark ? const Color(0xFF1B1B28) : AppColors.cardLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFFA078FF),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  current.phaseMessage,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (current.totalDiscovered > 0)
                Text(
                  '${current.totalDiscovered} found',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: current.fraction,
            minHeight: 3,
            color: const Color(0xFFA078FF),
            backgroundColor: const Color(0xFF292933),
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              details.join(' • '),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
