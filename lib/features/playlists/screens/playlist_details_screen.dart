import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../../shared/enums/playback_status.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/playlist_model.dart';
import '../providers/playlist_provider.dart';
import '../widgets/playlist_cover.dart';
import '../widgets/playlist_track_tile.dart';

/// Cadence AI Playlist Details screen (SRS FR-PL-01, FR-PL-02, FR-PL-03,
/// FR-PLAY-01..06, BR-001, BR-002) implementing playlist retrieval, ordered
/// tracklist, playback, shuffle, and owner-permitted edits/add/remove/reorder.
class PlaylistDetailsScreen extends StatefulWidget {
  const PlaylistDetailsScreen({super.key, this.playlistId, this.provider});

  /// Optional playlist ID override (otherwise read from route arguments).
  final String? playlistId;

  /// Optional provider override for tests or route-level injection.
  final PlaylistProvider? provider;

  @override
  State<PlaylistDetailsScreen> createState() => _PlaylistDetailsScreenState();
}

class _PlaylistDetailsScreenState extends State<PlaylistDetailsScreen> {
  static const Color _bgCanvas = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF15151E);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimaryDark = Color(0xFF181822);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _textPrimary = Color(0xFFE4E0EE);
  static const Color _textSecondary = Color(0xFFC9C4D6);
  static const Color _outlineMuted = Color(0xFF484554);

  PlaylistProvider? _activeProvider;
  String? _resolvedPlaylistId;
  bool _hasObservedAuth = false;
  String? _lastObservedUserId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = widget.provider ?? context.read<PlaylistProvider>();
    final playlistId = _extractPlaylistId(context);
    final authUserId = _readAuthUserIdSafely();

    final targetChanged =
        _activeProvider != provider || _resolvedPlaylistId != playlistId;
    final authChanged = _hasObservedAuth && authUserId != _lastObservedUserId;

    _activeProvider = provider;
    _resolvedPlaylistId = playlistId;
    _hasObservedAuth = true;
    _lastObservedUserId = authUserId;

    if (playlistId != null && playlistId.isNotEmpty) {
      if (targetChanged) {
        if (provider.loadedPlaylistId != playlistId &&
            !provider.isLoadingDetails) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              provider.loadPlaylistDetails(playlistId);
            }
          });
        }
      } else if (authChanged) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadPlaylistDetails(playlistId, refresh: true);
          }
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant PlaylistDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.provider != oldWidget.provider ||
        widget.playlistId != oldWidget.playlistId) {
      final provider = widget.provider ?? context.read<PlaylistProvider>();
      final playlistId = _extractPlaylistId(context);
      _activeProvider = provider;
      _resolvedPlaylistId = playlistId;
      if (playlistId != null &&
          playlistId.isNotEmpty &&
          provider.loadedPlaylistId != playlistId &&
          !provider.isLoadingDetails) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadPlaylistDetails(playlistId);
          }
        });
      }
    }
  }

  String? _extractPlaylistId(BuildContext context) {
    if (widget.playlistId != null && widget.playlistId!.trim().isNotEmpty) {
      return widget.playlistId!.trim();
    }
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is String && args.trim().isNotEmpty) {
      return args.trim();
    }
    if (args is PlaylistModel && args.id.trim().isNotEmpty) {
      return args.id.trim();
    }
    return null;
  }

  String? _readAuthUserIdSafely() {
    try {
      final auth = context.watch<AuthProvider>();
      return auth.isAuthenticated ? auth.user?.id : null;
    } catch (_) {
      return null;
    }
  }

  bool _isSignedIn(PlaylistProvider provider) {
    try {
      final auth = context.read<AuthProvider>();
      return auth.isAuthenticated || provider.isAuthenticated;
    } catch (_) {
      return provider.isAuthenticated || provider.readAccessToken != null;
    }
  }

  PlayerProvider? _watchPlayerProvider(BuildContext context) {
    try {
      return context.watch<PlayerProvider>();
    } catch (_) {
      return null;
    }
  }

  QueueProvider? _readQueueProvider(BuildContext context) {
    try {
      return context.read<QueueProvider>();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider ?? context.read<PlaylistProvider>();
    final playerProvider = _watchPlayerProvider(context);
    final activeTrack = playerProvider?.state.currentTrack;

    return AnimatedBuilder(
      animation: provider,
      builder: (context, _) {
        final details = provider.selectedDetails;
        final matchesTarget =
            details != null &&
            (_resolvedPlaylistId == null ||
                details.playlist.id == _resolvedPlaylistId);

        return Scaffold(
          backgroundColor: _bgCanvas,
          appBar: _buildAppBar(
            context,
            provider,
            matchesTarget ? details : null,
          ),
          body: SafeArea(
            top: false,
            child: _buildBody(
              context,
              provider,
              matchesTarget ? details : null,
              activeTrack?.id,
              activeTrack != null,
            ),
          ),
          bottomNavigationBar: activeTrack == null
              ? null
              : MiniPlayer(
                  title: activeTrack.title,
                  artistName: activeTrack.artistName,
                  onTap: () =>
                      Navigator.of(context).pushNamed(RouteNames.fullPlayer),
                  onPlayPause: () {
                    final activePlayer = playerProvider;
                    if (activePlayer == null) return;
                    if (activePlayer.state.status == PlaybackStatus.playing) {
                      activePlayer.pause();
                    } else {
                      activePlayer.playTrack(activeTrack);
                    }
                  },
                ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistDetailsPayload? details,
  ) {
    final canEdit = details?.canEdit ?? false;
    return AppBar(
      backgroundColor: _bgCanvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(
          Icons.arrow_back_ios_new_rounded,
          size: 20,
          color: _textPrimary,
        ),
      ),
      title: Text(
        details?.playlist.title ?? 'Playlist',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: _textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      actions: [
        if (canEdit && details != null) ...[
          IconButton(
            key: const Key('playlist_details_edit_button'),
            tooltip: 'Edit playlist',
            onPressed: provider.isMutatingDetails
                ? null
                : () => _openEditPlaylistSheet(context, provider, details),
            icon: const Icon(Icons.edit_outlined, color: _textPrimary),
          ),
          IconButton(
            key: const Key('playlist_details_menu_button'),
            tooltip: 'More options',
            onPressed: provider.isMutatingDetails
                ? null
                : () => _openPlaylistMenuSheet(context, provider, details),
            icon: const Icon(Icons.more_vert_rounded, color: _textPrimary),
          ),
        ],
      ],
    );
  }

  Widget _buildBody(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistDetailsPayload? details,
    String? activeTrackId,
    bool hasMiniPlayer,
  ) {
    if (_resolvedPlaylistId == null || _resolvedPlaylistId!.isEmpty) {
      return const AppEmptyState(
        title: 'Playlist Unavailable',
        subtitle: 'Select a playlist from your library or the Playlists Hub.',
        icon: Icons.queue_music_rounded,
      );
    }

    if (provider.isLoadingDetails && details == null) {
      return _buildLoadingSkeleton();
    }

    if (provider.isDetailsSessionExpired && details == null) {
      return _buildAccessState(
        context,
        icon: Icons.lock_clock_rounded,
        title: 'Sign In Required',
        message:
            provider.detailsErrorMessage ??
            'Sign in to view this private playlist.',
        actionLabel: 'Sign In',
        onAction: () => Navigator.of(context).pushNamed(RouteNames.signIn),
      );
    }

    if (provider.isDetailsForbidden && details == null) {
      return _buildAccessState(
        context,
        icon: Icons.lock_outline_rounded,
        title: 'Private Playlist',
        message:
            provider.detailsErrorMessage ??
            'Only the playlist owner can view or modify this private playlist.',
        actionLabel: 'Go Back',
        onAction: () => Navigator.of(context).maybePop(),
      );
    }

    if (provider.isDetailsNotFound && details == null) {
      return _buildAccessState(
        context,
        icon: Icons.search_off_rounded,
        title: 'Playlist Not Found',
        message:
            provider.detailsErrorMessage ??
            'This playlist may have been deleted or is no longer available.',
        actionLabel: 'Go Back',
        onAction: () => Navigator.of(context).maybePop(),
      );
    }

    if (provider.detailsErrorMessage != null && details == null) {
      return AppErrorWidget(
        message: provider.detailsErrorMessage!,
        onRetry: () => provider.loadPlaylistDetails(_resolvedPlaylistId!),
      );
    }

    if (details == null) {
      return _buildLoadingSkeleton();
    }

    final playlist = details.playlist;
    final tracks = details.tracks;
    final bottomPadding = hasMiniPlayer ? 24.0 : 40.0;

    return RefreshIndicator(
      color: _primaryViolet,
      backgroundColor: _surfaceHigh,
      onRefresh: () => provider.loadPlaylistDetails(playlist.id, refresh: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeroCard(context, provider, details),
                  if (provider.detailsErrorMessage != null) ...[
                    const SizedBox(height: 14),
                    _buildInlineErrorBanner(provider),
                  ],
                  const SizedBox(height: 22),
                  _buildTrackSectionHeader(context, provider, details),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
          if (tracks.isEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPadding),
              sliver: SliverToBoxAdapter(
                child: _buildEmptyTracksCard(context, provider, details),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPadding),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final track = tracks[index];
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: index == tracks.length - 1 ? 0 : 10,
                    ),
                    child: PlaylistTrackTile(
                      key: Key('playlist_track_tile_${track.id}'),
                      trackId: track.id,
                      trackNumber: index + 1,
                      title: track.title,
                      artistName: track.artistName,
                      artworkUrl: track.artworkUrl,
                      durationLabel: track.formattedDuration,
                      isPlaying: activeTrackId == track.id,
                      isLiked: track.isLiked,
                      isPending: provider.isTrackPending(track.id),
                      onTap: () =>
                          _playFromIndex(context, provider, tracks, index),
                      onToggleLike: () =>
                          _handleToggleLike(context, provider, track),
                      onMorePressed: () => _openTrackOptionsSheet(
                        context,
                        provider,
                        details,
                        track,
                        index,
                      ),
                    ),
                  );
                }, childCount: tracks.length),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistDetailsPayload details,
  ) {
    final playlist = details.playlist;
    final tracks = details.tracks;
    final duration = playlist.formattedDuration;
    final trackLabel = tracks.length == 1
        ? '1 Track'
        : '${tracks.length} Tracks';
    final metaLine = duration == null
        ? '${playlist.originLabel} • $trackLabel'
        : '${playlist.originLabel} • $trackLabel • $duration';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF2D2742), _surfaceHigh],
        ),
        border: Border.all(color: _primaryViolet.withValues(alpha: 0.22)),
      ),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              PlaylistCover(
                coverUrl: playlist.coverUrl,
                size: 168,
                borderRadius: 16,
                isAiGenerated: playlist.isAiGenerated,
                seedKey: playlist.id,
              ),
              Positioned(
                top: 10,
                left: 10,
                child: _VisibilityPill(playlist: playlist),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            playlist.title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _textPrimary,
              fontSize: 23,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              height: 1.2,
            ),
          ),
          if (playlist.description != null &&
              playlist.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              playlist.description!.trim(),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _textSecondary,
                fontSize: 13.5,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            metaLine,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('playlist_details_play_button'),
                  onPressed: tracks.isEmpty
                      ? null
                      : () => _playFromIndex(context, provider, tracks, 0),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimaryDark,
                    disabledBackgroundColor: _primaryViolet.withValues(
                      alpha: 0.35,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 22),
                  label: const Text(
                    'Play',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('playlist_details_shuffle_button'),
                  onPressed: tracks.isEmpty
                      ? null
                      : () => _shufflePlay(context, provider, tracks),
                  style: FilledButton.styleFrom(
                    backgroundColor: _surfaceContainer,
                    foregroundColor: _textPrimary,
                    disabledBackgroundColor: _surfaceContainer.withValues(
                      alpha: 0.45,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: _outlineMuted.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                  icon: const Icon(
                    Icons.shuffle_rounded,
                    size: 19,
                    color: _primaryViolet,
                  ),
                  label: const Text(
                    'Shuffle',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
          if (details.canEdit) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('playlist_details_add_tracks_button'),
                onPressed: provider.isMutatingDetails
                    ? null
                    : () => _openAddTracksSheet(context, provider),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _primaryViolet,
                  side: BorderSide(
                    color: _primaryViolet.withValues(alpha: 0.45),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 19),
                label: const Text(
                  'Add Tracks',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTrackSectionHeader(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistDetailsPayload details,
  ) {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Tracks',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ),
        Text(
          details.canEdit ? 'Owner' : 'Read-Only',
          style: TextStyle(
            color: details.canEdit ? _primaryViolet : _textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyTracksCard(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistDetailsPayload details,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: AppEmptyState(
        title: 'No Tracks in This Playlist',
        subtitle: details.canEdit
            ? 'Search the Cadence AI catalogue to add your favorite tracks.'
            : 'This playlist does not contain any tracks yet.',
        icon: Icons.music_note_rounded,
        action: details.canEdit
            ? FilledButton.icon(
                key: const Key('playlist_details_empty_add_tracks_button'),
                onPressed: () => _openAddTracksSheet(context, provider),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryViolet,
                  foregroundColor: _onPrimaryDark,
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Tracks'),
              )
            : null,
      ),
    );
  }

  Widget _buildAccessState(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _outlineMuted.withValues(alpha: 0.35)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 46, color: _primaryViolet),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _textSecondary,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryViolet,
                  foregroundColor: _onPrimaryDark,
                ),
                child: Text(actionLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInlineErrorBanner(PlaylistProvider provider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF331D24),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: Color(0xFFFFB4AB),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              provider.detailsErrorMessage ?? 'Action could not be completed.',
              style: const TextStyle(color: _textPrimary, fontSize: 12.5),
            ),
          ),
          if (_resolvedPlaylistId != null)
            TextButton(
              onPressed: () => provider.loadPlaylistDetails(
                _resolvedPlaylistId!,
                refresh: true,
              ),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Container(
          height: 320,
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        const SizedBox(height: 22),
        for (var i = 0; i < 5; i++) ...[
          Container(
            height: 64,
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Future<void> _playFromIndex(
    BuildContext context,
    PlaylistProvider provider,
    List<PlaylistTrackItem> tracks,
    int index,
  ) async {
    if (tracks.isEmpty || index < 0 || index >= tracks.length) return;
    final trackModels = tracks
        .map((item) => item.toTrackModel())
        .toList(growable: false);
    final selected = trackModels[index];

    final queueProvider = _readQueueProvider(context);
    queueProvider?.setQueue(trackModels, initialIndex: index);

    final playerProvider = _readPlayerProvider(context);
    await playerProvider?.playTrack(selected);
    provider.recordTrackPlay(selected.id);
  }

  Future<void> _shufflePlay(
    BuildContext context,
    PlaylistProvider provider,
    List<PlaylistTrackItem> tracks,
  ) async {
    if (tracks.isEmpty) return;
    final shuffled = List<PlaylistTrackItem>.from(tracks)..shuffle(Random());
    final trackModels = shuffled
        .map((item) => item.toTrackModel())
        .toList(growable: false);

    final queueProvider = _readQueueProvider(context);
    queueProvider?.setQueue(trackModels, initialIndex: 0);

    final playerProvider = _readPlayerProvider(context);
    await playerProvider?.playTrack(trackModels.first);
    provider.recordTrackPlay(trackModels.first.id);

    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text('Shuffling ${trackModels.length} tracks.')),
    );
  }

  PlayerProvider? _readPlayerProvider(BuildContext context) {
    try {
      return context.read<PlayerProvider>();
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleToggleLike(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistTrackItem track,
  ) async {
    if (!_isSignedIn(provider)) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: const Text(
            'Sign in to like songs and save them to your library.',
          ),
          action: SnackBarAction(
            label: 'Sign In',
            onPressed: () => Navigator.of(context).pushNamed(RouteNames.signIn),
          ),
        ),
      );
      return;
    }

    final liked = await provider.toggleTrackLikeInSelectedPlaylist(track.id);
    if (!context.mounted || liked == null) return;
    _refreshLibraryIfAvailable();
  }

  Future<void> _openPlaylistMenuSheet(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistDetailsPayload details,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _outlineMuted,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 14),
                ListTile(
                  key: const Key('playlist_menu_edit'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.edit_outlined,
                    color: _primaryViolet,
                  ),
                  title: const Text(
                    'Edit Details',
                    style: TextStyle(color: _textPrimary),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openEditPlaylistSheet(context, provider, details);
                  },
                ),
                ListTile(
                  key: const Key('playlist_menu_add_tracks'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.playlist_add_rounded,
                    color: _primaryViolet,
                  ),
                  title: const Text(
                    'Add Tracks',
                    style: TextStyle(color: _textPrimary),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openAddTracksSheet(context, provider);
                  },
                ),
                ListTile(
                  key: const Key('playlist_menu_delete'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFFFB4AB),
                  ),
                  title: const Text(
                    'Delete Playlist',
                    style: TextStyle(color: Color(0xFFFFB4AB)),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _confirmDeletePlaylist(context, provider, details.playlist);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openTrackOptionsSheet(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistDetailsPayload details,
    PlaylistTrackItem track,
    int index,
  ) async {
    final canEdit = details.canEdit;
    final trackCount = details.tracks.length;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _outlineMuted,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    PlaylistCover(
                      coverUrl: track.artworkUrl,
                      size: 44,
                      borderRadius: 10,
                      seedKey: track.id,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            track.artistName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ListTile(
                  key: const Key('track_option_play'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.play_arrow_rounded,
                    color: _primaryViolet,
                  ),
                  title: const Text(
                    'Play Now',
                    style: TextStyle(color: _textPrimary),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _playFromIndex(context, provider, details.tracks, index);
                  },
                ),
                ListTile(
                  key: const Key('track_option_queue'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.queue_music_rounded,
                    color: _textSecondary,
                  ),
                  title: const Text(
                    'Add to Queue',
                    style: TextStyle(color: _textPrimary),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _readQueueProvider(context)
                        ?.addToQueue(track.toTrackModel());
                    final messenger = ScaffoldMessenger.of(context);
                    messenger.hideCurrentSnackBar();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('Added "${track.title}" to queue.'),
                      ),
                    );
                  },
                ),
                if (track.artistId.isNotEmpty)
                  ListTile(
                    key: const Key('track_option_artist'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.person_outline_rounded,
                      color: _textSecondary,
                    ),
                    title: const Text(
                      'Go to Artist',
                      style: TextStyle(color: _textPrimary),
                    ),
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
                    key: const Key('track_option_album'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.album_outlined,
                      color: _textSecondary,
                    ),
                    title: const Text(
                      'Go to Album',
                      style: TextStyle(color: _textPrimary),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      Navigator.of(context).pushNamed(
                        RouteNames.albumDetails,
                        arguments: track.albumId,
                      );
                    },
                  ),
                if (canEdit && index > 0)
                  ListTile(
                    key: const Key('track_option_move_up'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.arrow_upward_rounded,
                      color: _secondaryBlue,
                    ),
                    title: const Text(
                      'Move Up',
                      style: TextStyle(color: _textPrimary),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      provider.moveTrackInSelectedPlaylist(index, index - 1);
                    },
                  ),
                if (canEdit && index < trackCount - 1)
                  ListTile(
                    key: const Key('track_option_move_down'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.arrow_downward_rounded,
                      color: _secondaryBlue,
                    ),
                    title: const Text(
                      'Move Down',
                      style: TextStyle(color: _textPrimary),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      provider.moveTrackInSelectedPlaylist(index, index + 1);
                    },
                  ),
                if (canEdit)
                  ListTile(
                    key: const Key('track_option_remove'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.remove_circle_outline_rounded,
                      color: Color(0xFFFFB4AB),
                    ),
                    title: const Text(
                      'Remove from Playlist',
                      style: TextStyle(color: Color(0xFFFFB4AB)),
                    ),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      final removed = await provider
                          .removeTrackFromSelectedPlaylist(track.id);
                      if (!context.mounted) return;
                      if (removed) {
                        _refreshLibraryIfAvailable();
                        final messenger = ScaffoldMessenger.of(context);
                        messenger.hideCurrentSnackBar();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Removed "${track.title}" from playlist.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openEditPlaylistSheet(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistDetailsPayload details,
  ) async {
    final updated = await showModalBottomSheet<PlaylistModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) =>
          _EditPlaylistSheet(provider: provider, playlist: details.playlist),
    );
    if (!context.mounted || updated == null) return;
    _refreshLibraryIfAvailable();
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(const SnackBar(content: Text('Playlist updated.')));
  }

  Future<void> _openAddTracksSheet(
    BuildContext context,
    PlaylistProvider provider,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AddTracksSheet(
        provider: provider,
        onTrackAdded: _refreshLibraryIfAvailable,
      ),
    );
  }

  Future<void> _confirmDeletePlaylist(
    BuildContext context,
    PlaylistProvider provider,
    PlaylistModel playlist,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceContainer,
          title: const Text(
            'Delete Playlist?',
            style: TextStyle(color: _textPrimary, fontWeight: FontWeight.w700),
          ),
          content: Text(
            'Are you sure you want to permanently delete "${playlist.title}"?',
            style: const TextStyle(color: _textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('playlist_details_confirm_delete'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF93000A),
                foregroundColor: const Color(0xFFFFDAD6),
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;
    final deleted = await provider.deletePlaylist(playlist.id);
    if (!context.mounted) return;
    if (deleted) {
      _refreshLibraryIfAvailable();
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text('Deleted "${playlist.title}".')),
      );
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    }
  }

  void _refreshLibraryIfAvailable() {
    try {
      final library = context.read<LibraryProvider>();
      if (library.hasLoadedOnce) {
        library.loadLibrary();
      }
    } catch (_) {
      // LibraryProvider is optional in isolated widget tests.
    }
  }
}

InputDecoration _buildSheetInputDecoration(String hint) {
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFFC9C4D6), fontSize: 13.5),
    filled: true,
    fillColor: const Color(0xFF080811),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(
        color: const Color(0xFF484554).withValues(alpha: 0.4),
      ),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(
        color: const Color(0xFF484554).withValues(alpha: 0.4),
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFD0BCFF)),
    ),
  );
}

class _EditPlaylistSheet extends StatefulWidget {
  const _EditPlaylistSheet({required this.provider, required this.playlist});

  final PlaylistProvider provider;
  final PlaylistModel playlist;

  @override
  State<_EditPlaylistSheet> createState() => _EditPlaylistSheetState();
}

class _EditPlaylistSheetState extends State<_EditPlaylistSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late String _visibility;
  String? _selectedArtworkRef;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.playlist.title);
    _descController = TextEditingController(
      text: widget.playlist.description ?? '',
    );
    _visibility = widget.playlist.resolvedVisibility;
    _selectedArtworkRef = widget.playlist.coverUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF484554),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Edit Playlist',
                style: TextStyle(
                  color: Color(0xFFE4E0EE),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('edit_playlist_name_input'),
                controller: _nameController,
                enabled: !_saving,
                style: const TextStyle(color: Color(0xFFE4E0EE)),
                decoration: _buildSheetInputDecoration('Playlist Name'),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) {
                    return 'Playlist name is required.';
                  }
                  if (trimmed.length > 100) {
                    return 'Playlist name must be 100 characters or fewer.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('edit_playlist_description_input'),
                controller: _descController,
                enabled: !_saving,
                minLines: 2,
                maxLines: 4,
                style: const TextStyle(color: Color(0xFFE4E0EE)),
                decoration: _buildSheetInputDecoration(
                  'Description (optional)',
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.length > 300) {
                    return 'Description must be 300 characters or fewer.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      key: const Key('edit_playlist_visibility_private'),
                      label: const Text('Private'),
                      selected: _visibility == 'private',
                      onSelected: _saving
                          ? null
                          : (_) => setState(() => _visibility = 'private'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChoiceChip(
                      key: const Key('edit_playlist_visibility_public'),
                      label: const Text('Public'),
                      selected: _visibility == 'public',
                      onSelected: _saving
                          ? null
                          : (_) => setState(() => _visibility = 'public'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: PlaylistCoverPreset.values.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, index) {
                    final preset = PlaylistCoverPreset.values[index];
                    final selected = _selectedArtworkRef == preset.artworkRef;
                    return ChoiceChip(
                      label: Text(preset.label),
                      selected: selected,
                      onSelected: _saving
                          ? null
                          : (_) => setState(
                              () => _selectedArtworkRef = preset.artworkRef,
                            ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                key: const Key('edit_playlist_save_button'),
                onPressed: _saving ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFD0BCFF),
                  foregroundColor: const Color(0xFF181822),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  _saving ? 'Saving...' : 'Save Changes',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final updated = await widget.provider.updateSelectedPlaylist(
      name: _nameController.text.trim(),
      includeDescription: true,
      description: _descController.text.trim(),
      visibility: _visibility,
      includeArtworkUrl: _selectedArtworkRef != widget.playlist.coverUrl,
      artworkUrl: _selectedArtworkRef,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (updated != null) {
      Navigator.of(context).pop(updated);
    }
  }
}

class _AddTracksSheet extends StatefulWidget {
  const _AddTracksSheet({required this.provider, required this.onTrackAdded});

  final PlaylistProvider provider;
  final VoidCallback onTrackAdded;

  @override
  State<_AddTracksSheet> createState() => _AddTracksSheetState();
}

class _AddTracksSheetState extends State<_AddTracksSheet> {
  final TextEditingController _queryController = TextEditingController();
  List<PlaylistTrackItem> _results = <PlaylistTrackItem>[];
  bool _isSearching = false;
  String? _searchError;
  bool _hasSearched = false;

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _results = <PlaylistTrackItem>[];
        _searchError = null;
        _hasSearched = false;
      });
      return;
    }
    setState(() {
      _isSearching = true;
      _searchError = null;
      _hasSearched = true;
    });
    try {
      final found = await widget.provider.searchTracksToAdd(trimmed);
      if (!mounted) return;
      setState(() {
        _results = found;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searchError = 'Could not search catalogue tracks right now.';
        _isSearching = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final existingIds = widget.provider.selectedTracks.map((t) => t.id).toSet();
    return FractionallySizedBox(
      heightFactor: 0.78,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF484554),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Add Tracks',
              style: TextStyle(
                color: Color(0xFFE4E0EE),
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('add_tracks_search_input'),
                    controller: _queryController,
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(color: Color(0xFFE4E0EE)),
                    onSubmitted: _runSearch,
                    decoration: _buildSheetInputDecoration(
                      'Search catalogue tracks...',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('add_tracks_search_submit'),
                  onPressed: _isSearching
                      ? null
                      : () => _runSearch(_queryController.text),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFD0BCFF),
                    foregroundColor: const Color(0xFF181822),
                  ),
                  child: const Text('Search'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: _isSearching
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFD0BCFF),
                      ),
                    )
                  : _searchError != null
                  ? Center(
                      child: Text(
                        _searchError!,
                        style: const TextStyle(color: Color(0xFFFFB4AB)),
                      ),
                    )
                  : _results.isEmpty
                  ? Center(
                      child: Text(
                        _hasSearched
                            ? 'No matching tracks found.'
                            : 'Search by track title or artist to add songs.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFC9C4D6)),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _results.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final candidate = _results[index];
                        final alreadyAdded = existingIds.contains(candidate.id);
                        final pending = widget.provider.isTrackPending(
                          candidate.id,
                        );
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          tileColor: const Color(0xFF15151E),
                          leading: PlaylistCover(
                            coverUrl: candidate.artworkUrl,
                            size: 42,
                            borderRadius: 8,
                            seedKey: candidate.id,
                          ),
                          title: Text(
                            candidate.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFE4E0EE),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            candidate.artistName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFC9C4D6),
                              fontSize: 12,
                            ),
                          ),
                          trailing: alreadyAdded
                              ? const Chip(label: Text('Added'))
                              : FilledButton(
                                  key: Key('add_track_confirm_${candidate.id}'),
                                  onPressed: pending
                                      ? null
                                      : () async {
                                          final ok = await widget.provider
                                              .addTrackToSelectedPlaylist(
                                                candidate.id,
                                              );
                                          if (ok) {
                                            widget.onTrackAdded();
                                          }
                                          if (mounted) setState(() {});
                                        },
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFFD0BCFF),
                                    foregroundColor: const Color(0xFF181822),
                                  ),
                                  child: Text(pending ? '...' : 'Add'),
                                ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisibilityPill extends StatelessWidget {
  const _VisibilityPill({required this.playlist});

  final PlaylistModel playlist;

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final String label;
    final Color color;

    if (playlist.isAiGenerated) {
      icon = Icons.auto_awesome_rounded;
      label = 'AI';
      color = const Color(0xFFD0BCFF);
    } else if (playlist.isPrivate) {
      icon = Icons.lock_outline_rounded;
      label = 'Private';
      color = const Color(0xFFE4E0EE);
    } else {
      icon = Icons.public_rounded;
      label = 'Public';
      color = const Color(0xFFADC6FF);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF292933).withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
