import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../playlists/models/playlist_model.dart';
import '../../playlists/providers/playlist_provider.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/playback_state_model.dart';
import '../models/track_model.dart';
import '../providers/player_provider.dart';
import '../providers/queue_provider.dart';

/// Cadence AI Playing Queue screen (SRS FR-PLAY-04, Screen 31) matching Stitch
/// `cadence_ai_playing_queue` and `DESIGN.md`.
///
/// Manages in-memory playback queue state via [QueueProvider] synchronized with
/// [PlayerProvider] and `MiniPlayer`. Temporary queue state is never persisted
/// automatically; users can explicitly save the queue as a playlist via
/// [PlaylistProvider.createPlaylist] (`POST /api/v1/playlists`).
class PlayingQueueScreen extends StatefulWidget {
  const PlayingQueueScreen({super.key});

  @override
  State<PlayingQueueScreen> createState() => _PlayingQueueScreenState();
}

class _PlayingQueueScreenState extends State<PlayingQueueScreen> {
  static const Color _bgLowest = Color(0xFF0D0D16);
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outlineMuted = Color(0xFF494454);

  bool _showHistory = false;

  @override
  Widget build(BuildContext context) {
    final playerProvider = context.watch<PlayerProvider>();
    final queueProvider = context.watch<QueueProvider>();
    final playback = playerProvider.state;

    // Ensure coordinators are attached when opened in isolation.
    playerProvider.attachCoordinators(queueProvider: queueProvider);

    final activeTrack = playback.currentTrack ?? queueProvider.currentTrack;
    final upcoming = queueProvider.upcomingTracks;
    final previous = queueProvider.previousTracks;
    final hasAnyTracks = activeTrack != null || !queueProvider.isEmpty;
    final totalRemaining = queueProvider.totalRemainingDuration(
      playback.remaining,
    );

    return Scaffold(
      backgroundColor: _surfaceCanvas,
      appBar: _buildAppBar(
        context,
        playerProvider: playerProvider,
        queueProvider: queueProvider,
        hasAnyTracks: hasAnyTracks,
      ),
      body: hasAnyTracks
          ? _buildQueueBody(
              context,
              playerProvider: playerProvider,
              queueProvider: queueProvider,
              playback: playback,
              activeTrack: activeTrack,
              upcoming: upcoming,
              previous: previous,
            )
          : _buildEmptyState(context, queueProvider: queueProvider),
      bottomNavigationBar: hasAnyTracks
          ? _buildBottomStatusPill(
              context,
              playerProvider: playerProvider,
              queueCount: queueProvider.length > 0
                  ? queueProvider.length
                  : (activeTrack != null ? 1 : 0),
              remaining: totalRemaining,
              isShuffleEnabled: playback.isShuffleEnabled,
            )
          : null,
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context, {
    required PlayerProvider playerProvider,
    required QueueProvider queueProvider,
    required bool hasAnyTracks,
  }) {
    return AppBar(
      backgroundColor: _bgLowest.withValues(alpha: 0.90),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      toolbarHeight: 60,
      titleSpacing: 0,
      leading: IconButton(
        key: const Key('playing_queue_dismiss_button'),
        tooltip: 'Close queue',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(
          Icons.keyboard_arrow_down_rounded,
          size: 26,
          color: _textPrimary,
        ),
      ),
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'NOW PLAYING',
            style: TextStyle(
              color: _primaryViolet,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          Text(
            'Cadence AI Playing Queue',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          key: const Key('playing_queue_add_tracks_button'),
          tooltip: 'Add tracks to queue',
          onPressed: () => _openAddTracksSheet(
            context,
            playerProvider: playerProvider,
            queueProvider: queueProvider,
          ),
          icon: const Icon(Icons.playlist_add_rounded, color: _textSecondary),
        ),
        if (hasAnyTracks)
          PopupMenuButton<String>(
            key: const Key('playing_queue_more_button'),
            tooltip: 'Queue options',
            icon: const Icon(Icons.more_vert_rounded, color: _textSecondary),
            color: _surfaceHigh,
            onSelected: (value) async {
              switch (value) {
                case 'full_player':
                  if (!context.mounted) return;
                  await Navigator.of(context).pushNamed(RouteNames.fullPlayer);
                  break;
                case 'save_playlist':
                  if (!context.mounted) return;
                  await _openSaveAsPlaylistDialog(
                    context,
                    queueProvider: queueProvider,
                    activeTrack: playerProvider.state.currentTrack,
                  );
                  break;
                case 'clear':
                  if (!context.mounted) return;
                  await _confirmClearQueue(
                    context,
                    playerProvider: playerProvider,
                    hasUpcoming: queueProvider.upcomingTracks.isNotEmpty,
                  );
                  break;
              }
            },
            itemBuilder: (_) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'full_player',
                child: Text('Open Full Player'),
              ),
              PopupMenuItem<String>(
                value: 'save_playlist',
                child: Text('Save Queue as Playlist'),
              ),
              PopupMenuItem<String>(
                value: 'clear',
                child: Text(
                  'Clear Queue',
                  style: TextStyle(color: Color(0xFFFFB4AB)),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildEmptyState(
    BuildContext context, {
    required QueueProvider queueProvider,
  }) {
    final playerProvider = context.read<PlayerProvider>();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AppEmptyState(
          title: 'Queue is Empty',
          subtitle: 'Play a track or add songs from the catalogue to build your listening queue.',
          icon: Icons.queue_music_rounded,
          action: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                key: const Key('playing_queue_empty_add_button'),
                onPressed: () => _openAddTracksSheet(
                  context,
                  playerProvider: playerProvider,
                  queueProvider: queueProvider,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryViolet,
                  foregroundColor: _onPrimary,
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Tracks'),
              ),
              OutlinedButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Back'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQueueBody(
    BuildContext context, {
    required PlayerProvider playerProvider,
    required QueueProvider queueProvider,
    required PlaybackStateModel playback,
    required TrackModel? activeTrack,
    required List<TrackModel> upcoming,
    required List<TrackModel> previous,
  }) {
    final isLoopingQueue = playback.repeatMode == PlayerRepeatMode.all;
    final statusBadge = playback.status == PlaybackStatus.playing
        ? 'LIVE'
        : (playback.status == PlaybackStatus.paused ? 'PAUSED' : 'READY');

    // Track duplicate IDs cleanly so SliverReorderableList keys stay unique.
    final seenCounts = <String, int>{};
    final upcomingKeys = upcoming
        .map((track) {
          final count = (seenCounts[track.id] ?? 0) + 1;
          seenCounts[track.id] = count;
          return ValueKey<String>('queue_item_${track.id}_$count');
        })
        .toList(growable: false);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildAuxiliaryHeader(
                  context,
                  statusBadge: statusBadge,
                  playerProvider: playerProvider,
                  queueProvider: queueProvider,
                  activeTrack: activeTrack,
                ),
                if (activeTrack != null) ...[
                  const SizedBox(height: 14),
                  _buildNowPlayingCard(
                    context,
                    playerProvider: playerProvider,
                    playback: playback,
                    track: activeTrack,
                  ),
                ],
                const SizedBox(height: 12),
                _buildLoopQueueToggleCard(
                  isLooping: isLoopingQueue,
                  onChanged: (enabled) => playerProvider.setRepeatMode(
                    enabled ? PlayerRepeatMode.all : PlayerRepeatMode.off,
                  ),
                ),
                if (previous.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildPreviousTracksSection(
                    context,
                    previous: previous,
                    playerProvider: playerProvider,
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        upcoming.isEmpty
                            ? 'UP NEXT'
                            : 'UP NEXT (${upcoming.length})',
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                    if (upcoming.length > 1)
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.drag_indicator_rounded,
                            size: 14,
                            color: _textSecondary,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Hold to reorder',
                            style: TextStyle(
                              color: _textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (upcoming.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: Container(
                key: const Key('playing_queue_no_upcoming_card'),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: _surfaceLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF28283F)),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.playlist_play_rounded,
                      size: 30,
                      color: _primaryViolet,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'No upcoming tracks in queue',
                      style: TextStyle(
                        color: _textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Add more songs to keep listening after the current track finishes.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _textSecondary, fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const Key('playing_queue_add_more_button'),
                      onPressed: () => _openAddTracksSheet(
                        context,
                        playerProvider: playerProvider,
                        queueProvider: queueProvider,
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: _primaryContainer.withValues(
                          alpha: 0.25,
                        ),
                        foregroundColor: _primaryViolet,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add Tracks to Queue'),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverReorderableList(
              itemCount: upcoming.length,
              onReorder: (oldLocalIndex, newLocalIndex) {
                var targetLocal = newLocalIndex;
                if (targetLocal > oldLocalIndex) {
                  targetLocal -= 1;
                }
                final offset = queueProvider.currentIndex + 1;
                queueProvider.reorder(
                  offset + oldLocalIndex,
                  offset + targetLocal,
                );
              },
              itemBuilder: (context, localIndex) {
                final track = upcoming[localIndex];
                final actualIndex = queueProvider.currentIndex + 1 + localIndex;
                return Padding(
                  key: upcomingKeys[localIndex],
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildUpcomingTrackTile(
                    context,
                    track: track,
                    displayNumber: localIndex + 1,
                    localIndex: localIndex,
                    actualIndex: actualIndex,
                    playerProvider: playerProvider,
                    queueProvider: queueProvider,
                  ),
                );
              },
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          sliver: SliverToBoxAdapter(
            child: _buildAddTracksFooterCard(
              context,
              playerProvider: playerProvider,
              queueProvider: queueProvider,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAuxiliaryHeader(
    BuildContext context, {
    required String statusBadge,
    required PlayerProvider playerProvider,
    required QueueProvider queueProvider,
    required TrackModel? activeTrack,
  }) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              const Flexible(
                child: Text(
                  'Playing Queue',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    color: _textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _surfaceHigh,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusBadge,
                  style: const TextStyle(
                    color: _primaryViolet,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Material(
          color: _surfaceContainer,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('playing_queue_clear_button'),
            onTap: () => _confirmClearQueue(
              context,
              playerProvider: playerProvider,
              hasUpcoming: queueProvider.upcomingTracks.isNotEmpty,
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                'Clear',
                style: TextStyle(
                  color: _textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Material(
          color: _primaryContainer.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(999),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('playing_queue_save_playlist_button'),
            onTap: () => _openSaveAsPlaylistDialog(
              context,
              queueProvider: queueProvider,
              activeTrack: activeTrack,
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.bookmark_add_outlined,
                    size: 16,
                    color: _primaryViolet,
                  ),
                  SizedBox(width: 5),
                  Text(
                    'Save as Playlist',
                    style: TextStyle(
                      color: _primaryViolet,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNowPlayingCard(
    BuildContext context, {
    required PlayerProvider playerProvider,
    required PlaybackStateModel playback,
    required TrackModel track,
  }) {
    final isPlaying = playback.status.isActive;
    final isLoading = playback.isLoadingOrBuffering;

    return Container(
      key: const Key('playing_queue_now_playing_card'),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.40),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.of(context).pushNamed(RouteNames.fullPlayer),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 5,
                  decoration: BoxDecoration(
                    color: _primaryViolet,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: _primaryViolet.withValues(alpha: 0.65),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            SizedBox(
                              width: 48,
                              height: 48,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  PlaylistCover(
                                    coverUrl: track.artworkUrl,
                                    size: 48,
                                    borderRadius: 10,
                                    seedKey: track.id.isNotEmpty
                                        ? track.id
                                        : track.title,
                                  ),
                                  if (isPlaying)
                                    Container(
                                      decoration: BoxDecoration(
                                        color: _bgLowest.withValues(
                                          alpha: 0.42,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      alignment: Alignment.bottomCenter,
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: const _MiniEqBars(),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          track.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontFamily: AppFonts.display,
                                            color: _textPrimary,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _surfaceVariant,
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                        ),
                                        child: Text(
                                          track.language.displayName
                                              .toUpperCase(),
                                          style: const TextStyle(
                                            color: _tertiaryGreen,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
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
                            const SizedBox(width: 10),
                            Material(
                              color: _primaryViolet,
                              shape: const CircleBorder(),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                key: const Key('playing_queue_play_pause'),
                                onTap: () => playerProvider.togglePlayPause(),
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: Center(
                                    child: isLoading
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              color: _onPrimary,
                                            ),
                                          )
                                        : Icon(
                                            isPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            size: 25,
                                            color: _onPrimary,
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            minHeight: 4,
                            value: playback.progress,
                            backgroundColor: _surfaceVariant,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              _primaryViolet,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              DurationUtils.formatTrackDuration(
                                playback.position,
                              ),
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Text(
                              '-${DurationUtils.formatTrackDuration(playback.remaining)}',
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoopQueueToggleCard({
    required bool isLooping,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.repeat_rounded, size: 17, color: _primaryViolet),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Loop Playing Queue',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          color: _textPrimary,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  isLooping
                      ? 'Queue repeats automatically after the final track'
                      : 'Playback stops after the final queued track',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch(
            key: const Key('playing_queue_loop_switch'),
            value: isLooping,
            activeThumbColor: _textPrimary,
            activeTrackColor: _primaryContainer,
            inactiveTrackColor: _surfaceVariant,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildPreviousTracksSection(
    BuildContext context, {
    required List<TrackModel> previous,
    required PlayerProvider playerProvider,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          InkWell(
            key: const Key('playing_queue_history_toggle'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _showHistory = !_showHistory),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.history_rounded,
                    size: 16,
                    color: _textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Previously Played (${previous.length})',
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    _showHistory
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 20,
                    color: _textSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (_showHistory)
            Column(
              children: List<Widget>.generate(previous.length, (idx) {
                final track = previous[idx];
                return ListTile(
                  dense: true,
                  leading: PlaylistCover(
                    coverUrl: track.artworkUrl,
                    size: 36,
                    borderRadius: 8,
                    seedKey: track.id,
                  ),
                  title: Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _textPrimary, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    track.artistName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _textSecondary, fontSize: 12),
                  ),
                  trailing: Text(
                    DurationUtils.formatTrackDuration(track.duration),
                    style: const TextStyle(color: _textSecondary, fontSize: 12),
                  ),
                  onTap: () => playerProvider.playQueueIndex(idx),
                );
              }),
            ),
        ],
      ),
    );
  }

  Widget _buildUpcomingTrackTile(
    BuildContext context, {
    required TrackModel track,
    required int displayNumber,
    required int localIndex,
    required int actualIndex,
    required PlayerProvider playerProvider,
    required QueueProvider queueProvider,
  }) {
    final subtitleParts = <String>[
      track.artistName,
      if (track.albumTitle?.trim().isNotEmpty == true)
        track.albumTitle!.trim()
      else
        track.language.displayName,
    ];

    return Material(
      color: _surfaceContainer,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('playing_queue_track_${track.id}_$localIndex'),
        onTap: () => playerProvider.playQueueIndex(actualIndex),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  displayNumber.toString().padLeft(2, '0'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PlaylistCover(
                coverUrl: track.artworkUrl,
                size: 42,
                borderRadius: 8,
                seedKey: track.id.isNotEmpty ? track.id : track.title,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.display,
                        color: _textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                DurationUtils.formatTrackDuration(track.duration),
                style: const TextStyle(
                  color: _textSecondary,
                  fontSize: 12,
                  fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
              IconButton(
                key: Key('playing_queue_track_menu_${track.id}_$localIndex'),
                tooltip: 'Track options',
                visualDensity: VisualDensity.compact,
                onPressed: () => _openTrackOptionsSheet(
                  context,
                  track: track,
                  actualIndex: actualIndex,
                  canMoveUp: localIndex > 0,
                  canMoveDown:
                      localIndex + 1 < queueProvider.upcomingTracks.length,
                  playerProvider: playerProvider,
                  queueProvider: queueProvider,
                ),
                icon: const Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: _textSecondary,
                ),
              ),
              ReorderableDragStartListener(
                index: localIndex,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Icon(
                    Icons.drag_handle_rounded,
                    size: 20,
                    color: _textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAddTracksFooterCard(
    BuildContext context, {
    required PlayerProvider playerProvider,
    required QueueProvider queueProvider,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF28283F)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 14,
                      color: _primaryViolet,
                    ),
                    SizedBox(width: 5),
                    Text(
                      'QUEUE CURATION',
                      style: TextStyle(
                        color: _primaryViolet,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 4),
                Text(
                  'Add More Tracks',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    color: _textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Search the Cadence catalogue and append tracks to your queue.',
                  style: TextStyle(color: _textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            key: const Key('playing_queue_footer_add_button'),
            onPressed: () => _openAddTracksSheet(
              context,
              playerProvider: playerProvider,
              queueProvider: queueProvider,
            ),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryViolet,
              foregroundColor: _onPrimary,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomStatusPill(
    BuildContext context, {
    required PlayerProvider playerProvider,
    required int queueCount,
    required Duration remaining,
    required bool isShuffleEnabled,
  }) {
    final trackLabel =
        '$queueCount track${queueCount == 1 ? '' : 's'} in queue';
    final remainingLabel = '${_formatRemainingSummary(remaining)} remaining';

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Container(
          key: const Key('playing_queue_status_pill'),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _surfaceHigh.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF28283F)),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.48),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(
                Icons.queue_music_rounded,
                size: 20,
                color: _primaryViolet,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trackLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      remainingLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: isShuffleEnabled ? _primaryViolet : _surfaceContainer,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('playing_queue_shuffle_all_button'),
                  onTap: () => playerProvider.toggleShuffle(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.shuffle_rounded,
                          size: 17,
                          color: isShuffleEnabled ? _onPrimary : _textPrimary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isShuffleEnabled ? 'Shuffled' : 'Shuffle All',
                          style: TextStyle(
                            color: isShuffleEnabled ? _onPrimary : _textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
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
      ),
    );
  }

  Future<void> _openTrackOptionsSheet(
    BuildContext context, {
    required TrackModel track,
    required int actualIndex,
    required bool canMoveUp,
    required bool canMoveDown,
    required PlayerProvider playerProvider,
    required QueueProvider queueProvider,
  }) async {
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
                const SizedBox(height: 12),
                ListTile(
                  key: const Key('queue_option_play_now'),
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
                    playerProvider.playQueueIndex(actualIndex);
                  },
                ),
                if (canMoveUp)
                  ListTile(
                    key: const Key('queue_option_move_next'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.vertical_align_top_rounded,
                      color: _textSecondary,
                    ),
                    title: const Text(
                      'Move to Play Next',
                      style: TextStyle(color: _textPrimary),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      queueProvider.reorder(
                        actualIndex,
                        queueProvider.currentIndex + 1,
                      );
                      _showSnack(
                        context,
                        'Moved "${track.title}" to Play Next.',
                      );
                    },
                  ),
                if (canMoveDown)
                  ListTile(
                    key: const Key('queue_option_move_down'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.arrow_downward_rounded,
                      color: _textSecondary,
                    ),
                    title: const Text(
                      'Move Down',
                      style: TextStyle(color: _textPrimary),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      queueProvider.reorder(actualIndex, actualIndex + 1);
                    },
                  ),
                if (track.artistId.isNotEmpty)
                  ListTile(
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
                ListTile(
                  key: const Key('queue_option_remove'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.remove_circle_outline_rounded,
                    color: Color(0xFFFFB4AB),
                  ),
                  title: const Text(
                    'Remove from Queue',
                    style: TextStyle(color: Color(0xFFFFB4AB)),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    queueProvider.removeAt(actualIndex);
                    _showSnack(
                      context,
                      'Removed "${track.title}" from queue.',
                      action: SnackBarAction(
                        label: 'Undo',
                        onPressed: () => queueProvider.addToQueue(track),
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

  Future<void> _confirmClearQueue(
    BuildContext context, {
    required PlayerProvider playerProvider,
    required bool hasUpcoming,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceContainer,
          title: const Text(
            'Clear Playing Queue?',
            style: TextStyle(color: _textPrimary),
          ),
          content: Text(
            hasUpcoming
                ? 'Choose whether to clear only upcoming tracks or clear the entire queue and stop playback.'
                : 'This will clear the active track from the queue and stop playback.',
            style: const TextStyle(color: _textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            if (hasUpcoming)
              TextButton(
                key: const Key('confirm_clear_upcoming_button'),
                onPressed: () async {
                  Navigator.of(dialogContext).pop();
                  await playerProvider.clearPlaybackQueue(keepCurrent: true);
                  if (!context.mounted) return;
                  _showSnack(context, 'Cleared upcoming tracks from queue.');
                },
                child: const Text('Clear Up Next'),
              ),
            FilledButton(
              key: const Key('confirm_clear_all_button'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF93000A),
                foregroundColor: const Color(0xFFFFDAD6),
              ),
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await playerProvider.clearPlaybackQueue(keepCurrent: false);
                if (!context.mounted) return;
                _showSnack(context, 'Playing queue cleared.');
              },
              child: const Text('Clear All'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openSaveAsPlaylistDialog(
    BuildContext context, {
    required QueueProvider queueProvider,
    required TrackModel? activeTrack,
  }) async {
    final playlistProvider = _readOptional<PlaylistProvider>(context);
    final authProvider = _readOptional<AuthProvider>(context);
    final signedIn =
        (authProvider?.isAuthenticated ?? false) ||
        (playlistProvider?.isAuthenticated ?? false) ||
        playlistProvider?.readAccessToken != null;

    if (playlistProvider == null || !signedIn) {
      _showSnack(
        context,
        'Sign in to save your queue as a personal playlist.',
        action: SnackBarAction(
          label: 'Sign In',
          onPressed: () => Navigator.of(context).pushNamed(RouteNames.signIn),
        ),
      );
      return;
    }

    final trackIds = <String>[
      for (final track in queueProvider.queue)
        if (track.id.isNotEmpty) track.id,
      if (queueProvider.isEmpty &&
          activeTrack != null &&
          activeTrack.id.isNotEmpty)
        activeTrack.id,
    ];
    if (trackIds.isEmpty) {
      _showSnack(
        context,
        'Add at least one track before saving as a playlist.',
      );
      return;
    }

    final created = await showDialog<PlaylistModel?>(
      context: context,
      builder: (_) => _SaveQueueAsPlaylistDialog(
        playlistProvider: playlistProvider,
        trackIds: trackIds,
      ),
    );
    if (!context.mounted || created == null) return;
    _readOptional<LibraryProvider>(context)?.registerCreatedPlaylist(
      id: created.id,
      title: created.title,
      artworkUrl: created.coverUrl,
      visibility: created.visibility ?? 'private',
      trackCount: created.trackCount ?? created.trackIds.length,
      totalDurationSeconds: created.totalDurationSeconds,
      isAiGenerated: created.isAiGenerated,
      createdAt: created.createdAt,
    );
    _showSnack(
      context,
      'Saved "${created.title}" (${created.trackCount} tracks).',
      action: SnackBarAction(
        label: 'Open',
        onPressed: () =>
            Navigator.of(context)
                .pushNamed(RouteNames.playlistDetails, arguments: created.id),
      ),
    );
  }

  Future<void> _openAddTracksSheet(
    BuildContext context, {
    required PlayerProvider playerProvider,
    required QueueProvider queueProvider,
  }) async {
    final playlistProvider = _readOptional<PlaylistProvider>(context);
    if (playlistProvider == null) {
      _showSnack(context, 'Catalogue search is unavailable right now.');
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AddTracksToQueueSheet(
        playlistProvider: playlistProvider,
        playerProvider: playerProvider,
        queueProvider: queueProvider,
        onFeedback: (msg) {
          if (mounted) _showSnack(context, msg);
        },
      ),
    );
  }

  String _formatRemainingSummary(Duration duration) {
    final totalMinutes = (duration.inSeconds / 60).ceil();
    if (totalMinutes <= 0) return '0 min';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (hours > 0) {
      return mins > 0 ? '$hours hr $mins min' : '$hours hr';
    }
    return '$mins min';
  }

  void _showSnack(
    BuildContext context,
    String message, {
    SnackBarAction? action,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message), action: action));
  }

  static T? _readOptional<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _SaveQueueAsPlaylistDialog extends StatefulWidget {
  const _SaveQueueAsPlaylistDialog({
    required this.playlistProvider,
    required this.trackIds,
  });

  final PlaylistProvider playlistProvider;
  final List<String> trackIds;

  @override
  State<_SaveQueueAsPlaylistDialog> createState() =>
      _SaveQueueAsPlaylistDialogState();
}

class _SaveQueueAsPlaylistDialogState
    extends State<_SaveQueueAsPlaylistDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  String _visibility = 'private';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: 'Queued Mix');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final created = await widget.playlistProvider.createPlaylist(
      name: _nameController.text.trim(),
      visibility: _visibility,
      trackIds: widget.trackIds,
    );
    if (!mounted) return;
    if (created != null) {
      Navigator.of(context).pop(created);
    } else {
      setState(() {
        _saving = false;
        _error =
            widget.playlistProvider.errorMessage ??
            'Could not save playlist right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _PlayingQueueScreenState._surfaceContainer,
      title: const Text(
        'Save Queue as Playlist',
        style: TextStyle(color: _PlayingQueueScreenState._textPrimary),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Creates a new playlist with ${widget.trackIds.length} queued track${widget.trackIds.length == 1 ? '' : 's'}.',
                style: const TextStyle(
                  color: _PlayingQueueScreenState._textSecondary,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('save_queue_playlist_name_field'),
                controller: _nameController,
                enabled: !_saving,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Playlist name',
                  hintText: 'Enter playlist title',
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.length < 2) {
                    return 'Name must be at least 2 characters.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: 'private',
                    label: Text('Private'),
                    icon: Icon(Icons.lock_outline_rounded, size: 16),
                  ),
                  ButtonSegment<String>(
                    value: 'public',
                    label: Text('Public'),
                    icon: Icon(Icons.public_rounded, size: 16),
                  ),
                ],
                selected: <String>{_visibility},
                onSelectionChanged: _saving
                    ? null
                    : (selection) {
                        if (selection.isNotEmpty) {
                          setState(() => _visibility = selection.first);
                        }
                      },
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFFFB4AB),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('save_queue_confirm_button'),
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

class _AddTracksToQueueSheet extends StatefulWidget {
  const _AddTracksToQueueSheet({
    required this.playlistProvider,
    required this.playerProvider,
    required this.queueProvider,
    required this.onFeedback,
  });

  final PlaylistProvider playlistProvider;
  final PlayerProvider playerProvider;
  final QueueProvider queueProvider;
  final ValueChanged<String> onFeedback;

  @override
  State<_AddTracksToQueueSheet> createState() => _AddTracksToQueueSheetState();
}

class _AddTracksToQueueSheetState extends State<_AddTracksToQueueSheet> {
  final TextEditingController _queryController = TextEditingController();
  List<PlaylistTrackItem> _results = const <PlaylistTrackItem>[];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_search(''));
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.playlistProvider.searchTracksToAdd(query);
      if (!mounted) return;
      setState(() {
        _results = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Unable to search tracks right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
        child: SizedBox(
          height: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _PlayingQueueScreenState._outlineMuted,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Add Tracks to Queue',
                style: TextStyle(
                  color: _PlayingQueueScreenState._textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('queue_add_tracks_search_field'),
                controller: _queryController,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search songs or artists',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: () => _search(_queryController.text.trim()),
                  ),
                ),
                onSubmitted: (value) => _search(value.trim()),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFFFB4AB)),
                        ),
                      )
                    : _results.isEmpty
                    ? const Center(
                        child: Text(
                          'No matching tracks found.',
                          style: TextStyle(
                            color: _PlayingQueueScreenState._textSecondary,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _results.length,
                        itemBuilder: (context, idx) {
                          final item = _results[idx];
                          final track = item.toTrackModel();
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: PlaylistCover(
                              coverUrl: item.artworkUrl,
                              size: 40,
                              borderRadius: 8,
                              seedKey: item.id,
                            ),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _PlayingQueueScreenState._textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              item.artistName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _PlayingQueueScreenState._textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            trailing: IconButton(
                              key: Key('queue_append_track_${item.id}'),
                              tooltip: 'Append to queue',
                              icon: const Icon(
                                Icons.add_circle_outline_rounded,
                                color: _PlayingQueueScreenState._primaryViolet,
                              ),
                              onPressed: () {
                                if (widget.playerProvider.state.currentTrack ==
                                    null) {
                                  unawaited(
                                    widget.playerProvider.playTrack(
                                      track,
                                      queue: <TrackModel>[track],
                                    ),
                                  );
                                } else {
                                  widget.queueProvider.addToQueue(track);
                                }
                                widget.onFeedback(
                                  'Added "${track.title}" to queue.',
                                );
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniEqBars extends StatelessWidget {
  const _MiniEqBars();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Container(
          width: 3,
          height: 11,
          decoration: BoxDecoration(
            color: _PlayingQueueScreenState._primaryViolet,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          width: 3,
          height: 17,
          decoration: BoxDecoration(
            color: _PlayingQueueScreenState._primaryViolet,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          width: 3,
          height: 8,
          decoration: BoxDecoration(
            color: _PlayingQueueScreenState._primaryViolet,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: _PlayingQueueScreenState._primaryViolet,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}
