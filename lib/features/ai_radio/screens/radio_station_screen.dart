import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../../shared/enums/playback_status.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/radio_station_model.dart';
import '../providers/radio_provider.dart';

/// Cadence AI Radio Station Details screen (SRS Screen 03, FR-PLAY-01..06,
/// §18.5) matching Stitch `cadence_ai_ai_radio_stations` and `DESIGN.md`.
///
/// Displays full station artwork, metadata (category, BPM range, discovery
/// drift, genres/moods, track count, rotation duration, prompt seed), live
/// supported playback information, and the playable track rotation fetched from
/// `GET /api/v1/radio/stations/<stationId>`, connected directly to the shared
/// [PlayerProvider], [QueueProvider], and [MiniPlayer].
class RadioStationScreen extends StatefulWidget {
  const RadioStationScreen({
    super.key,
    this.stationId,
    this.initialStation,
    this.provider,
  });

  /// Optional station ID override (otherwise read from route arguments or
  /// [RadioProvider.activeStation]).
  final String? stationId;

  /// Optional pre-loaded station snapshot used immediately while full track
  /// details load from the backend.
  final RadioStationModel? initialStation;

  /// Optional provider override for tests or isolated route injection.
  final RadioProvider? provider;

  @override
  State<RadioStationScreen> createState() => _RadioStationScreenState();
}

class _RadioStationScreenState extends State<RadioStationScreen>
    with SingleTickerProviderStateMixin {
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _errorColor = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  late final AnimationController _pulseController;

  RadioProvider? _ownedProvider;
  RadioProvider? _activeProvider;
  String? _resolvedStationId;
  RadioStationModel? _seedStation;
  String? _lastAuthUserId;
  bool _hasObservedAuth = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = _maybeWatch<AuthProvider>(context);
    final currentUserId = auth?.user?.id;

    RadioProvider provider;
    if (_activeProvider != null) {
      provider = _activeProvider!;
    } else {
      final inherited = _maybeRead<RadioProvider>(context);
      if (widget.provider != null) {
        provider = widget.provider!;
      } else if (inherited != null) {
        provider = inherited;
      } else {
        _ownedProvider = RadioProvider(readAccessToken: auth?.getAccessToken);
        provider = _ownedProvider!;
      }
      _activeProvider = provider;
    }

    final resolved = _extractStationTarget(context, provider);
    final targetId = resolved.stationId;
    final targetSeed = resolved.initialStation;

    final targetChanged =
        targetId != null &&
        targetId.isNotEmpty &&
        targetId != _resolvedStationId;
    final authChanged = _hasObservedAuth && currentUserId != _lastAuthUserId;

    _seedStation = targetSeed ?? _seedStation;
    _lastAuthUserId = currentUserId;
    _hasObservedAuth = true;

    if (targetChanged) {
      _resolvedStationId = targetId;
      final alreadyLoaded =
          provider.loadedDetailStationId == targetId &&
          provider.detailStation != null &&
          provider.detailErrorMessage == null;
      if (!alreadyLoaded && !provider.isDetailLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(
            provider.loadStationDetails(targetId, initialStation: targetSeed),
          );
        });
      }
    } else if (authChanged &&
        _resolvedStationId != null &&
        _resolvedStationId!.isNotEmpty) {
      final id = _resolvedStationId!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          provider.loadStationDetails(
            id,
            initialStation: _seedStation,
            refresh: true,
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _ownedProvider?.dispose();
    super.dispose();
  }

  ({String? stationId, RadioStationModel? initialStation})
  _extractStationTarget(BuildContext context, RadioProvider provider) {
    if (widget.initialStation != null) {
      return (
        stationId: widget.stationId ?? widget.initialStation!.id,
        initialStation: widget.initialStation,
      );
    }
    if (widget.stationId != null && widget.stationId!.trim().isNotEmpty) {
      return (stationId: widget.stationId!.trim(), initialStation: null);
    }

    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is RadioStationModel) {
      return (stationId: args.id, initialStation: args);
    }
    if (args is String && args.trim().isNotEmpty) {
      return (stationId: args.trim(), initialStation: null);
    }
    if (args is Map) {
      final rawStation = args['station'];
      if (rawStation is RadioStationModel) {
        return (stationId: rawStation.id, initialStation: rawStation);
      }
      final rawId = args['stationId'] ?? args['id'];
      if (rawId is String && rawId.trim().isNotEmpty) {
        return (stationId: rawId.trim(), initialStation: null);
      }
    }

    final fallback = provider.activeStation ?? provider.featuredStation;
    if (fallback != null && fallback.id.isNotEmpty) {
      return (stationId: fallback.id, initialStation: fallback);
    }
    return (stationId: null, initialStation: null);
  }

  void _syncPulseAnimation(bool shouldPulse) {
    if (shouldPulse && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!shouldPulse && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0;
    }
  }

  Future<void> _playStation(
    RadioProvider provider,
    RadioStationModel station,
    List<TrackModel> tracks, {
    int startIndex = 0,
    bool shuffle = false,
  }) async {
    if (tracks.isEmpty) {
      _showSnackBar(
        'No playable tracks are currently available for "${station.name}".',
        isError: true,
      );
      return;
    }

    final playerProvider = _maybeRead<PlayerProvider>(context);
    final queueProvider = _maybeRead<QueueProvider>(context);

    final effectiveTracks = shuffle
        ? (List<TrackModel>.from(tracks)..shuffle(Random()))
        : tracks;
    final safeIndex = shuffle
        ? 0
        : startIndex.clamp(0, effectiveTracks.length - 1);
    final selectedTrack = effectiveTracks[safeIndex];

    provider.markStationActive(station, tracks: effectiveTracks);

    if (playerProvider != null) {
      if (playerProvider.queueProvider == null && queueProvider != null) {
        playerProvider.attachCoordinators(queueProvider: queueProvider);
      }
      await playerProvider.playTrack(
        selectedTrack,
        queue: effectiveTracks,
        queueIndex: safeIndex,
        contextLabel: station.name,
      );
    } else if (queueProvider != null) {
      queueProvider.setQueue(effectiveTracks, initialIndex: safeIndex);
    }

    if (!mounted) return;
    _showSnackBar(
      shuffle
          ? 'Shuffling ${station.name} (${effectiveTracks.length} tracks)'
          : 'Playing ${selectedTrack.title} • ${station.name}',
    );
  }

  Future<void> _handlePrimaryPlayPause(
    RadioProvider provider,
    RadioStationModel station,
    List<TrackModel> tracks,
  ) async {
    final playerProvider = _maybeRead<PlayerProvider>(context);
    final isSameStationLoaded =
        provider.activeStation?.id == station.id &&
        playerProvider?.state.currentTrack != null &&
        playerProvider?.state.contextLabel == station.name;

    if (isSameStationLoaded && playerProvider != null) {
      await playerProvider.togglePlayPause();
      return;
    }

    await _playStation(provider, station, tracks);
  }

  Future<void> _handleTrackTap(
    RadioProvider provider,
    RadioStationModel station,
    List<TrackModel> tracks,
    int index,
  ) async {
    final playerProvider = _maybeRead<PlayerProvider>(context);
    final track = tracks[index];
    final isSameTrackPlaying =
        playerProvider?.state.currentTrack?.id == track.id &&
        playerProvider?.state.contextLabel == station.name;

    if (isSameTrackPlaying && playerProvider != null) {
      await playerProvider.togglePlayPause();
      return;
    }

    await _playStation(provider, station, tracks, startIndex: index);
  }

  Future<void> _handleDeleteStation(
    RadioProvider provider,
    RadioStationModel station,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceHigh,
        title: const Text(
          'Delete Custom Station',
          style: TextStyle(color: _textPrimary),
        ),
        content: Text(
          'Remove "${station.name}" from your AI Radio stations?',
          style: const TextStyle(color: _textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _errorColor,
              foregroundColor: const Color(0xFF690005),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final deleted = await provider.deleteCustomStation(station.id);
    if (!mounted) return;
    if (deleted) {
      _showSnackBar('Deleted "${station.name}".');
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } else if (provider.actionErrorMessage != null) {
      _showSnackBar(provider.actionErrorMessage!, isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(
            color: isError ? const Color(0xFFFFDAD6) : _textPrimary,
          ),
        ),
        backgroundColor: isError ? const Color(0xFF690005) : _surfaceHigh,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider;
    if (provider == null) {
      return const Scaffold(
        backgroundColor: _surfaceCanvas,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final playerProvider = _maybeWatch<PlayerProvider>(context);
    final queueProvider = _maybeWatch<QueueProvider>(context);
    final hasActiveTrack = playerProvider?.state.currentTrack != null;

    return AnimatedBuilder(
      animation: provider,
      builder: (context, _) {
        final targetId = _resolvedStationId;
        final station = _resolveDisplayedStation(provider, targetId);
        final tracks = _resolveDisplayedTracks(provider, targetId);
        final playback = playerProvider?.state;

        final isThisStationActive =
            station != null &&
            playback?.currentTrack != null &&
            playback?.contextLabel == station.name;
        final isThisStationPlaying =
            isThisStationActive &&
            (playback?.status == PlaybackStatus.playing ||
                playback?.status == PlaybackStatus.buffering);
        final isThisStationPaused =
            isThisStationActive && playback?.status == PlaybackStatus.paused;

        _syncPulseAnimation(isThisStationPlaying);

        return Scaffold(
          backgroundColor: _surfaceCanvas,
          appBar: _buildAppBar(
            context: context,
            provider: provider,
            station: station,
            targetId: targetId,
          ),
          body: SafeArea(
            top: false,
            child: _buildBody(
              context: context,
              provider: provider,
              station: station,
              tracks: tracks,
              targetId: targetId,
              isThisStationActive: isThisStationActive,
              isThisStationPlaying: isThisStationPlaying,
              isThisStationPaused: isThisStationPaused,
              playerProvider: playerProvider,
              queueProvider: queueProvider,
            ),
          ),
          bottomNavigationBar: hasActiveTrack
              ? const SafeArea(top: false, child: MiniPlayer(floating: true))
              : null,
        );
      },
    );
  }

  RadioStationModel? _resolveDisplayedStation(
    RadioProvider provider,
    String? targetId,
  ) {
    if (targetId != null && targetId.isNotEmpty) {
      if (provider.detailStation?.id == targetId) {
        return provider.detailStation;
      }
      if (_seedStation?.id == targetId) {
        return _seedStation;
      }
    }
    return provider.detailStation ?? _seedStation;
  }

  List<TrackModel> _resolveDisplayedTracks(
    RadioProvider provider,
    String? targetId,
  ) {
    if (targetId == null || targetId.isEmpty) {
      return provider.detailTracks;
    }
    if (provider.loadedDetailStationId == targetId ||
        provider.detailStation?.id == targetId) {
      return provider.detailTracks;
    }
    if (provider.activeStation?.id == targetId) {
      return provider.activeStationTracks;
    }
    return const <TrackModel>[];
  }

  PreferredSizeWidget _buildAppBar({
    required BuildContext context,
    required RadioProvider provider,
    required RadioStationModel? station,
    required String? targetId,
  }) {
    return AppBar(
      backgroundColor: _surfaceCanvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: Navigator.of(context).canPop()
          ? IconButton(
              tooltip: 'Back',
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 19,
                color: _textPrimary,
              ),
              onPressed: () => Navigator.of(context).pop(),
            )
          : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'AI Radio Station',
            style: TextStyle(
              fontFamily: AppFonts.display,
              color: _textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
          if (station != null)
            Text(
              station.displayCategoryLabel.toUpperCase(),
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                color: _primaryViolet,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
        ],
      ),
      actions: [
        if (targetId != null && targetId.isNotEmpty)
          IconButton(
            key: const Key('radio_station_refresh_button'),
            tooltip: 'Refresh station',
            onPressed: provider.isDetailLoading
                ? null
                : () => provider.loadStationDetails(
                    targetId,
                    initialStation: station,
                    refresh: true,
                  ),
            icon: const Icon(Icons.refresh_rounded, color: _textSecondary),
          ),
        if (station != null && station.isOwned)
          IconButton(
            key: const Key('radio_station_delete_button'),
            tooltip: 'Delete custom station',
            onPressed: () => _handleDeleteStation(provider, station),
            icon: const Icon(Icons.delete_outline_rounded, color: _errorColor),
          ),
      ],
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required RadioProvider provider,
    required RadioStationModel? station,
    required List<TrackModel> tracks,
    required String? targetId,
    required bool isThisStationActive,
    required bool isThisStationPlaying,
    required bool isThisStationPaused,
    required PlayerProvider? playerProvider,
    required QueueProvider? queueProvider,
  }) {
    if (targetId == null || targetId.isEmpty) {
      return AppEmptyState(
        icon: Icons.radio_rounded,
        title: 'No Radio Station Selected',
        subtitle: 'Choose an AI-curated frequency, artist radio, or custom station from the AI Radio hub to view its details and stream.',
        action: FilledButton.icon(
          onPressed: () =>
              Navigator.of(context).pushReplacementNamed(RouteNames.aiRadio),
          icon: const Icon(Icons.podcasts_rounded, size: 18),
          label: const Text('Browse AI Radio'),
        ),
      );
    }

    if (provider.isDetailLoading && station == null) {
      return _buildLoadingSkeleton();
    }

    if (provider.detailErrorMessage != null && station == null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (provider.isDetailSessionExpired)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _buildSessionExpiredBanner(context),
            ),
          AppErrorWidget(
            message: provider.detailErrorMessage!,
            onRetry: () => provider.loadStationDetails(targetId),
          ),
        ],
      );
    }

    if (station == null) {
      return AppEmptyState(
        icon: Icons.radio_rounded,
        title: 'Station unavailable',
        subtitle: 'This radio station could not be loaded right now.',
        action: OutlinedButton(
          onPressed: () => provider.loadStationDetails(targetId),
          child: const Text('Retry'),
        ),
      );
    }

    final totalSeconds = tracks.fold<int>(
      0,
      (sum, track) => sum + track.durationSeconds,
    );
    final currentTrack = playerProvider?.state.currentTrack;

    return RefreshIndicator(
      color: _primaryViolet,
      backgroundColor: _surfaceHigh,
      onRefresh: () => provider.loadStationDetails(
        targetId,
        initialStation: station,
        refresh: true,
      ),
      child: ListView(
        key: const Key('radio_station_details_scroll'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          _buildBroadcastStatusBar(
            station: station,
            trackCount: tracks.isNotEmpty
                ? tracks.length
                : station.resolvedTrackCount,
            isPlaying: isThisStationPlaying,
            isPaused: isThisStationPaused,
            currentTrackTitle: isThisStationActive ? currentTrack?.title : null,
          ),
          if (provider.isDetailSessionExpired) ...[
            const SizedBox(height: 12),
            _buildSessionExpiredBanner(context),
          ],
          if (provider.detailErrorMessage != null &&
              provider.detailErrorMessage!.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildInlineErrorBanner(
              message: provider.detailErrorMessage!,
              onRetry: () => provider.loadStationDetails(
                targetId,
                initialStation: station,
                refresh: true,
              ),
            ),
          ],
          const SizedBox(height: 14),
          _buildStationHeroCard(
            context: context,
            provider: provider,
            station: station,
            tracks: tracks,
            totalSeconds: totalSeconds,
            isActive: isThisStationActive,
            isPlaying: isThisStationPlaying,
            isPaused: isThisStationPaused,
          ),
          const SizedBox(height: 16),
          _buildPlaybackInfoCard(
            context: context,
            station: station,
            tracks: tracks,
            isActive: isThisStationActive,
            playerProvider: playerProvider,
            queueProvider: queueProvider,
          ),
          const SizedBox(height: 20),
          _buildTrackRotationHeader(
            trackCount: tracks.length,
            totalSeconds: totalSeconds,
            isLoading: provider.isDetailLoading,
          ),
          const SizedBox(height: 10),
          if (provider.isDetailLoading && tracks.isEmpty) ...[
            _buildTrackListSkeleton(),
          ] else if (tracks.isEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              decoration: BoxDecoration(
                color: _surfaceContainer,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _borderColor),
              ),
              child: const AppEmptyState(
                icon: Icons.queue_music_rounded,
                title: 'No Playable Tracks Yet',
                subtitle: 'No matching catalog tracks are currently available for this station.',
              ),
            ),
          ] else ...[
            ...List<Widget>.generate(tracks.length, (index) {
              final track = tracks[index];
              final isCurrentTrack =
                  isThisStationActive && currentTrack?.id == track.id;
              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == tracks.length - 1 ? 0 : 8,
                ),
                child: _StationTrackTile(
                  index: index,
                  track: track,
                  isCurrentTrack: isCurrentTrack,
                  isPlaying: isCurrentTrack && isThisStationPlaying,
                  onTap: () =>
                      _handleTrackTap(provider, station, tracks, index),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildBroadcastStatusBar({
    required RadioStationModel station,
    required int trackCount,
    required bool isPlaying,
    required bool isPaused,
    String? currentTrackTitle,
  }) {
    final String statusLabel;
    final String detailText;
    final String badgeText;
    final Color accentColor;

    if (isPlaying) {
      statusLabel = 'BROADCAST ACTIVE';
      detailText = currentTrackTitle ?? station.name;
      badgeText = 'LIVE';
      accentColor = _tertiaryGreen;
    } else if (isPaused) {
      statusLabel = 'STATION PAUSED';
      detailText = currentTrackTitle ?? station.name;
      badgeText = 'PAUSED';
      accentColor = _secondaryBlue;
    } else {
      statusLabel = 'STATION READY';
      detailText = trackCount > 0
          ? '$trackCount playable ${trackCount == 1 ? 'track' : 'tracks'}'
          : station.displayCategoryLabel;
      badgeText = 'READY';
      accentColor = _primaryViolet;
    }

    return Container(
      key: const Key('radio_station_status_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              final haloAlpha = isPlaying
                  ? 0.14 + (_pulseController.value * 0.28)
                  : 0.0;
              return SizedBox(
                width: 20,
                height: 20,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (isPlaying)
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: accentColor.withValues(alpha: haloAlpha),
                        ),
                      ),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Text(
                  statusLabel,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: accentColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('•', style: TextStyle(color: _outline)),
                ),
                Expanded(
                  child: Text(
                    detailText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      color: _textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _surfaceVariant,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.sensors_rounded, size: 13, color: accentColor),
                const SizedBox(width: 4),
                Text(
                  badgeText,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: accentColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStationHeroCard({
    required BuildContext context,
    required RadioProvider provider,
    required RadioStationModel station,
    required List<TrackModel> tracks,
    required int totalSeconds,
    required bool isActive,
    required bool isPlaying,
    required bool isPaused,
  }) {
    final bpmLabel = station.bpmRangeLabel;
    final trackCount = tracks.isNotEmpty
        ? tracks.length
        : station.resolvedTrackCount;
    final hasSeedPrompt =
        station.seedPrompt != null && station.seedPrompt!.trim().isNotEmpty;
    final combinedTags = <String>{
      ...station.genres,
      ...station.moods,
    }.toList(growable: false);

    final playLabel = isPlaying
        ? 'Pause Station'
        : (isPaused ? 'Resume Station' : 'Tune In & Play');

    return Container(
      key: Key('radio_station_hero_${station.id}'),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isActive
              ? _primaryViolet.withValues(alpha: 0.6)
              : _borderColor,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.36),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            top: -54,
            right: -44,
            child: IgnorePointer(
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      _primaryContainer.withValues(alpha: 0.24),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PlaylistCover(
                      coverUrl: station.coverUrl,
                      size: 108,
                      borderRadius: 14,
                      isAiGenerated: true,
                      seedKey: station.id.isNotEmpty
                          ? station.id
                          : station.name,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _MetaPill(
                                icon: Icons.podcasts_rounded,
                                label: station.isFeatured
                                    ? 'FEATURED'
                                    : (station.tagLabel?.trim().isNotEmpty ==
                                              true
                                          ? station.tagLabel!
                                                .trim()
                                                .toUpperCase()
                                          : station.displayCategoryLabel
                                                .toUpperCase()),
                                color: _primaryViolet,
                                background: _primaryViolet.withValues(
                                  alpha: 0.16,
                                ),
                              ),
                              if (station.visibility == 'private')
                                _MetaPill(
                                  icon: Icons.lock_outline_rounded,
                                  label: 'PRIVATE',
                                  color: _tertiaryGreen,
                                  background: _surfaceLowest.withValues(
                                    alpha: 0.8,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            station.name,
                            style: const TextStyle(
                              fontFamily: AppFonts.display,
                              color: _textPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              height: 1.18,
                            ),
                          ),
                          if (station.description != null &&
                              station.description!.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              station.description!.trim(),
                              style: const TextStyle(
                                fontFamily: AppFonts.primary,
                                color: _textSecondary,
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _MetaPill(
                      icon: Icons.queue_music_rounded,
                      label:
                          '$trackCount ${trackCount == 1 ? 'track' : 'tracks'}',
                      color: _textPrimary,
                      background: _surfaceLowest.withValues(alpha: 0.82),
                    ),
                    if (totalSeconds > 0)
                      _MetaPill(
                        icon: Icons.schedule_rounded,
                        label: DurationUtils.formatLongDuration(
                          Duration(seconds: totalSeconds),
                        ),
                        color: _textSecondary,
                        background: _surfaceLowest.withValues(alpha: 0.82),
                      ),
                    if (bpmLabel != null)
                      _MetaPill(
                        icon: Icons.speed_rounded,
                        label: bpmLabel,
                        color: _secondaryBlue,
                        background: _surfaceLowest.withValues(alpha: 0.82),
                      ),
                    _MetaPill(
                      icon: Icons.explore_rounded,
                      label: '${station.noveltyRatio}% Discovery',
                      color: _primaryViolet,
                      background: _surfaceLowest.withValues(alpha: 0.82),
                    ),
                  ],
                ),
                if (hasSeedPrompt) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: _surfaceLowest.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _borderColor.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.auto_awesome_rounded,
                            size: 15,
                            color: _primaryViolet,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Prompt seed: "${station.seedPrompt!.trim()}"',
                            style: const TextStyle(
                              fontFamily: AppFonts.primary,
                              color: _textSecondary,
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (combinedTags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: combinedTags
                        .map(
                          (tag) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _surfaceContainer,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: _borderColor.withValues(alpha: 0.8),
                              ),
                            ),
                            child: Text(
                              tag,
                              style: const TextStyle(
                                fontFamily: AppFonts.interactive,
                                color: _textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          key: const Key('radio_station_play_all_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _primaryViolet,
                            foregroundColor: _onPrimary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: tracks.isEmpty
                              ? null
                              : () => _handlePrimaryPlayPause(
                                  provider,
                                  station,
                                  tracks,
                                ),
                          icon: Icon(
                            isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 22,
                          ),
                          label: Text(
                            playLabel,
                            style: const TextStyle(
                              fontFamily: AppFonts.interactive,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        key: const Key('radio_station_shuffle_button'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _textPrimary,
                          side: const BorderSide(color: _borderColor),
                          backgroundColor: _surfaceContainer,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: tracks.isEmpty
                            ? null
                            : () => _playStation(
                                provider,
                                station,
                                tracks,
                                shuffle: true,
                              ),
                        icon: const Icon(
                          Icons.shuffle_rounded,
                          size: 18,
                          color: _secondaryBlue,
                        ),
                        label: const Text(
                          'Shuffle',
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    if (isActive) ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Open Full Player',
                        child: Material(
                          color: _surfaceContainer,
                          borderRadius: BorderRadius.circular(12),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: const Key('radio_station_open_player_button'),
                            onTap: () =>
                                Navigator.of(context)
                                    .pushNamed(RouteNames.fullPlayer),
                            child: const SizedBox(
                              width: 48,
                              height: 48,
                              child: Icon(
                                Icons.open_in_full_rounded,
                                size: 20,
                                color: _primaryViolet,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaybackInfoCard({
    required BuildContext context,
    required RadioStationModel station,
    required List<TrackModel> tracks,
    required bool isActive,
    required PlayerProvider? playerProvider,
    required QueueProvider? queueProvider,
  }) {
    final playback = playerProvider?.state;
    final currentTrack = playback?.currentTrack;
    final hasQueue = (queueProvider?.length ?? 0) > 0;
    final statusText = isActive && playback != null
        ? _playbackStatusLabel(playback.status)
        : 'Ready to Stream';

    final detailLine = isActive && currentTrack != null
        ? '${currentTrack.title} • ${currentTrack.artistName}'
        : (tracks.isNotEmpty
              ? 'Starts with "${tracks.first.title}" via Cadence Music Player'
              : 'Waiting for catalog tracks to load');

    return Container(
      key: const Key('radio_station_playback_info'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor.withValues(alpha: 0.75)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.graphic_eq_rounded,
                size: 18,
                color: _secondaryBlue,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Shared Playback Session',
                  style: TextStyle(
                    fontFamily: AppFonts.primary,
                    color: _textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                statusText.toUpperCase(),
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: isActive && playback?.status == PlaybackStatus.playing
                      ? _tertiaryGreen
                      : _primaryViolet,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            detailLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppFonts.primary,
              color: _textSecondary,
              fontSize: 12.5,
            ),
          ),
          if (isActive && playback != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                minHeight: 3,
                value: playback.progress.clamp(0.0, 1.0),
                backgroundColor: _surfaceVariant,
                valueColor: const AlwaysStoppedAnimation<Color>(_primaryViolet),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${DurationUtils.formatTrackDuration(playback.position)} / ${DurationUtils.formatTrackDuration(playback.duration)}',
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _outline,
                    fontSize: 11,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                if (hasQueue)
                  TextButton.icon(
                    key: const Key('radio_station_open_queue_button'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () =>
                        Navigator.of(context)
                            .pushNamed(RouteNames.playingQueue),
                    icon: const Icon(
                      Icons.queue_music_rounded,
                      size: 16,
                      color: _primaryViolet,
                    ),
                    label: Text(
                      'Queue (${queueProvider?.length ?? 0})',
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: _primaryViolet,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTrackRotationHeader({
    required int trackCount,
    required int totalSeconds,
    required bool isLoading,
  }) {
    final summary = isLoading && trackCount == 0
        ? 'Loading rotation...'
        : '$trackCount ${trackCount == 1 ? 'track' : 'tracks'}${totalSeconds > 0 ? ' • ${DurationUtils.formatLongDuration(Duration(seconds: totalSeconds))}' : ''}';

    return Row(
      children: [
        const Icon(Icons.queue_music_rounded, size: 20, color: _primaryViolet),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'Tracks in Rotation',
            style: TextStyle(
              fontFamily: AppFonts.primary,
              color: _textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(
          summary,
          style: const TextStyle(
            fontFamily: AppFonts.interactive,
            color: _textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildSessionExpiredBanner(BuildContext context) {
    return Container(
      key: const Key('radio_station_session_expired_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF3A1D28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _errorColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_clock_rounded, color: _errorColor, size: 20),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Sign in to access private custom radio stations.',
              style: TextStyle(color: _textPrimary, fontSize: 12),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pushNamed(RouteNames.signIn),
            child: const Text('Sign In'),
          ),
        ],
      ),
    );
  }

  Widget _buildInlineErrorBanner({
    required String message,
    required VoidCallback onRetry,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _errorColor.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: _errorColor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: _textPrimary, fontSize: 12),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return ListView(
      key: const Key('radio_station_loading'),
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          height: 230,
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        const SizedBox(height: 16),
        _buildTrackListSkeleton(),
      ],
    );
  }

  Widget _buildTrackListSkeleton() {
    return Column(
      children: List<Widget>.generate(
        4,
        (_) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            height: 68,
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }

  String _playbackStatusLabel(PlaybackStatus status) {
    switch (status) {
      case PlaybackStatus.playing:
        return 'Playing';
      case PlaybackStatus.paused:
        return 'Paused';
      case PlaybackStatus.loading:
        return 'Loading';
      case PlaybackStatus.buffering:
        return 'Buffering';
      case PlaybackStatus.completed:
        return 'Completed';
      case PlaybackStatus.error:
        return 'Playback Error';
      case PlaybackStatus.idle:
        return 'Idle';
    }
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
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _StationTrackTile extends StatelessWidget {
  const _StationTrackTile({
    required this.index,
    required this.track,
    required this.isCurrentTrack,
    required this.isPlaying,
    required this.onTap,
  });

  final int index;
  final TrackModel track;
  final bool isCurrentTrack;
  final bool isPlaying;
  final VoidCallback onTap;

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  @override
  Widget build(BuildContext context) {
    final subtitle = (track.albumTitle?.trim().isNotEmpty == true)
        ? '${track.artistName} • ${track.albumTitle!.trim()}'
        : track.artistName;

    return Material(
      color: isCurrentTrack ? _surfaceHigh : _surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('radio_station_track_${track.id}'),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isCurrentTrack
                  ? _primaryViolet.withValues(alpha: 0.55)
                  : _borderColor.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: isPlaying
                    ? const Icon(
                        Icons.graphic_eq_rounded,
                        size: 18,
                        color: _tertiaryGreen,
                      )
                    : Text(
                        (index + 1).toString().padLeft(2, '0'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppFonts.interactive,
                          color: isCurrentTrack ? _primaryViolet : _outline,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              PlaylistCover(
                coverUrl: track.artworkUrl,
                size: 44,
                borderRadius: 9,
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
                      style: TextStyle(
                        fontFamily: AppFonts.primary,
                        color: isCurrentTrack ? _primaryViolet : _textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.primary,
                        color: _textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                DurationUtils.formatTrackDuration(track.duration),
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _outline,
                  fontSize: 11,
                  fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: isPlaying ? _primaryViolet : _surfaceVariant,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('radio_station_track_play_${track.id}'),
                  onTap: onTap,
                  child: SizedBox(
                    width: 34,
                    height: 34,
                    child: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 19,
                      color: isPlaying ? _onPrimary : _primaryViolet,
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
}
