import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/services/audio_player_service.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/audio_settings_model.dart';
import '../providers/audio_settings_provider.dart';
import '../widgets/equalizer_slider.dart';

/// Cadence AI Equalizer & DSP Tuning screen (SRS Screen 15, FR-AUDIO-02,
/// §12.48) matching Stitch `cadence_ai_equalizer_dsp_tuning` and `DESIGN.md`.
///
/// Integrates [EqualizerSlider], [AudioSettingsProvider], and the real
/// `just_audio` `AudioPipeline` (`AndroidEqualizer` + `AndroidLoudnessEnhancer`)
/// through [PlayerProvider]. Never enables cosmetic-only sliders when hardware
/// equalization is unsupported on the current platform.
class EqualizerScreen extends StatefulWidget {
  const EqualizerScreen({super.key, this.provider, this.playerProvider});

  /// Optional provider overrides for isolated widget testing.
  final AudioSettingsProvider? provider;
  final PlayerProvider? playerProvider;

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceHighest = Color(0xFF34343E);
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

  AudioSettingsProvider? _ownedProvider;
  AudioSettingsProvider? _activeProvider;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final inherited = _maybeRead<AudioSettingsProvider>(context);
    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      final auth = _maybeRead<AuthProvider>(context);
      _ownedProvider = AudioSettingsProvider(
        readAccessToken: auth?.getAccessToken,
      );
      _activeProvider = _ownedProvider;
    }

    final player = widget.playerProvider ?? _maybeRead<PlayerProvider>(context);
    if (player != null) {
      player.attachAudioSettings(_activeProvider!);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _activeProvider?.load();
      }
    });
  }

  @override
  void dispose() {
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

  IconData _presetIcon(EqualizerPreset preset) {
    switch (preset) {
      case EqualizerPreset.flat:
        return Icons.horizontal_rule_rounded;
      case EqualizerPreset.bassBoost:
        return Icons.equalizer_rounded;
      case EqualizerPreset.vocalClarity:
        return Icons.mic_rounded;
      case EqualizerPreset.electronic:
        return Icons.bolt_rounded;
      case EqualizerPreset.acoustic:
        return Icons.piano_rounded;
      case EqualizerPreset.lateNight:
        return Icons.bedtime_rounded;
      case EqualizerPreset.custom:
        return Icons.tune_rounded;
    }
  }

  String _formatSignedDb(double value) {
    if (value > 0.05) return '+${value.toStringAsFixed(1)} dB';
    return '${value.toStringAsFixed(1)} dB';
  }

  Future<void> _handleResetToFlat(
    AudioSettingsProvider audioProvider,
    PlayerProvider? player,
  ) async {
    await player?.setEqualizerAbBypass(false);
    final ok = await audioProvider.resetEqualizerToFlat();
    if (!mounted) return;
    if (ok) {
      _showSnackBar('Equalizer reset to Flat Reference.');
    }
  }

  Future<void> _handleSaveProfile(AudioSettingsProvider audioProvider) async {
    final ok = await audioProvider.saveCurrentProfile();
    if (!mounted) return;
    if (ok) {
      _showSnackBar(
        audioProvider.isSyncedWithAccount
            ? 'Equalizer profile saved to your account.'
            : 'Equalizer profile applied to this session.',
      );
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;

    return ChangeNotifierProvider<AudioSettingsProvider>.value(
      value: provider,
      child: Consumer<AudioSettingsProvider>(
        builder: (context, audioProvider, _) {
          final player =
              widget.playerProvider ?? _maybeWatch<PlayerProvider>(context);
          if (widget.playerProvider != null) {
            return ListenableBuilder(
              listenable: widget.playerProvider!,
              builder: (context, _) =>
                  _buildScaffold(context, audioProvider, widget.playerProvider),
            );
          }
          return _buildScaffold(context, audioProvider, player);
        },
      ),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    AudioSettingsProvider audioProvider,
    PlayerProvider? player,
  ) {
    final capabilities =
        player?.equalizerCapabilities ??
        const EqualizerCapabilities(
          isHardwareEqualizerSupported: false,
          isActivated: false,
          minDecibels: -12.0,
          maxDecibels: 12.0,
          centerFrequenciesHz: EqualizerCapabilities.defaultBandFrequenciesHz,
          engineLabel: 'Hardware Equalizer Unavailable on This Platform',
        );

    final settings = audioProvider.settings;
    final isHardwareSupported = capabilities.isHardwareEqualizerSupported;
    final isAbBypassed = player?.isEqualizerAbBypassed ?? false;
    final controlsActive =
        isHardwareSupported && settings.equalizerEnabled && !isAbBypassed;
    final activeTrack = player?.state.currentTrack;

    final bands = List<double>.generate(
      5,
      (i) =>
          i < settings.equalizerBands.length ? settings.equalizerBands[i] : 0.0,
    );
    final freqLabels = List<String>.generate(5, (i) {
      final hz = i < capabilities.centerFrequenciesHz.length
          ? capabilities.centerFrequenciesHz[i]
          : EqualizerCapabilities.defaultBandFrequenciesHz[i];
      return EqualizerCapabilities.formatFrequencyLabel(hz);
    });

    return Scaffold(
      backgroundColor: _surfaceCanvas,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context, audioProvider, player, isHardwareSupported),
            if (audioProvider.isLoading || audioProvider.isSaving)
              const LinearProgressIndicator(
                key: Key('equalizer_progress_bar'),
                minHeight: 2,
                color: _primaryViolet,
                backgroundColor: _surfaceLowest,
              ),
            Expanded(
              child: ListView(
                key: const Key('equalizer_scroll_view'),
                padding: const EdgeInsets.only(bottom: 28),
                children: [
                  _buildTelemetryBar(
                    capabilities: capabilities,
                    preset: settings.resolvedEqualizerPreset,
                    isEffectEngaged: controlsActive,
                  ),
                  if (audioProvider.errorMessage != null ||
                      audioProvider.isSessionExpired)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: _buildErrorBanner(context, audioProvider),
                    ),
                  if (!isHardwareSupported)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: _buildUnsupportedHardwareBanner(),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: _buildMasterControlCard(
                      audioProvider: audioProvider,
                      player: player,
                      settings: settings,
                      capabilities: capabilities,
                      isAbBypassed: isAbBypassed,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildPresetCarousel(
                    audioProvider: audioProvider,
                    player: player,
                    activePreset: settings.resolvedEqualizerPreset,
                    enabled: isHardwareSupported && !audioProvider.isLoading,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                    child: _buildFrequencyCurveSection(
                      bands: bands,
                      freqLabels: freqLabels,
                      minDb: capabilities.minDecibels,
                      maxDb: capabilities.maxDecibels,
                      isEngaged: controlsActive,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                    child: _buildBandRackSection(
                      audioProvider: audioProvider,
                      bands: bands,
                      freqLabels: freqLabels,
                      minDb: capabilities.minDecibels,
                      maxDb: capabilities.maxDecibels,
                      controlsActive: controlsActive,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                    child: _buildLoudnessEnhancerCard(
                      audioProvider: audioProvider,
                      preampDb: settings.equalizerPreampDb,
                      controlsActive: controlsActive,
                      isHardwareSupported: isHardwareSupported,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                    child: _buildActionDeck(
                      audioProvider: audioProvider,
                      player: player,
                      enabled: isHardwareSupported && !audioProvider.isSaving,
                    ),
                  ),
                ],
              ),
            ),
            if (activeTrack != null) const MiniPlayer(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    AudioSettingsProvider audioProvider,
    PlayerProvider? player,
    bool isHardwareSupported,
  ) {
    return Container(
      height: 62,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: _surfaceLowest,
        border: Border(bottom: BorderSide(color: _borderColor)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('equalizer_back_button'),
            tooltip: 'Navigate back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: _textPrimary,
              size: 22,
            ),
          ),
          const Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SETTINGS & ENGINE',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: _primaryViolet,
                  ),
                ),
                Text(
                  'Equalizer & DSP Tuning',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('equalizer_top_reset_button'),
            tooltip: 'Reset to Flat',
            onPressed: !isHardwareSupported || audioProvider.isSaving
                ? null
                : () => _handleResetToFlat(audioProvider, player),
            icon: const Icon(
              Icons.restart_alt_rounded,
              color: _textSecondary,
              size: 22,
            ),
          ),
          PopupMenuButton<String>(
            key: const Key('equalizer_more_menu'),
            tooltip: 'More options',
            color: _surfaceContainer,
            icon: const Icon(
              Icons.more_vert_rounded,
              color: _textSecondary,
              size: 22,
            ),
            onSelected: (value) {
              if (value == 'audio_settings') {
                Navigator.of(context).pushNamed(RouteNames.audioSettings);
              } else if (value == 'diagnostics') {
                Navigator.of(context).pushNamed(RouteNames.playbackDiagnostics);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem<String>(
                value: 'audio_settings',
                child: Text(
                  'Audio Settings',
                  style: TextStyle(color: _textPrimary),
                ),
              ),
              PopupMenuItem<String>(
                value: 'diagnostics',
                child: Text(
                  'Playback Diagnostics',
                  style: TextStyle(color: _textPrimary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryBar({
    required EqualizerCapabilities capabilities,
    required EqualizerPreset preset,
    required bool isEffectEngaged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      color: _surfaceLowest,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isEffectEngaged
                        ? _tertiaryGreen
                        : (capabilities.isHardwareEqualizerSupported
                              ? _primaryViolet
                              : _outline),
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    capabilities.engineLabel.toUpperCase(),
                    key: const Key('equalizer_engine_label'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: isEffectEngaged ? _tertiaryGreen : _textSecondary,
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
              color: _surfaceHigh,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.graphic_eq_rounded,
                  size: 13,
                  color: _secondaryBlue,
                ),
                const SizedBox(width: 4),
                Text(
                  'Profile: ${preset.label}',
                  key: const Key('equalizer_active_preset_badge'),
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnsupportedHardwareBanner() {
    return Container(
      key: const Key('equalizer_unsupported_banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _secondaryBlue.withValues(alpha: 0.4)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: _secondaryBlue),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Real-time hardware DSP equalization is supported on Android devices via AudioEffect. Controls are locked on this platform so settings never imply unprocessed audio changes.',
              style: TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 12.5,
                height: 1.4,
                color: _textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(
    BuildContext context,
    AudioSettingsProvider provider,
  ) {
    return Container(
      key: const Key('equalizer_error_banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _errorColor.withValues(alpha: 0.55)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, size: 18, color: _errorColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              provider.errorMessage ?? 'Unable to sync equalizer profile.',
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 12.5,
                color: _textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (provider.isSessionExpired)
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
              child: const Text('Sign In'),
            )
          else
            TextButton(
              key: const Key('equalizer_retry_button'),
              onPressed: () => provider.retrySync(),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }

  Widget _buildMasterControlCard({
    required AudioSettingsProvider audioProvider,
    required PlayerProvider? player,
    required AudioSettingsModel settings,
    required EqualizerCapabilities capabilities,
    required bool isAbBypassed,
  }) {
    final supported = capabilities.isHardwareEqualizerSupported;
    final subtitle = !supported
        ? 'Unavailable on this platform'
        : (isAbBypassed
              ? 'A/B Bypass active • Hearing unprocessed audio'
              : (settings.equalizerEnabled
                    ? 'Active on audio pipeline • Real-time DSP'
                    : 'Disabled • Audio output is flat'));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _surfaceHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.tune_rounded,
              color: _primaryViolet,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Master DSP Equalizer',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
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
          const SizedBox(width: 8),
          Material(
            color: isAbBypassed ? _primaryContainer : _surfaceHighest,
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('equalizer_ab_bypass_button'),
              onTap: supported && settings.equalizerEnabled && player != null
                  ? () => player.setEqualizerAbBypass(!isAbBypassed)
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                child: Text(
                  isAbBypassed ? 'RAW' : 'A / B',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: isAbBypassed
                        ? _onPrimary
                        : (supported && settings.equalizerEnabled
                              ? _textPrimary
                              : _outline),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Switch(
            key: const Key('equalizer_master_switch'),
            value: settings.equalizerEnabled,
            activeThumbColor: _onPrimary,
            activeTrackColor: _primaryContainer,
            inactiveThumbColor: _textSecondary,
            inactiveTrackColor: _surfaceHighest,
            onChanged: supported
                ? (enabled) {
                    if (!enabled) {
                      player?.setEqualizerAbBypass(false);
                    }
                    audioProvider.setEqualizerEnabled(enabled);
                  }
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildPresetCarousel({
    required AudioSettingsProvider audioProvider,
    required PlayerProvider? player,
    required EqualizerPreset activePreset,
    required bool enabled,
  }) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: EqualizerPreset.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final preset = EqualizerPreset.values[index];
          final selected = preset == activePreset;

          return Material(
            color: selected ? _primaryContainer : _surfaceContainer,
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: Key('equalizer_preset_${preset.apiValue}'),
              onTap: enabled
                  ? () {
                      player?.setEqualizerAbBypass(false);
                      audioProvider.applyEqualizerPreset(preset);
                    }
                  : null,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected ? _primaryContainer : _borderColor,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _presetIcon(preset),
                      size: 15,
                      color: selected
                          ? _onPrimary
                          : (enabled ? _primaryViolet : _outline),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      preset.label,
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? _onPrimary
                            : (enabled ? _textSecondary : _outline),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFrequencyCurveSection({
    required List<double> bands,
    required List<String> freqLabels,
    required double minDb,
    required double maxDb,
    required bool isEngaged,
  }) {
    final displayedBands = isEngaged
        ? bands
        : const <double>[0.0, 0.0, 0.0, 0.0, 0.0];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(Icons.waves_rounded, size: 18, color: _primaryViolet),
                SizedBox(width: 6),
                Text(
                  'Frequency Response Curve',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            Text(
              '${freqLabels.first} — ${freqLabels.last}',
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: _secondaryBlue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          key: const Key('equalizer_curve_canvas'),
          height: 174,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          decoration: BoxDecoration(
            color: _surfaceLowest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            children: [
              Expanded(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _EqualizerSplinePainter(
                    gainsDb: displayedBands,
                    minDb: minDb,
                    maxDb: maxDb,
                    isEngaged: isEngaged,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: freqLabels
                    .map(
                      (label) => Text(
                        label,
                        style: const TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: _outline,
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _CurveTelemetryTile(
                value: _formatSignedDb(displayedBands[0]),
                caption: '${freqLabels[0]} Sub-Bass',
                accent: _primaryViolet,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CurveTelemetryTile(
                value: _formatSignedDb(displayedBands[2]),
                caption: '${freqLabels[2]} Midrange',
                accent: _secondaryBlue,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CurveTelemetryTile(
                value: _formatSignedDb(displayedBands[4]),
                caption: '${freqLabels[4]} Air Sparkle',
                accent: _tertiaryGreen,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBandRackSection({
    required AudioSettingsProvider audioProvider,
    required List<double> bands,
    required List<String> freqLabels,
    required double minDb,
    required double maxDb,
    required bool controlsActive,
  }) {
    final rangeLabel = 'Range ±${maxDb.abs().round()} dB';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '5-Band Hardware Bank',
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
            ),
            Text(
              rangeLabel,
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List<Widget>.generate(5, (i) {
              return Expanded(
                child: EqualizerSlider(
                  sliderKey: Key('equalizer_band_slider_$i'),
                  frequencyLabel: freqLabels[i],
                  gainDb: bands[i],
                  minDb: minDb,
                  maxDb: maxDb,
                  enabled: controlsActive,
                  accentColor: i == 4 && bands[i] > 0.05
                      ? _tertiaryGreen
                      : null,
                  onChanged: (value) =>
                      audioProvider.previewEqualizerBand(i, value),
                  onChangeEnd: (_) => audioProvider.saveCurrentProfile(),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildLoudnessEnhancerCard({
    required AudioSettingsProvider audioProvider,
    required double preampDb,
    required bool controlsActive,
    required bool isHardwareSupported,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(Icons.speed_rounded, size: 19, color: _tertiaryGreen),
                SizedBox(width: 7),
                Text(
                  'Hardware Loudness Enhancer',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            Text(
              isHardwareSupported
                  ? (controlsActive ? 'Engine Online' : 'Bypassed')
                  : 'Unsupported',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: controlsActive ? _tertiaryGreen : _outline,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Target Preamp Gain',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: _textPrimary,
                    ),
                  ),
                  Text(
                    '+${preampDb.toStringAsFixed(1)} dB',
                    key: const Key('equalizer_preamp_value'),
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _tertiaryGreen,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Applies real-time target gain via AndroidLoudnessEnhancer on the active playback pipeline.',
                style: TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 12,
                  height: 1.35,
                  color: _textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 5,
                  activeTrackColor: _tertiaryGreen,
                  inactiveTrackColor: _surfaceHighest,
                  thumbColor: _tertiaryGreen,
                ),
                child: Slider(
                  key: const Key('equalizer_preamp_slider'),
                  value: preampDb.clamp(0.0, 6.0),
                  min: 0.0,
                  max: 6.0,
                  divisions: 12,
                  label: '+${preampDb.toStringAsFixed(1)} dB',
                  onChanged: controlsActive
                      ? audioProvider.previewEqualizerPreamp
                      : null,
                  onChangeEnd: controlsActive
                      ? audioProvider.setEqualizerPreampDb
                      : null,
                ),
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '0.0 dB Unity',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _outline,
                    ),
                  ),
                  Text(
                    '+6.0 dB Boost',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _outline,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionDeck({
    required AudioSettingsProvider audioProvider,
    required PlayerProvider? player,
    required bool enabled,
  }) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              key: const Key('equalizer_reset_flat_button'),
              style: OutlinedButton.styleFrom(
                backgroundColor: _surfaceContainer,
                foregroundColor: _textPrimary,
                side: const BorderSide(color: _borderColor),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: enabled
                  ? () => _handleResetToFlat(audioProvider, player)
                  : null,
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text(
                'Reset to Flat',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 48,
            child: FilledButton.icon(
              key: const Key('equalizer_save_profile_button'),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryContainer,
                foregroundColor: _onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: enabled
                  ? () => _handleSaveProfile(audioProvider)
                  : null,
              icon: const Icon(Icons.bookmark_add_rounded, size: 18),
              label: const Text(
                'Save Profile',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CurveTelemetryTile extends StatelessWidget {
  const _CurveTelemetryTile({
    required this.value,
    required this.caption,
    required this.accent,
  });

  final String value;
  final String caption;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B24),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF28283F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppFonts.primary,
              fontSize: 11,
              color: Color(0xFFCBC3D7),
            ),
          ),
        ],
      ),
    );
  }
}

class _EqualizerSplinePainter extends CustomPainter {
  const _EqualizerSplinePainter({
    required this.gainsDb,
    required this.minDb,
    required this.maxDb,
    required this.isEngaged,
  });

  final List<double> gainsDb;
  final double minDb;
  final double maxDb;
  final bool isEngaged;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final safeMin = minDb < maxDb ? minDb : -12.0;
    final safeMax = maxDb > safeMin ? maxDb : 12.0;

    // Horizontal reference gridlines (+12, +6, 0, -6, -12)
    final gridPaint = Paint()
      ..color = const Color(0xFF494454).withValues(alpha: 0.3)
      ..strokeWidth = 1;
    final zeroPaint = Paint()
      ..color = const Color(0xFFD0BCFF).withValues(alpha: 0.35)
      ..strokeWidth = 1;

    for (var i = 0; i <= 4; i++) {
      final y = (h * i) / 4.0;
      canvas.drawLine(
        Offset(0, y),
        Offset(w, y),
        i == 2 ? zeroPaint : gridPaint,
      );
    }

    if (gainsDb.isEmpty) return;

    final points = <Offset>[];
    for (var i = 0; i < gainsDb.length; i++) {
      final x = gainsDb.length == 1
          ? w / 2
          : (w * i) / (gainsDb.length - 1).toDouble();
      final norm =
          ((gainsDb[i].clamp(safeMin, safeMax) - safeMin) / (safeMax - safeMin))
              .clamp(0.0, 1.0);
      final y = h - (norm * (h - 16) + 8);
      points.add(Offset(x, y));
    }

    final strokePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      strokePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(strokePath)
      ..lineTo(points.last.dx, h)
      ..lineTo(points.first.dx, h)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF8B5CF6).withValues(alpha: isEngaged ? 0.38 : 0.1),
          const Color(0xFF3B82F6).withValues(alpha: isEngaged ? 0.14 : 0.04),
          const Color(0xFF13121C).withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = isEngaged
          ? const Color(0xFFD0BCFF)
          : const Color(0xFF958EA0).withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(strokePath, strokePaint);

    // Band node markers
    for (var i = 0; i < points.length; i++) {
      final nodeColor = !isEngaged
          ? const Color(0xFF958EA0)
          : (i == 4
                ? const Color(0xFF4AE176)
                : (gainsDb[i] < -0.05
                      ? const Color(0xFFADC6FF)
                      : const Color(0xFFA078FF)));
      canvas.drawCircle(points[i], 5.5, Paint()..color = nodeColor);
      canvas.drawCircle(
        points[i],
        2.2,
        Paint()..color = const Color(0xFF13121C),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EqualizerSplinePainter oldDelegate) {
    return oldDelegate.isEngaged != isEngaged ||
        oldDelegate.minDb != minDb ||
        oldDelegate.maxDb != maxDb ||
        oldDelegate.gainsDb.length != gainsDb.length ||
        List<int>.generate(
          gainsDb.length,
          (i) => i,
        ).any((i) => (oldDelegate.gainsDb[i] - gainsDb[i]).abs() > 0.01);
  }
}
