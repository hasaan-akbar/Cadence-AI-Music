import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/cadence_logo_widget.dart';
import '../../../shared/enums/playback_status.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../local_music/providers/local_music_provider.dart';
import '../../lyrics/providers/lyrics_provider.dart';
import '../../playlists/models/playlist_model.dart';
import '../../playlists/providers/playlist_provider.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/playback_state_model.dart';
import '../models/track_model.dart';
import '../providers/player_provider.dart';
import '../providers/queue_provider.dart';
import '../widgets/playback_options.dart';
import '../widgets/player_background.dart';
import '../widgets/player_controls.dart';
import '../widgets/player_progress_bar.dart';
import '../widgets/player_track_info.dart';
import '../widgets/volume_control.dart';

/// Visual presentation mode for the consolidated Cadence AI player
/// (SRS Screen 18 Full Player consolidated with Screen 27 Full Player Context /
/// Now Playing). Both modes share the exact same [PlayerProvider] session.
enum PlayerPresentationMode { nowPlaying, studio }

/// Consolidated Cadence AI Full Player & Now Playing interface (SRS FR-PLAY-01..08,
/// Screen 18 + Screen 27) matching Stitch `cadence_ai_now_playing_player`,
/// `cadence_ai_full_player`, and `DESIGN.md`.
class FullPlayerScreen extends StatefulWidget {
  const FullPlayerScreen({
    super.key,
    this.presentationMode = PlayerPresentationMode.nowPlaying,
  });

  final PlayerPresentationMode presentationMode;

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  static const Color _bgLowest = Color(0xFF0D0D16);
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _tertiaryFixed = Color(0xFF6BFF8F);
  static const Color _onPrimaryDark = Color(0xFF181822);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);
  static const Color _outlineMuted = Color(0xFF494454);

  bool _isLikeBusy = false;
  bool? _localLikedOverride;
  String? _localLikedTrackId;

  Future<void> _requestLiveSpectrumPermission(
    BuildContext context,
    PlayerProvider playerProvider,
  ) async {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceContainer,
        title: const Text(
          'Enable Live Audio Spectrum',
          style: TextStyle(color: _textPrimary, fontSize: 17),
        ),
        content: const Text(
          'Android requires audio analysis permission to read frequency '
          'spectrum data from the active playback session.\n\n'
          'Cadence AI analyzes local playback output in memory only — no '
          'microphone audio is ever recorded, saved, or uploaded. Music '
          'playback continues normally if you decline.',
          style: TextStyle(color: _textSecondary, fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Not Now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (proceed != true || !mounted) return;

    final permissionService = PermissionService();
    final status = await permissionService.requestPermissionStatus(
      AppPermissionType.microphone,
    );
    if (!mounted) return;
    if (status == AppPermissionStatus.granted) {
      await playerProvider.visualizerService.refreshPermissionAndAttach();
    } else if (status == AppPermissionStatus.permanentlyDenied) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Audio analysis permission is disabled in system settings.',
          ),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: () => permissionService.openAppSettings(),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final playerProvider = context.watch<PlayerProvider>();
    final queueProvider = _watchOptional<QueueProvider>(context);
    final lyricsProvider = _watchOptional<LyricsProvider>(context);
    final libraryProvider = _watchOptional<LibraryProvider>(context);
    final localMusicProvider = _watchOptional<LocalMusicProvider>(context);
    final authProvider = _watchOptional<AuthProvider>(context);
    final playback = playerProvider.state;
    final track = playback.currentTrack;

    // Ensure coordinators are attached when screen is opened in isolation.
    playerProvider.attachCoordinators(
      queueProvider: queueProvider,
      lyricsProvider: lyricsProvider,
    );

    if (track != null && _localLikedTrackId != track.id) {
      _localLikedTrackId = track.id;
      _localLikedOverride = null;
    }

    final isLiked = track == null
        ? false
        : (track.isLocal
              ? (localMusicProvider?.isFavorite(track.id) ?? false)
              : (_localLikedOverride ??
                    (libraryProvider?.isTrackLiked(track.id) ?? false)));

    return Scaffold(
      backgroundColor: _surfaceCanvas,
      appBar: _buildAppBar(
        context,
        playerProvider: playerProvider,
        track: track,
        authProvider: authProvider,
      ),
      body: PlayerBackground(
        child: SafeArea(
          top: false,
          child: track == null
              ? _buildEmptyPlayerState(context)
              : _buildActivePlayerBody(
                  context,
                  playerProvider: playerProvider,
                  playback: playback,
                  track: track,
                  queueProvider: queueProvider,
                  lyricsProvider: lyricsProvider,
                  isLiked: isLiked,
                ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context, {
    required PlayerProvider playerProvider,
    required TrackModel? track,
    required AuthProvider? authProvider,
  }) {
    final userName = authProvider?.user?.displayName.trim() ?? '';
    final userInitial = userName.isNotEmpty ? userName[0].toUpperCase() : null;

    return AppBar(
      backgroundColor: _bgLowest.withValues(alpha: 0.88),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      toolbarHeight: 60,
      titleSpacing: 0,
      leading: IconButton(
        key: const Key('full_player_dismiss_button'),
        tooltip: 'Close player',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(
          Icons.keyboard_arrow_down_rounded,
          size: 26,
          color: _textPrimary,
        ),
      ),
      title: const Row(
        children: [
          CadenceLogoWidget(
            width: 28,
            height: 28,
            showFrame: true,
            borderRadius: 8,
            padding: EdgeInsets.all(1),
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Now Playing',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ],
      ),
      actions: [
        if (track != null)
          IconButton(
            key: const Key('full_player_more_button'),
            tooltip: 'More options',
            onPressed: () =>
                _openMoreOptionsSheet(context, playerProvider, track),
            icon: const Icon(Icons.more_vert_rounded, color: _textSecondary),
          ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Tooltip(
            message: 'Profile',
            child: InkWell(
              key: const Key('full_player_profile_button'),
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).pushNamed(RouteNames.profile),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _surfaceHigh,
                  border: Border.all(color: _outline.withValues(alpha: 0.35)),
                ),
                alignment: Alignment.center,
                child: userInitial != null
                    ? Text(
                        userInitial,
                        style: const TextStyle(
                          color: _primaryViolet,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : const Icon(
                        Icons.person_outline_rounded,
                        size: 18,
                        color: _textSecondary,
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyPlayerState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AppEmptyState(
          title: 'Nothing Playing',
          subtitle: 'Choose a track from Home, Search, or your Playlists to begin listening.',
          icon: Icons.music_note_rounded,
          showBrandLogo: true,
          action: FilledButton(
            onPressed: () => Navigator.of(context).maybePop(),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryViolet,
              foregroundColor: _onPrimaryDark,
            ),
            child: const Text('Browse Music'),
          ),
        ),
      ),
    );
  }

  Widget _buildActivePlayerBody(
    BuildContext context, {
    required PlayerProvider playerProvider,
    required PlaybackStateModel playback,
    required TrackModel track,
    required QueueProvider? queueProvider,
    required LyricsProvider? lyricsProvider,
    required bool isLiked,
  }) {
    final sourceLabel = _resolveSourceContextLabel(
      playback: playback,
      track: track,
      queueProvider: queueProvider,
    );
    final showCenterStatus =
        playback.isLoadingOrBuffering ||
        playback.status == PlaybackStatus.error;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildContextAndStatusBar(
            sourceLabel: sourceLabel,
            status: playback.status,
            isLocal: track.isLocal,
          ),
          if (playback.status == PlaybackStatus.error &&
              playback.errorMessage != null) ...[
            const SizedBox(height: 10),
            _buildErrorBanner(
              playback.errorMessage!,
              onRetry: () => playerProvider.playTrack(track),
            ),
          ],
          const SizedBox(height: 12),
          _buildArtworkShowcase(
            track: track,
            playback: playback,
            queueProvider: queueProvider,
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: PlayerTrackInfo(
                  title: track.title,
                  artistName: track.artistName,
                  albumTitle: track.albumTitle,
                  attributionLabel: track.sourceAttributionBadge,
                  onAttributionTap: track.sourceAttributionBadge != null
                      ? () => _openTrackCreditsSheet(context, track)
                      : null,
                  onArtistTap: track.artistId.isNotEmpty
                      ? () => Navigator.of(context).pushNamed(
                          RouteNames.artistProfile,
                          arguments: track.artistId,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              _CircleIconAction(
                key: const Key('full_player_like_button'),
                tooltip: isLiked ? 'Unlike song' : 'Like song',
                icon: isLiked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                iconColor: isLiked ? _primaryViolet : _textPrimary,
                backgroundColor: isLiked ? _surfaceHigh : _surfaceContainer,
                onTap: _isLikeBusy
                    ? null
                    : () => _handleToggleLike(context, playerProvider, track),
              ),
              const SizedBox(width: 6),
              _CircleIconAction(
                key: const Key('full_player_add_queue_button'),
                tooltip: 'Add to playlist or queue',
                icon: Icons.playlist_add_rounded,
                iconColor: _textSecondary,
                backgroundColor: _surfaceContainer,
                onTap: () => _openAddToPlaylistOrQueueSheet(
                  context,
                  track: track,
                  queueProvider: queueProvider,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[
              playerProvider.positionListenable,
              playerProvider.bufferedPositionListenable,
            ]),
            builder: (context, _) => PlayerProgressBar(
              position: playerProvider.positionListenable.value,
              duration: playback.duration,
              bufferedPosition: playerProvider.bufferedPositionListenable.value,
              waveformSeed: track.id.isNotEmpty ? track.id : track.title,
              visualizerBands: playerProvider.visualizerService.bandsListenable,
              visualizerService: playerProvider.visualizerService,
              isPlaying: playback.status == PlaybackStatus.playing,
              statusLabel: showCenterStatus
                  ? _statusLabel(playback.status)
                  : null,
              enclosed:
                  widget.presentationMode == PlayerPresentationMode.studio,
              onSeek: (pos) => playerProvider.seek(pos),
              onRequestLiveSpectrum: () =>
                  _requestLiveSpectrumPermission(context, playerProvider),
            ),
          ),
          const SizedBox(height: 12),
          PlayerControls(
            isPlaying: playback.status.isActive,
            isLoading: playback.isLoadingOrBuffering,
            isShuffleEnabled: playback.isShuffleEnabled,
            repeatMode: playback.repeatMode,
            onShuffleTap: () => playerProvider.toggleShuffle(),
            onPrevious: () => playerProvider.skipToPrevious(),
            onPlayPause: () => playerProvider.togglePlayPause(),
            onNext: () => playerProvider.skipToNext(),
            onRepeatTap: () => playerProvider.cycleRepeatMode(),
          ),
          const SizedBox(height: 16),
          PlaybackOptions(
            queueCount: queueProvider?.length ?? 0,
            onLyricsTap: () => Navigator.of(context)
                .pushNamed(RouteNames.synchronizedLyrics, arguments: track.id),
            onEqualizerTap: () =>
                Navigator.of(context).pushNamed(RouteNames.equalizer),
            onQueueTap: () =>
                Navigator.of(context).pushNamed(RouteNames.playingQueue),
            onShareTap: () => _shareTrack(context, track),
          ),
          const SizedBox(height: 16),
          _buildLyricsPreviewCard(
            context,
            track: track,
            playback: playback,
            lyricsProvider: lyricsProvider,
          ),
          const SizedBox(height: 14),
          VolumeControl(
            volume: playback.volume,
            isMuted: playback.isMuted,
            onChanged: (value) => playerProvider.setVolume(value),
            onToggleMute: () => playerProvider.toggleMute(),
          ),
        ],
      ),
    );
  }

  Widget _buildContextAndStatusBar({
    required String sourceLabel,
    required PlaybackStatus status,
    bool isLocal = false,
  }) {
    final isPlaying = status == PlaybackStatus.playing;
    final dotColor = switch (status) {
      PlaybackStatus.playing => _tertiaryFixed,
      PlaybackStatus.loading || PlaybackStatus.buffering => _primaryViolet,
      PlaybackStatus.error => const Color(0xFFFFB4AB),
      _ => _outline,
    };

    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Icon(
                isLocal
                    ? Icons.smartphone_rounded
                    : Icons.auto_awesome_rounded,
                size: 15,
                color: isLocal ? _secondaryBlue : _primaryViolet,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'PLAYING FROM ${sourceLabel.toUpperCase()}',
                  key: const Key('now_playing_context_label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (isLocal) ...[
          const SizedBox(width: 6),
          Container(
            key: const Key('now_playing_local_source_badge'),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _secondaryBlue.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _secondaryBlue.withValues(alpha: 0.4),
              ),
            ),
            child: const Text(
              'LOCAL',
              style: TextStyle(
                color: _secondaryBlue,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ],
        const SizedBox(width: 8),
        Container(
          key: const Key('now_playing_status_pill'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                  boxShadow: isPlaying
                      ? <BoxShadow>[
                          BoxShadow(
                            color: dotColor.withValues(alpha: 0.75),
                            blurRadius: 6,
                          ),
                        ]
                      : null,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                isPlaying ? Icons.volume_up_rounded : Icons.headphones_rounded,
                size: 13,
                color: _textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                _statusLabel(status),
                style: const TextStyle(
                  color: _textPrimary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildArtworkShowcase({
    required TrackModel track,
    required PlaybackStateModel playback,
    required QueueProvider? queueProvider,
  }) {
    final queuePill = (queueProvider != null && queueProvider.length > 1)
        ? 'Track ${queueProvider.currentIndex + 1} of ${queueProvider.length}'
        : _statusLabel(playback.status);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 310),
        child: AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 30,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PlaylistCover(
                        coverUrl: track.artworkUrl,
                        size: constraints.maxWidth,
                        borderRadius: 18,
                        seedKey: track.id.isNotEmpty ? track.id : track.title,
                      ),
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: <Color>[
                                _bgLowest.withValues(alpha: 0.58),
                                Colors.transparent,
                                Colors.transparent,
                              ],
                              stops: const <double>[0.0, 0.42, 1.0],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _bgLowest.withValues(alpha: 0.80),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.graphic_eq_rounded,
                                size: 13,
                                color: _tertiaryGreen,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                track.language.displayName,
                                style: const TextStyle(
                                  color: _textPrimary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 12,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _bgLowest.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _MiniSignalBars(
                                active:
                                    playback.status == PlaybackStatus.playing,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                queuePill,
                                style: const TextStyle(
                                  color: _textSecondary,
                                  fontSize: 10.5,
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
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildLyricsPreviewCard(
    BuildContext context, {
    required TrackModel track,
    required PlaybackStateModel playback,
    required LyricsProvider? lyricsProvider,
  }) {
    final lyrics = lyricsProvider?.lyrics;
    final hasTrackLyrics =
        lyrics != null && lyrics.trackId == track.id && lyrics.lines.isNotEmpty;
    final activeIdx = lyricsProvider?.activeLineIndex ?? -1;

    String primaryLine;
    String secondaryLine;
    if (hasTrackLyrics) {
      final safeIdx = activeIdx.clamp(0, lyrics.lines.length - 1);
      primaryLine = lyrics.lines[safeIdx].text;
      secondaryLine = safeIdx + 1 < lyrics.lines.length
          ? lyrics.lines[safeIdx + 1].text
          : 'Tap to open synchronized lyrics & editor.';
    } else {
      primaryLine = 'Open Lyrics & Roman Transliteration';
      secondaryLine =
          'Generate, synchronize, or edit lyrics for "${track.title}".';
    }

    return Material(
      color: _surfaceHigh.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('full_player_lyrics_preview_card'),
        onTap: () =>
            Navigator.of(context)
                .pushNamed(RouteNames.synchronizedLyrics, arguments: track.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.mic_none_rounded,
                    size: 16,
                    color: _primaryViolet,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      hasTrackLyrics ? 'SYNCHRONIZED LYRICS' : 'LYRICS',
                      style: const TextStyle(
                        color: _primaryViolet,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.open_in_full_rounded,
                    size: 18,
                    color: _textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                primaryLine,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 18.5,
                  fontWeight: FontWeight.w700,
                  height: 1.28,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                secondaryLine,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textSecondary.withValues(alpha: 0.48),
                  fontSize: 16.5,
                  fontWeight: FontWeight.w600,
                  height: 1.28,
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  height: 4,
                  width: double.infinity,
                  color: _surfaceVariant,
                  alignment: Alignment.centerLeft,
                  child: ValueListenableBuilder<Duration>(
                    valueListenable:
                        context.read<PlayerProvider>().positionListenable,
                    builder: (context, pos, child) {
                      final totalMs = playback.duration.inMilliseconds;
                      final factor = totalMs > 0
                          ? (pos.inMilliseconds / totalMs).clamp(0.0, 1.0)
                          : 0.0;
                      return FractionallySizedBox(
                        widthFactor: factor,
                        child: child,
                      );
                    },
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: <Color>[
                            _primaryViolet,
                            _tertiaryGreen,
                            _secondaryBlue,
                          ],
                        ),
                      ),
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

  Widget _buildErrorBanner(String message, {required VoidCallback onRetry}) {
    return Container(
      key: const Key('full_player_error_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF331D24),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFFFB4AB).withValues(alpha: 0.35),
        ),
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
              message,
              style: const TextStyle(color: _textPrimary, fontSize: 12.5),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }

  Future<void> _handleToggleLike(
    BuildContext context,
    PlayerProvider playerProvider,
    TrackModel track,
  ) async {
    if (track.isLocal) {
      final localMusic = _readOptional<LocalMusicProvider>(context);
      if (localMusic != null) {
        final nowFav = await localMusic.toggleFavorite(track.id);
        if (!context.mounted) return;
        _showSnack(
          context,
          nowFav
              ? 'Saved "${track.title}" to Local Favorites.'
              : 'Removed "${track.title}" from Local Favorites.',
        );
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Local songs are stored in your on-device Local Music Library.',
          ),
        ),
      );
      return;
    }
    final auth = _readOptional<AuthProvider>(context);
    final signedIn =
        (auth?.isAuthenticated ?? false) ||
        playerProvider.readAccessToken != null;
    if (!signedIn) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Sign in to save liked songs to your library.'),
          action: SnackBarAction(
            label: 'Sign In',
            onPressed: () => Navigator.of(context).pushNamed(RouteNames.signIn),
          ),
        ),
      );
      return;
    }

    setState(() => _isLikeBusy = true);
    final result = await playerProvider.toggleCurrentTrackLike();
    if (!context.mounted) return;
    setState(() {
      _isLikeBusy = false;
      if (result != null) {
        _localLikedOverride = result;
      }
    });
    if (result != null) {
      final library = _readOptional<LibraryProvider>(context);
      if (library != null && library.hasLoadedOnce) {
        library.loadLibrary();
      }
      _showSnack(
        context,
        result
            ? 'Saved "${track.title}" to Liked Songs.'
            : 'Removed from Liked Songs.',
      );
    }
  }

  Future<void> _openAddToPlaylistOrQueueSheet(
    BuildContext context, {
    required TrackModel track,
    required QueueProvider? queueProvider,
  }) async {
    final playlistProvider = _readOptional<PlaylistProvider>(context);
    final authProvider = _readOptional<AuthProvider>(context);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AddToPlaylistOrQueueSheet(
        track: track,
        queueProvider: queueProvider,
        playlistProvider: playlistProvider,
        isSignedIn:
            (authProvider?.isAuthenticated ?? false) ||
            (playlistProvider?.isAuthenticated ?? false),
        onFeedback: (message) {
          if (mounted) _showSnack(context, message);
        },
        onNavigate: (routeName) {
          if (mounted) Navigator.of(context).pushNamed(routeName);
        },
      ),
    );
  }

  Future<void> _shareTrack(BuildContext context, TrackModel track) async {
    final text = '${track.title} — ${track.artistName} on Cadence AI';
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    _showSnack(context, 'Copied track details to clipboard.');
  }

  Future<void> _openTrackCreditsSheet(
    BuildContext context,
    TrackModel track,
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
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _outlineMuted,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Track Credits & License',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    color: _textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                _buildCreditRow('Title', track.title),
                _buildCreditRow('Artist', track.artistName),
                if (track.albumTitle != null &&
                    track.albumTitle!.trim().isNotEmpty)
                  _buildCreditRow('Album', track.albumTitle!.trim()),
                if (track.genre != null && track.genre!.trim().isNotEmpty)
                  _buildCreditRow('Genre', track.genre!.trim()),
                if (track.releaseDate != null &&
                    track.releaseDate!.trim().isNotEmpty)
                  _buildCreditRow('Release Date', track.releaseDate!.trim()),
                _buildCreditRow('Source', track.sourceType.label),
                if (track.sourceTrackId != null &&
                    track.sourceTrackId!.trim().isNotEmpty)
                  _buildCreditRow('Source Track ID', track.sourceTrackId!.trim()),
                if (track.licenseName != null &&
                    track.licenseName!.trim().isNotEmpty)
                  _buildCreditRow('License', track.licenseName!.trim()),
                if (track.licenseUrl != null &&
                    track.licenseUrl!.trim().isNotEmpty)
                  _buildCreditRow('License URL', track.licenseUrl!.trim()),
                if (track.shareUrl != null &&
                    track.shareUrl!.trim().isNotEmpty)
                  _buildCreditRow('Source Link', track.shareUrl!.trim()),
                const SizedBox(height: 12),
                Text(
                  track.plainAttributionSummary,
                  key: const Key('track_credits_attribution_summary'),
                  style: const TextStyle(color: _textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  key: const Key('track_credits_copy_button'),
                  onPressed: () async {
                    final lines = <String>[
                      track.plainAttributionSummary,
                      if (track.licenseUrl != null)
                        'License: ${track.licenseUrl}',
                      if (track.shareUrl != null) 'Source: ${track.shareUrl}',
                    ];
                    await Clipboard.setData(
                      ClipboardData(text: lines.join('\n')),
                    );
                    if (!sheetContext.mounted) return;
                    Navigator.of(sheetContext).pop();
                    if (!context.mounted) return;
                    _showSnack(context, 'Copied attribution details.');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy Attribution'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCreditRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                color: _outline,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: _textPrimary, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openMoreOptionsSheet(
    BuildContext context,
    PlayerProvider playerProvider,
    TrackModel track,
  ) async {
    final queueProvider = _readOptional<QueueProvider>(context);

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
                  key: const Key('full_player_option_credits'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.info_outline_rounded,
                    color: _primaryViolet,
                  ),
                  title: const Text(
                    'Track Credits & License',
                    style: TextStyle(color: _textPrimary),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openTrackCreditsSheet(context, track);
                  },
                ),
                ListTile(
                  key: const Key('full_player_option_add_playlist'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.playlist_add_rounded,
                    color: _primaryViolet,
                  ),
                  title: const Text(
                    'Add to Playlist or Queue',
                    style: TextStyle(color: _textPrimary),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openAddToPlaylistOrQueueSheet(
                      context,
                      track: track,
                      queueProvider: queueProvider,
                    );
                  },
                ),
                if (track.artistId.isNotEmpty)
                  ListTile(
                    key: const Key('full_player_option_artist'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.person_outline_rounded,
                      color: _primaryViolet,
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
                    key: const Key('full_player_option_album'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.album_outlined,
                      color: _primaryViolet,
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
                ListTile(
                  key: const Key('full_player_option_audio_settings'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.settings_outlined,
                    color: _textSecondary,
                  ),
                  title: const Text(
                    'Audio Settings',
                    style: TextStyle(color: _textPrimary),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    Navigator.of(context).pushNamed(RouteNames.audioSettings);
                  },
                ),
                ListTile(
                  key: const Key('full_player_option_stop'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.stop_circle_outlined,
                    color: Color(0xFFFFB4AB),
                  ),
                  title: const Text(
                    'Stop Playback',
                    style: TextStyle(color: Color(0xFFFFB4AB)),
                  ),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await playerProvider.stop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _resolveSourceContextLabel({
    required PlaybackStateModel playback,
    required TrackModel track,
    required QueueProvider? queueProvider,
  }) {
    final explicit = playback.contextLabel?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final album = track.albumTitle?.trim();
    if (album != null && album.isNotEmpty) return album;
    if (queueProvider != null && queueProvider.length > 1) {
      return 'Queue (${queueProvider.currentIndex + 1} of ${queueProvider.length})';
    }
    return 'Cadence AI';
  }

  String _statusLabel(PlaybackStatus status) {
    switch (status) {
      case PlaybackStatus.idle:
        return 'Ready';
      case PlaybackStatus.loading:
        return 'Loading';
      case PlaybackStatus.buffering:
        return 'Buffering';
      case PlaybackStatus.playing:
        return 'Playing';
      case PlaybackStatus.paused:
        return 'Paused';
      case PlaybackStatus.completed:
        return 'Finished';
      case PlaybackStatus.error:
        return 'Error';
    }
  }

  void _showSnack(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  static T? _watchOptional<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: true);
    } on ProviderNotFoundException {
      return null;
    }
  }

  static T? _readOptional<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _AddToPlaylistOrQueueSheet extends StatefulWidget {
  const _AddToPlaylistOrQueueSheet({
    required this.track,
    required this.queueProvider,
    required this.playlistProvider,
    required this.isSignedIn,
    required this.onFeedback,
    required this.onNavigate,
  });

  final TrackModel track;
  final QueueProvider? queueProvider;
  final PlaylistProvider? playlistProvider;
  final bool isSignedIn;
  final ValueChanged<String> onFeedback;
  final ValueChanged<String> onNavigate;

  @override
  State<_AddToPlaylistOrQueueSheet> createState() =>
      _AddToPlaylistOrQueueSheetState();
}

class _AddToPlaylistOrQueueSheetState
    extends State<_AddToPlaylistOrQueueSheet> {
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outlineMuted = Color(0xFF494454);

  String? _addingPlaylistId;

  @override
  void initState() {
    super.initState();
    final provider = widget.playlistProvider;
    if (provider != null && !provider.hasLoaded && !provider.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadPlaylists();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final playlistProvider = widget.playlistProvider;
    final ownedPlaylists = playlistProvider == null
        ? const <PlaylistModel>[]
        : playlistProvider.playlists
              .where((p) => p.isOwned)
              .toList(growable: false);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _outlineMuted,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Add "${widget.track.title}"',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _textPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              key: const Key('now_playing_sheet_play_next'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.queue_play_next_rounded,
                color: _primaryViolet,
              ),
              title: const Text(
                'Play Next',
                style: TextStyle(color: _textPrimary),
              ),
              onTap: () {
                widget.queueProvider?.insertNext(widget.track);
                Navigator.of(context).pop();
                widget.onFeedback('"${widget.track.title}" will play next.');
              },
            ),
            ListTile(
              key: const Key('now_playing_sheet_add_queue'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.add_to_queue_rounded,
                color: _textSecondary,
              ),
              title: const Text(
                'Add to Queue',
                style: TextStyle(color: _textPrimary),
              ),
              onTap: () {
                widget.queueProvider?.addToQueue(widget.track);
                Navigator.of(context).pop();
                widget.onFeedback('Added "${widget.track.title}" to queue.');
              },
            ),
            const Divider(color: Color(0xFF28283F), height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'YOUR PLAYLISTS',
                    style: TextStyle(
                      color: _textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const Key('now_playing_sheet_create_playlist'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onNavigate(RouteNames.createPlaylist);
                  },
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('New Playlist'),
                ),
              ],
            ),
            if (playlistProvider != null)
              AnimatedBuilder(
                animation: playlistProvider,
                builder: (context, _) {
                  if (playlistProvider.isLoading && ownedPlaylists.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                      ),
                    );
                  }
                  final liveOwned = playlistProvider.playlists
                      .where((p) => p.isOwned)
                      .toList(growable: false);
                  if (liveOwned.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        widget.isSignedIn || playlistProvider.isAuthenticated
                            ? 'No personal playlists yet. Tap "New Playlist" to create one.'
                            : 'Sign in to add tracks to your personal playlists.',
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    );
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: liveOwned
                        .map((playlist) {
                          final busy = _addingPlaylistId == playlist.id;
                          return ListTile(
                            key: Key(
                              'now_playing_add_to_playlist_${playlist.id}',
                            ),
                            contentPadding: EdgeInsets.zero,
                            leading: PlaylistCover(
                              coverUrl: playlist.coverUrl,
                              size: 40,
                              borderRadius: 8,
                              seedKey: playlist.id,
                            ),
                            title: Text(
                              playlist.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: _textPrimary),
                            ),
                            subtitle: Text(
                              '${playlist.trackCount ?? playlist.trackIds.length} track${(playlist.trackCount ?? playlist.trackIds.length) == 1 ? '' : 's'}',
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            trailing: busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.add_circle_outline_rounded,
                                    color: _primaryViolet,
                                  ),
                            onTap: _addingPlaylistId != null
                                ? null
                                : () async {
                                    setState(
                                      () => _addingPlaylistId = playlist.id,
                                    );
                                    final ok = widget.track.isLocal
                                        ? await playlistProvider
                                              .addLocalTrackToPlaylist(
                                                playlistId: playlist.id,
                                                localTrackId: widget.track.id,
                                              )
                                        : await playlistProvider
                                              .addTrackToPlaylist(
                                                playlistId: playlist.id,
                                                trackId: widget.track.id,
                                              );
                                    if (!context.mounted) return;
                                    setState(() => _addingPlaylistId = null);
                                    Navigator.of(context).pop();
                                    widget.onFeedback(
                                      ok
                                          ? 'Added "${widget.track.title}" to "${playlist.title}".'
                                          : (playlistProvider.errorMessage ??
                                                'Could not add track to playlist.'),
                                    );
                                  },
                          );
                        })
                        .toList(growable: false),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _MiniSignalBars extends StatelessWidget {
  const _MiniSignalBars({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final colorA = active ? const Color(0xFFD0BCFF) : const Color(0xFF958EA0);
    final colorB = active ? const Color(0xFF4AE176) : const Color(0xFF958EA0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Container(
          width: 2,
          height: active ? 10 : 6,
          decoration: BoxDecoration(
            color: colorA,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          width: 2,
          height: active ? 13 : 8,
          decoration: BoxDecoration(
            color: colorB,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          width: 2,
          height: active ? 7 : 5,
          decoration: BoxDecoration(
            color: colorA,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}

class _CircleIconAction extends StatelessWidget {
  const _CircleIconAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.iconColor,
    this.backgroundColor = _FullPlayerScreenState._surfaceHigh,
    this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 22, color: iconColor),
          ),
        ),
      ),
    );
  }
}
