import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/logger.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../../shared/enums/playback_status.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/audio_settings_model.dart';
import '../providers/audio_settings_provider.dart';
import '../services/playback_diagnostics_service.dart';

/// Cadence AI Playback & Hardware Diagnostics screen (SRS Screen 16, §11.3,
/// §12.2, NFR-REL-01) matching Stitch `cadence_ai_error_diagnostics` and
/// `DESIGN.md`.
///
/// Surfaces real playback state, buffer health, `AudioSession` & hardware EQ
/// capabilities, measured backend `/api/v1/health` latency, recovery actions,
/// and automatically redacted [AppLogger] diagnostic events — never exposing
/// credentials, JWTs, emails, or sensitive user data.
class PlaybackDiagnosticsScreen extends StatefulWidget {
  const PlaybackDiagnosticsScreen({
    super.key,
    this.diagnosticsService,
    this.playerProvider,
    this.audioSettingsProvider,
    this.onCopyOverride,
  });

  final PlaybackDiagnosticsService? diagnosticsService;
  final PlayerProvider? playerProvider;
  final AudioSettingsProvider? audioSettingsProvider;

  /// Optional clipboard hook for deterministic widget testing.
  final Future<void> Function(String text)? onCopyOverride;

  @override
  State<PlaybackDiagnosticsScreen> createState() =>
      _PlaybackDiagnosticsScreenState();
}

class _PlaybackDiagnosticsScreenState extends State<PlaybackDiagnosticsScreen> {
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceHighest = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _errorColor = Color(0xFFFFB4AB);
  static const Color _errorContainer = Color(0xFF93000A);
  static const Color _onErrorContainer = Color(0xFFFFDAD6);
  static const Color _onError = Color(0xFF690005);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  late final PlaybackDiagnosticsService _diagnosticsService;
  AudioSettingsProvider? _ownedAudioSettings;
  AudioSettingsProvider? _activeAudioSettings;

  BackendHealthSnapshot? _healthSnapshot;
  bool _isCheckingHealth = false;
  bool _isReinitializing = false;
  bool _copiedRecently = false;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _diagnosticsService =
        widget.diagnosticsService ?? PlaybackDiagnosticsService();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final inheritedSettings = _maybeRead<AudioSettingsProvider>(context);
    if (widget.audioSettingsProvider != null) {
      _activeAudioSettings = widget.audioSettingsProvider;
    } else if (inheritedSettings != null) {
      _activeAudioSettings = inheritedSettings;
    } else {
      final auth = _maybeRead<AuthProvider>(context);
      _ownedAudioSettings = AudioSettingsProvider(
        readAccessToken: auth?.getAccessToken,
      );
      _activeAudioSettings = _ownedAudioSettings;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _runHealthCheck();
      }
    });
  }

  @override
  void dispose() {
    _ownedAudioSettings?.dispose();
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

  Future<void> _runHealthCheck() async {
    if (_isCheckingHealth) return;
    setState(() => _isCheckingHealth = true);
    final snapshot = await _diagnosticsService.checkBackendHealth();
    if (!mounted) return;
    setState(() {
      _healthSnapshot = snapshot;
      _isCheckingHealth = false;
    });
  }

  Future<void> _handleReinitialize(PlayerProvider? player) async {
    if (_isReinitializing) return;
    setState(() => _isReinitializing = true);
    try {
      if (player != null) {
        await player.reinitializeAudioEngine();
      }
      final snapshot = await _diagnosticsService.checkBackendHealth();
      if (!mounted) return;
      setState(() => _healthSnapshot = snapshot);
      _showSnackBar(
        snapshot.isReachable
            ? 'Audio session re-initialized and backend verified.'
            : 'Audio session re-initialized; backend is currently unreachable.',
      );
    } finally {
      if (mounted) {
        setState(() => _isReinitializing = false);
      }
    }
  }

  Future<void> _handleSwitchFallbackQuality(
    AudioSettingsProvider audioProvider,
  ) async {
    AppLogger.info(
      'Switching cellular streaming quality to 320 kbps High Fidelity fallback',
      tag: 'Diagnostics',
    );
    await audioProvider.setStreamingQuality(AudioQualityTier.high);
    if (!mounted) return;
    _showSnackBar('Streaming quality switched to High Fidelity (320 kbps).');
  }

  Future<void> _handleCopySanitizedLog({
    required PlayerProvider? player,
    required AudioSettingsModel settings,
  }) async {
    final report = _diagnosticsService.buildSanitizedReport(
      player: player,
      settings: settings,
      health: _healthSnapshot,
    );
    if (widget.onCopyOverride != null) {
      await widget.onCopyOverride!(report);
    } else {
      await Clipboard.setData(ClipboardData(text: report));
    }
    if (!mounted) return;
    setState(() => _copiedRecently = true);
    _showSnackBar('Sanitized diagnostic report copied to clipboard.');
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _copiedRecently = false);
      }
    });
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final audioProvider = _activeAudioSettings!;

    return ChangeNotifierProvider<AudioSettingsProvider>.value(
      value: audioProvider,
      child: Consumer<AudioSettingsProvider>(
        builder: (context, settingsProvider, _) {
          final player =
              widget.playerProvider ?? _maybeWatch<PlayerProvider>(context);
          if (widget.playerProvider != null) {
            return ListenableBuilder(
              listenable: widget.playerProvider!,
              builder: (context, _) => _buildScaffold(
                context,
                settingsProvider,
                widget.playerProvider,
              ),
            );
          }
          return _buildScaffold(context, settingsProvider, player);
        },
      ),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    AudioSettingsProvider settingsProvider,
    PlayerProvider? player,
  ) {
    final settings = settingsProvider.settings;
    final playbackState = player?.state;
    final activeTrack = playbackState?.currentTrack;
    final isPlaybackError = playbackState?.status == PlaybackStatus.error;
    final isBackendDown =
        _healthSnapshot != null && !_healthSnapshot!.isReachable;
    final isBackendDegraded =
        _healthSnapshot != null && _healthSnapshot!.status == 'degraded';
    final hasActiveIssue =
        isPlaybackError || isBackendDown || isBackendDegraded;

    return Scaffold(
      backgroundColor: _surfaceCanvas,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(
              context: context,
              hasIssue: hasActiveIssue,
              isPlaying: playbackState?.isPlaying ?? false,
            ),
            if (_isCheckingHealth || _isReinitializing)
              const LinearProgressIndicator(
                key: Key('diagnostics_progress_bar'),
                minHeight: 2,
                color: _primaryViolet,
                backgroundColor: _surfaceLowest,
              ),
            Expanded(
              child: ListView(
                key: const Key('diagnostics_scroll_view'),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  _buildStatusBanner(
                    isPlaybackError: isPlaybackError,
                    isBackendDown: isBackendDown,
                    isBackendDegraded: isBackendDegraded,
                    playbackError: playbackState?.errorMessage,
                    health: _healthSnapshot,
                  ),
                  const SizedBox(height: 14),
                  _buildHeroSignalCard(
                    hasIssue: hasActiveIssue,
                    isPlaybackError: isPlaybackError,
                    isBackendDown: isBackendDown,
                    playbackError: playbackState?.errorMessage,
                    activeTrackTitle: activeTrack?.title,
                    status: playbackState?.status ?? PlaybackStatus.idle,
                  ),
                  const SizedBox(height: 14),
                  _buildTelemetryCard(
                    player: player,
                    settings: settings,
                    health: _healthSnapshot,
                    hasIssue: hasActiveIssue,
                  ),
                  const SizedBox(height: 14),
                  _buildResolutionProtocolsCard(
                    player: player,
                    settingsProvider: settingsProvider,
                  ),
                  const SizedBox(height: 14),
                  ValueListenableBuilder(
                    valueListenable: ErrorHandler.lastFailureNotifier,
                    builder: (context, failure, _) {
                      if (failure == null) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: AppErrorWidget.fromFailure(
                          failure,
                          key: const Key('diagnostics_last_failure_card'),
                          showWaveform: false,
                          compact: true,
                          retryLabel: 'Re-test Backend Health',
                          onRetry: _runHealthCheck,
                          onSignIn: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.signIn),
                          onDismiss: ErrorHandler.clearLastFailure,
                        ),
                      );
                    },
                  ),
                  _buildDiagnosticLogCard(player: player, settings: settings),
                  const SizedBox(height: 14),
                  _buildQuickLinksCard(context),
                ],
              ),
            ),
            if (activeTrack != null) const MiniPlayer(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar({
    required BuildContext context,
    required bool hasIssue,
    required bool isPlaying,
  }) {
    final pillLabel = hasIssue ? 'ISSUE' : (isPlaying ? 'ACTIVE' : 'NOMINAL');
    final pillDotColor = hasIssue
        ? _errorColor
        : (isPlaying ? _tertiaryGreen : _primaryViolet);

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: _surfaceLowest,
        border: Border(bottom: BorderSide(color: _borderColor)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('diagnostics_back_button'),
            tooltip: 'Navigate Back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: _textPrimary,
              size: 20,
            ),
          ),
          const Expanded(
            child: Text(
              'Playback Diagnostics',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _surfaceHigh,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: pillDotColor,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  pillLabel,
                  key: const Key('diagnostics_status_pill'),
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('diagnostics_refresh_button'),
            tooltip: 'Run Health Check',
            onPressed: _isCheckingHealth ? null : _runHealthCheck,
            icon: const Icon(
              Icons.refresh_rounded,
              color: _textSecondary,
              size: 21,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBanner({
    required bool isPlaybackError,
    required bool isBackendDown,
    required bool isBackendDegraded,
    required String? playbackError,
    required BackendHealthSnapshot? health,
  }) {
    final isAlert = isPlaybackError || isBackendDown || isBackendDegraded;
    final codeLabel = isPlaybackError
        ? 'PLAYBACK_STREAM_ERROR'
        : (isBackendDown
              ? 'BACKEND_UNREACHABLE'
              : (isBackendDegraded ? 'BACKEND_DEGRADED' : 'PIPELINE_HEALTHY'));
    final headline = isPlaybackError
        ? AppLogger.redactSensitive(
            playbackError ?? 'Audio stream interrupted during playback.',
          )
        : (isBackendDown
              ? (health?.errorMessage ?? 'Unable to reach Cadence backend API.')
              : (isBackendDegraded
                    ? 'Backend service reachable with degraded database health.'
                    : 'Audio session, player state, and service health nominal.'));
    final badgeText = isPlaybackError ? 'HALT' : (isAlert ? 'WARN' : 'OK');

    return Container(
      key: const Key('diagnostics_status_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isAlert ? _errorContainer : _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isAlert
              ? _errorColor.withValues(alpha: 0.4)
              : _tertiaryGreen.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isAlert ? Icons.warning_rounded : Icons.check_circle_rounded,
            size: 20,
            color: isAlert ? _errorColor : _tertiaryGreen,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  codeLabel,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: isAlert ? _errorColor : _tertiaryGreen,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  headline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isAlert ? _onErrorContainer : _textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isAlert ? _errorColor : _tertiaryGreen,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: isAlert ? _onError : const Color(0xFF003915),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroSignalCard({
    required bool hasIssue,
    required bool isPlaybackError,
    required bool isBackendDown,
    required String? playbackError,
    required String? activeTrackTitle,
    required PlaybackStatus status,
  }) {
    final title = isPlaybackError
        ? 'Audio Stream Interrupted'
        : (isBackendDown
              ? 'Backend Connection Interrupted'
              : (status == PlaybackStatus.playing
                    ? 'Audio Pipeline Active'
                    : 'Playback Engine Ready'));
    final body = isPlaybackError
        ? AppLogger.redactSensitive(
            playbackError ?? 'The active audio stream encountered a playback error. Use Re-initialize Audio Session below or switch to 320 kbps fallback.',
          )
        : (isBackendDown
              ? 'The Cadence backend health check did not respond. Local playback controls remain intact while network connectivity recovers.'
              : (activeTrackTitle != null
                    ? 'Monitoring real-time playback telemetry for "$activeTrackTitle" through the platform audio session and mixer.'
                    : 'No active track is playing. Diagnostics reflect live platform audio capabilities and backend service connectivity.'));
    final tagLabel = hasIssue
        ? 'SIGNAL INTERRUPTED'
        : (status == PlaybackStatus.playing ? 'STREAM LOCKED' : 'ENGINE IDLE');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        children: [
          Container(
            height: 92,
            width: double.infinity,
            decoration: BoxDecoration(
              color: _surfaceLowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderColor),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _DiagnosticWaveformPainter(hasIssue: hasIssue),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _surfaceHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hasIssue ? _errorColor : _tertiaryGreen,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          tagLabel,
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: hasIssue ? _errorColor : _tertiaryGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(
              fontFamily: AppFonts.primary,
              fontSize: 13.5,
              height: 1.45,
              color: _textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryCard({
    required PlayerProvider? player,
    required AudioSettingsModel settings,
    required BackendHealthSnapshot? health,
    required bool hasIssue,
  }) {
    final playbackState = player?.state;
    final bufferAheadSec = playbackState == null
        ? 0.0
        : ((playbackState.bufferedPosition.inMilliseconds -
                      playbackState.position.inMilliseconds)
                  .clamp(0, 3600000) /
              1000.0);

    final latencyValue = _isCheckingHealth
        ? '...'
        : (health == null
              ? '—'
              : (health.isReachable
                    ? '${health.latencyMs ?? 0}ms'
                    : 'Offline'));
    final latencySubtitle = health == null
        ? 'Checking'
        : (health.isReachable
              ? (health.databaseHealthy == false ? 'DB Degraded' : 'API OK')
              : 'Unreachable');

    final eqCaps = player?.equalizerCapabilities;
    final eqStateLabel = eqCaps?.isHardwareEqualizerSupported == true
        ? (settings.equalizerEnabled ? 'Active' : 'Ready')
        : 'Fallback';
    final eqSubLabel = eqCaps?.isHardwareEqualizerSupported == true
        ? '${eqCaps!.centerFrequenciesHz.length}-Band EQ'
        : 'OS Mixer';

    final sessionLabel = player?.isAudioSessionConfigured == true
        ? 'AudioSession Active • ${settings.streamingTier.shortTag}'
        : 'Platform Mixer • ${settings.streamingTier.title}';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.memory_rounded, size: 18, color: _primaryViolet),
                  SizedBox(width: 6),
                  Text(
                    'PLAYBACK TELEMETRY',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              Text(
                hasIssue ? 'CHECK_NEEDED' : 'SYNC_OK',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: hasIssue ? _errorColor : _tertiaryGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  key: const Key('diagnostics_metric_buffer'),
                  label: 'Buffer Ahead',
                  value: '${bufferAheadSec.toStringAsFixed(1)}s',
                  subtitle: settings.resolvedBufferProfile.label,
                  valueColor: _primaryViolet,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  key: const Key('diagnostics_metric_latency'),
                  label: 'API Latency',
                  value: latencyValue,
                  subtitle: latencySubtitle,
                  valueColor: health != null && !health.isReachable
                      ? _errorColor
                      : _textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  key: const Key('diagnostics_metric_dsp'),
                  label: 'DSP Engine',
                  value: eqStateLabel,
                  subtitle: eqSubLabel,
                  valueColor: eqCaps?.isHardwareEqualizerSupported == true
                      ? _tertiaryGreen
                      : _secondaryBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _surfaceLowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderColor),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _surfaceContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.speaker_group_rounded,
                    size: 18,
                    color: hasIssue ? _errorColor : _secondaryBlue,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Standard OS Audio Output',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: _textPrimary,
                        ),
                      ),
                      Text(
                        sessionLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppFonts.primary,
                          fontSize: 12,
                          color: _textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  hasIssue ? Icons.link_off_rounded : Icons.link_rounded,
                  size: 19,
                  color: hasIssue ? _errorColor : _tertiaryGreen,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResolutionProtocolsCard({
    required PlayerProvider? player,
    required AudioSettingsProvider settingsProvider,
  }) {
    final settings = settingsProvider.settings;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'RESOLUTION PROTOCOLS',
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              key: const Key('diagnostics_reinitialize_button'),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryViolet,
                foregroundColor: _onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _isReinitializing
                  ? null
                  : () => _handleReinitialize(player),
              icon: _isReinitializing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: _onPrimary,
                      ),
                    )
                  : const Icon(Icons.sync_rounded, size: 20),
              label: Text(
                _isReinitializing
                    ? 'Re-initializing Audio Session...'
                    : 'Re-initialize Audio Session & Retry',
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              key: const Key('diagnostics_fallback_quality_button'),
              style: OutlinedButton.styleFrom(
                backgroundColor: _surfaceHigh,
                foregroundColor: _textPrimary,
                side: const BorderSide(color: _borderColor),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => _handleSwitchFallbackQuality(settingsProvider),
              icon: const Icon(
                Icons.volume_up_rounded,
                size: 19,
                color: _primaryViolet,
              ),
              label: const Text(
                'Switch to High Fidelity Fallback (320 kbps)',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Normalize Output Gain',
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: _textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Stabilizes output ceiling across streams and prevents loudness spikes.',
                      style: TextStyle(
                        fontFamily: AppFonts.primary,
                        fontSize: 12,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                key: const Key('diagnostics_normalize_switch'),
                value: settings.normalizeVolume,
                activeThumbColor: _onPrimary,
                activeTrackColor: _primaryViolet,
                inactiveThumbColor: _outline,
                inactiveTrackColor: _surfaceHighest,
                onChanged: settingsProvider.setNormalizeVolume,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDiagnosticLogCard({
    required PlayerProvider? player,
    required AudioSettingsModel settings,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.terminal_rounded, size: 18, color: _outline),
                  SizedBox(width: 6),
                  Text(
                    'DIAGNOSTIC LOG (REDACTED)',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    key: const Key('diagnostics_clear_log_button'),
                    style: TextButton.styleFrom(
                      foregroundColor: _textSecondary,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: AppLogger.clearBuffer,
                    child: const Text(
                      'Clear',
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('diagnostics_copy_log_button'),
                    style: TextButton.styleFrom(
                      foregroundColor: _primaryViolet,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => _handleCopySanitizedLog(
                      player: player,
                      settings: settings,
                    ),
                    icon: Icon(
                      _copiedRecently
                          ? Icons.check_rounded
                          : Icons.content_copy_rounded,
                      size: 15,
                    ),
                    label: Text(
                      _copiedRecently ? 'Copied!' : 'Copy',
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<int>(
            valueListenable: AppLogger.revisionNotifier,
            builder: (context, _, _) {
              final entries = AppLogger.recentEntries.reversed
                  .take(15)
                  .toList(growable: false);
              return Container(
                key: const Key('diagnostics_log_console'),
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _surfaceLowest,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _borderColor),
                ),
                child: entries.isEmpty
                    ? const Text(
                        'No playback diagnostic events recorded in this session yet.',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: _outline,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < entries.length; i++) ...[
                            _LogLineRow(entry: entries[i]),
                            if (i < entries.length - 1)
                              const SizedBox(height: 5),
                          ],
                        ],
                      ),
              );
            },
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(Icons.shield_outlined, size: 14, color: _tertiaryGreen),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Credentials, Bearer tokens, JWTs, emails, and database URIs are automatically redacted.',
                  style: TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 11,
                    color: _outline,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickLinksCard(BuildContext context) {
    return Material(
      color: _surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: _borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            key: const Key('diagnostics_open_audio_settings'),
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: _surfaceHigh,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.settings_input_component_rounded,
                color: _primaryViolet,
                size: 20,
              ),
            ),
            title: const Text(
              'Audio Settings & Resolution',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
            ),
            subtitle: const Text(
              'Adjust streaming quality, gapless playback, and crossfade',
              style: TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 12,
                color: _textSecondary,
              ),
            ),
            trailing: const Icon(Icons.chevron_right_rounded, color: _outline),
            onTap: () =>
                Navigator.of(context).pushNamed(RouteNames.audioSettings),
          ),
          const Divider(color: _borderColor, height: 1),
          ListTile(
            key: const Key('diagnostics_open_equalizer'),
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: _surfaceHigh,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.equalizer_rounded,
                color: _secondaryBlue,
                size: 20,
              ),
            ),
            title: const Text(
              'Equalizer & Hardware DSP',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
            ),
            subtitle: const Text(
              'Inspect platform EQ support and manage band presets',
              style: TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 12,
                color: _textSecondary,
              ),
            ),
            trailing: const Icon(Icons.chevron_right_rounded, color: _outline),
            onTap: () => Navigator.of(context).pushNamed(RouteNames.equalizer),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    super.key,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.valueColor,
  });

  final String label;
  final String value;
  final String subtitle;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF292933),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppFonts.interactive,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFFCBC3D7),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppFonts.interactive,
              fontSize: 10,
              color: Color(0xFF958EA0),
            ),
          ),
        ],
      ),
    );
  }
}

class _LogLineRow extends StatelessWidget {
  const _LogLineRow({required this.entry});

  final DiagnosticLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final msgColor = switch (entry.level) {
      DiagnosticLogLevel.error => const Color(0xFFFFB4AB),
      DiagnosticLogLevel.warning => const Color(0xFFFFD166),
      DiagnosticLogLevel.info => const Color(0xFFE4E1EE),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '[${entry.formattedTime}]',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            color: Color(0xFF958EA0),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '${entry.tag}: ${entry.message}',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              height: 1.4,
              color: msgColor,
            ),
          ),
        ),
      ],
    );
  }
}

class _DiagnosticWaveformPainter extends CustomPainter {
  const _DiagnosticWaveformPainter({required this.hasIssue});

  final bool hasIssue;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final w = size.width;

    if (!hasIssue) {
      final path = Path()
        ..moveTo(12, midY)
        ..lineTo(w * 0.16, midY)
        ..lineTo(w * 0.22, midY - 14)
        ..lineTo(w * 0.28, midY + 16)
        ..lineTo(w * 0.34, midY - 20)
        ..lineTo(w * 0.42, midY + 12)
        ..lineTo(w * 0.50, midY - 18)
        ..lineTo(w * 0.58, midY + 14)
        ..lineTo(w * 0.66, midY - 10)
        ..lineTo(w * 0.74, midY + 8)
        ..lineTo(w * 0.82, midY)
        ..lineTo(w - 12, midY);

      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF4AE176).withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      return;
    }

    // Left nominal segment
    final leftPath = Path()
      ..moveTo(12, midY)
      ..lineTo(w * 0.12, midY)
      ..lineTo(w * 0.16, midY - 12)
      ..lineTo(w * 0.20, midY + 14)
      ..lineTo(w * 0.24, midY - 16)
      ..lineTo(w * 0.28, midY + 8)
      ..lineTo(w * 0.33, midY);
    canvas.drawPath(
      leftPath,
      Paint()
        ..color = const Color(0xFF4AE176).withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Ruptured error segments
    final errorPaint = Paint()
      ..color = const Color(0xFFFFB4AB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final errSeg1 = Path()
      ..moveTo(w * 0.36, midY)
      ..lineTo(w * 0.40, midY - 22)
      ..lineTo(w * 0.44, midY + 24)
      ..lineTo(w * 0.48, midY - 26)
      ..lineTo(w * 0.51, midY);
    canvas.drawPath(errSeg1, errorPaint);
    canvas.drawCircle(
      Offset(w * 0.51, midY),
      3.5,
      Paint()..color = const Color(0xFFFFB4AB),
    );

    final errSeg2 = Path()
      ..moveTo(w * 0.58, midY)
      ..lineTo(w * 0.62, midY + 20)
      ..lineTo(w * 0.66, midY - 16)
      ..lineTo(w * 0.70, midY + 14)
      ..lineTo(w * 0.74, midY);
    canvas.drawCircle(
      Offset(w * 0.58, midY),
      3.5,
      Paint()..color = const Color(0xFFFFB4AB),
    );
    canvas.drawPath(errSeg2, errorPaint);

    // Flatline recovery tail
    final tailPaint = Paint()
      ..color = const Color(0xFF958EA0).withValues(alpha: 0.35)
      ..strokeWidth = 1.5;
    for (var x = w * 0.77; x < w - 12; x += 8) {
      canvas.drawLine(Offset(x, midY), Offset(x + 4, midY), tailPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _DiagnosticWaveformPainter oldDelegate) =>
      oldDelegate.hasIssue != hasIssue;
}
