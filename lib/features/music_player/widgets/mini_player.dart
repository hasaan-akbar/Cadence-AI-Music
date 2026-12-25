import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/playback_state_model.dart';
import '../models/track_model.dart';
import '../providers/player_provider.dart';
import '../providers/queue_provider.dart';

/// Persistent floating Mini Player matching Stitch
/// `cadence_ai_mini_player_context` and `DESIGN.md` (SRS FR-PLAY-05, FR-PLAY-06).
///
/// Automatically binds to the global [PlayerProvider] for active track metadata,
/// artwork, live playback progress, play/pause/next/previous controls, queue
/// shortcut, and tap/swipe-up expansion into the Full Player without duplicating
/// playback logic. Explicit constructor parameters override provider values when
/// needed by isolated screens or tests.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    this.title,
    this.artistName,
    this.albumTitle,
    this.artworkUrl,
    this.isPlaying,
    this.isLoading,
    this.progress,
    this.floating = true,
    this.showQueueButton = true,
    this.onTap,
    this.onPlayPause,
    this.onNext,
    this.onPrevious,
    this.onQueueTap,
  });

  final String? title;
  final String? artistName;
  final String? albumTitle;
  final String? artworkUrl;
  final bool? isPlaying;
  final bool? isLoading;
  final double? progress;
  final bool floating;
  final bool showQueueButton;
  final VoidCallback? onTap;
  final VoidCallback? onPlayPause;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;
  final VoidCallback? onQueueTap;

  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _progressTrack = Color(0xFF34343E);

  /// Opens the interactive Compact Session Controller sheet (inspired by Stitch
  /// `cadence_ai_mini_player_context`) backed strictly by live [PlayerProvider]
  /// and [QueueProvider] state.
  static Future<void> showCompactControllerSheet(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1F1F28),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _CompactSessionControllerSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playerProvider = _watchOptional<PlayerProvider>(context);
    final providerState = playerProvider?.state;
    final activeTrack = providerState?.currentTrack;

    final resolvedTitle = title ?? activeTrack?.title ?? '';
    if (resolvedTitle.isEmpty) {
      return const SizedBox.shrink();
    }

    final resolvedArtist = artistName ?? activeTrack?.artistName ?? '';
    final resolvedAlbum = albumTitle ?? activeTrack?.albumTitle;
    final subtitle = (resolvedAlbum != null && resolvedAlbum.trim().isNotEmpty)
        ? '$resolvedArtist • ${resolvedAlbum.trim()}'
        : resolvedArtist;
    final resolvedArtwork = artworkUrl ?? activeTrack?.artworkUrl;
    final resolvedPlaying =
        isPlaying ?? (providerState?.status.isActive ?? false);
    final resolvedLoading =
        isLoading ?? (providerState?.isLoadingOrBuffering ?? false);
    final resolvedProgress = (progress ?? providerState?.progress ?? 0.0).clamp(
      0.0,
      1.0,
    );

    final VoidCallback resolvedOnTap =
        onTap ?? () => Navigator.of(context).pushNamed(RouteNames.fullPlayer);
    final VoidCallback? resolvedOnPlayPause =
        onPlayPause ??
        (playerProvider != null
            ? () => playerProvider.togglePlayPause()
            : null);
    final VoidCallback? resolvedOnNext =
        onNext ??
        (playerProvider != null ? () => playerProvider.skipToNext() : null);
    final VoidCallback? resolvedOnPrevious =
        onPrevious ??
        (playerProvider != null ? () => playerProvider.skipToPrevious() : null);
    final VoidCallback resolvedOnQueueTap =
        onQueueTap ??
        () => Navigator.of(context).pushNamed(RouteNames.playingQueue);

    final borderRadius = floating
        ? BorderRadius.circular(14)
        : BorderRadius.zero;

    final bar = GestureDetector(
      key: const Key('mini_player_gesture_surface'),
      onVerticalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -220) {
          resolvedOnTap();
        }
      },
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -300) {
          resolvedOnNext?.call();
        } else if (velocity > 300) {
          resolvedOnPrevious?.call();
        }
      },
      onLongPress: playerProvider != null
          ? () => showCompactControllerSheet(context)
          : null,
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          color: _surfaceHigh.withValues(alpha: 0.96),
          borderRadius: borderRadius,
          border: floating
              ? Border.all(color: _borderColor, width: 1)
              : const Border(top: BorderSide(color: _borderColor, width: 1)),
          boxShadow: floating
              ? <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.55),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const Key('mini_player_container'),
              onTap: resolvedOnTap,
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          _ArtworkThumbnail(
                            coverUrl: resolvedArtwork,
                            seedKey: activeTrack?.id.isNotEmpty == true
                                ? activeTrack!.id
                                : resolvedTitle,
                            isPlaying: resolvedPlaying,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        resolvedTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: _textPrimary,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: -0.1,
                                        ),
                                      ),
                                    ),
                                    if (activeTrack?.isLocal == true) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(
                                            0xFFADC6FF,
                                          ).withValues(alpha: 0.16),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: const Text(
                                          'LOCAL',
                                          style: TextStyle(
                                            color: Color(0xFFADC6FF),
                                            fontSize: 8.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.6,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (subtitle.isNotEmpty) ...[
                                  const SizedBox(height: 1.5),
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _textSecondary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (showQueueButton)
                            _CompactIconButton(
                              key: const Key('mini_player_queue'),
                              tooltip: 'Playing Queue',
                              icon: Icons.queue_music_rounded,
                              iconSize: 20,
                              color: _textSecondary,
                              onTap: resolvedOnQueueTap,
                            ),
                          const SizedBox(width: 2),
                          Tooltip(
                            message: resolvedPlaying ? 'Pause' : 'Play',
                            child: Material(
                              color: _primaryContainer,
                              shape: const CircleBorder(),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                key: const Key('mini_player_play_pause'),
                                onTap: resolvedOnPlayPause,
                                child: SizedBox(
                                  width: 40,
                                  height: 40,
                                  child: Center(
                                    child: resolvedLoading
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              color: _onPrimary,
                                            ),
                                          )
                                        : Icon(
                                            resolvedPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            color: _onPrimary,
                                            size: 24,
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (resolvedOnNext != null) ...[
                            const SizedBox(width: 2),
                            _CompactIconButton(
                              key: const Key('mini_player_next'),
                              tooltip: 'Next track',
                              icon: Icons.skip_next_rounded,
                              iconSize: 22,
                              color: _textSecondary,
                              onTap: resolvedOnNext,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    key: const Key('mini_player_progress_bar'),
                    height: 2.5,
                    child: (progress == null && playerProvider != null)
                        ? ValueListenableBuilder<Duration>(
                            valueListenable: playerProvider.positionListenable,
                            builder: (context, pos, _) {
                              final totalMs =
                                  providerState?.duration.inMilliseconds ?? 0;
                              final liveProgress = totalMs > 0
                                  ? (pos.inMilliseconds / totalMs).clamp(
                                      0.0,
                                      1.0,
                                    )
                                  : 0.0;
                              return LinearProgressIndicator(
                                value: liveProgress,
                                backgroundColor: _progressTrack,
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  _primaryViolet,
                                ),
                              );
                            },
                          )
                        : LinearProgressIndicator(
                            value: resolvedProgress,
                            backgroundColor: _progressTrack,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              _primaryViolet,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (!floating) {
      return bar;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: bar,
    );
  }

  static T? _watchOptional<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: true);
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _ArtworkThumbnail extends StatelessWidget {
  const _ArtworkThumbnail({
    required this.coverUrl,
    required this.seedKey,
    required this.isPlaying,
  });

  final String? coverUrl;
  final String seedKey;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PlaylistCover(
            coverUrl: coverUrl,
            size: 44,
            borderRadius: 9,
            seedKey: seedKey,
          ),
          if (isPlaying)
            Positioned(
              right: 2,
              bottom: 2,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: const Color(0xFF0D0D16),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: MiniPlayer._tertiaryGreen,
                    width: 1.5,
                  ),
                ),
                child: Center(
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: const BoxDecoration(
                      color: MiniPlayer._tertiaryGreen,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompactIconButton extends StatelessWidget {
  const _CompactIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.iconSize,
    required this.color,
    this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final double iconSize;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, size: iconSize, color: color),
        ),
      ),
    );
  }
}

/// Interactive Compact Session Controller bottom sheet inspired by Stitch
/// `cadence_ai_mini_player_context` (`#mini-player-focus-card` + Up Next peek).
class _CompactSessionControllerSheet extends StatelessWidget {
  const _CompactSessionControllerSheet();

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    final playerProvider = MiniPlayer._watchOptional<PlayerProvider>(context);
    final queueProvider = MiniPlayer._watchOptional<QueueProvider>(context);
    final playback = playerProvider?.state ?? const PlaybackStateModel();
    final track = playback.currentTrack;

    if (playerProvider == null || track == null) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No active track.',
            style: TextStyle(color: _textSecondary),
          ),
        ),
      );
    }

    final upcoming = _upcomingTracks(queueProvider);
    final totalMs = playback.duration.inMilliseconds;
    final posMs = playback.position.inMilliseconds.clamp(
      0,
      totalMs > 0 ? totalMs : 0,
    );

    return SafeArea(
      child: SingleChildScrollView(
        key: const Key('compact_player_sheet'),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _surfaceVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _surfaceHigh,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      activeTrackColor: _primaryViolet,
                      inactiveTrackColor: _surfaceVariant,
                      thumbColor: _secondaryBlue,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 12,
                      ),
                    ),
                    child: Slider(
                      key: const Key('compact_player_slider'),
                      value: posMs.toDouble(),
                      min: 0,
                      max: totalMs > 0 ? totalMs.toDouble() : 1,
                      onChanged: totalMs > 0
                          ? (v) => playerProvider.seek(
                              Duration(milliseconds: v.round()),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      PlaylistCover(
                        coverUrl: track.artworkUrl,
                        size: 60,
                        borderRadius: 10,
                        seedKey: track.id.isNotEmpty ? track.id : track.title,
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
                                fontFamily: AppFonts.display,
                                color: _textPrimary,
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              track.artistName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            ValueListenableBuilder<Duration>(
                              valueListenable:
                                  playerProvider.positionListenable,
                              builder: (context, pos, _) => Text(
                                '${track.language.displayName} • ${DurationUtils.formatTrackDuration(pos)} / ${DurationUtils.formatTrackDuration(playback.duration)}',
                                style: const TextStyle(
                                  color: _primaryViolet,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: playback.isShuffleEnabled
                            ? 'Shuffle On'
                            : 'Shuffle Off',
                        onPressed: () => playerProvider.toggleShuffle(),
                        icon: Icon(
                          Icons.shuffle_rounded,
                          size: 20,
                          color: playback.isShuffleEnabled
                              ? _primaryViolet
                              : _textSecondary,
                        ),
                      ),
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: _surfaceContainer,
                        child: IconButton(
                          tooltip: 'Previous track',
                          onPressed: () => playerProvider.skipToPrevious(),
                          icon: const Icon(
                            Icons.skip_previous_rounded,
                            color: _textPrimary,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 56,
                        height: 56,
                        child: Material(
                          color: _primaryContainer,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: const Key('compact_player_play_pause'),
                            onTap: () => playerProvider.togglePlayPause(),
                            child: Icon(
                              playback.status == PlaybackStatus.playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 32,
                              color: _onPrimary,
                            ),
                          ),
                        ),
                      ),
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: _surfaceContainer,
                        child: IconButton(
                          tooltip: 'Next track',
                          onPressed: () => playerProvider.skipToNext(),
                          icon: const Icon(
                            Icons.skip_next_rounded,
                            color: _textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: playback.repeatMode.label,
                        onPressed: () => playerProvider.cycleRepeatMode(),
                        icon: Icon(
                          playback.repeatMode == PlayerRepeatMode.one
                              ? Icons.repeat_one_rounded
                              : Icons.repeat_rounded,
                          size: 20,
                          color: playback.repeatMode != PlayerRepeatMode.off
                              ? _primaryViolet
                              : _textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    key: const Key('compact_player_open_full'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).pushNamed(RouteNames.fullPlayer);
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 18,
                            color: _primaryViolet,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'OPEN FULL SCREEN PLAYER',
                            style: TextStyle(
                              color: _textSecondary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (upcoming.isNotEmpty) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(
                    Icons.queue_music_rounded,
                    size: 18,
                    color: _textSecondary,
                  ),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Up Next in Queue',
                      style: TextStyle(
                        color: _textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('compact_player_view_all_queue'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).pushNamed(RouteNames.playingQueue);
                    },
                    child: Text('View All (${queueProvider?.length ?? 0})'),
                  ),
                ],
              ),
              Material(
                color: _surfaceHigh.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: List<Widget>.generate(upcoming.length, (i) {
                    final item = upcoming[i];
                    return ListTile(
                      dense: true,
                      leading: Text(
                        (i + 1).toString().padLeft(2, '0'),
                        style: const TextStyle(
                          color: _primaryViolet,
                          fontWeight: FontWeight.w700,
                          fontFeatures: <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      title: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        item.artistName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: Text(
                        DurationUtils.formatTrackDuration(item.duration),
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        playerProvider.playTrack(item);
                      },
                    );
                  }),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<TrackModel> _upcomingTracks(QueueProvider? queueProvider) {
    if (queueProvider == null || queueProvider.isEmpty) {
      return const <TrackModel>[];
    }
    final nextStart = queueProvider.currentIndex + 1;
    if (nextStart >= queueProvider.length) return const <TrackModel>[];
    return queueProvider.queue
        .sublist(nextStart)
        .take(3)
        .toList(growable: false);
  }
}
