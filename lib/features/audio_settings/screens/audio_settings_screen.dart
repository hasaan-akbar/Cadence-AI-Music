import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/enums/playback_status.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/audio_settings_model.dart';
import '../providers/audio_settings_provider.dart';
import '../widgets/audio_quality_selector.dart';

/// Cadence AI Audio Settings & Lossless Engine screen (SRS Screen 08,
/// FR-AUDIO-01, FR-AUDIO-02, FR-SET-01, US-13, §12.48, §18.5) matching Stitch
/// `cadence_ai_audio_settings_lossless_engine` and `DESIGN.md`.
///
/// Persists all settings in the canonical `users.preferences.audio` document
/// via `/api/v1/users/me/preferences` (avoiding duplicate settings storage) and
/// synchronizes supported playback settings in real time with [PlayerProvider].
class AudioSettingsScreen extends StatefulWidget {
  const AudioSettingsScreen({super.key, this.provider});

  /// Optional provider override for isolated widget testing.
  final AudioSettingsProvider? provider;

  @override
  State<AudioSettingsScreen> createState() => _AudioSettingsScreenState();
}

class _AudioSettingsScreenState extends State<AudioSettingsScreen>
    with SingleTickerProviderStateMixin {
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

  late final AnimationController _spectrumController;
  AudioSettingsProvider? _ownedProvider;
  AudioSettingsProvider? _activeProvider;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _spectrumController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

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

    // Bind live audio settings to PlayerProvider if not already attached.
    final player = _maybeRead<PlayerProvider>(context);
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
    _spectrumController.dispose();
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

  void _syncSpectrumAnimation(bool isPlaying) {
    if (isPlaying && !_spectrumController.isAnimating) {
      _spectrumController.repeat(reverse: true);
    } else if (!isPlaying && _spectrumController.isAnimating) {
      _spectrumController.stop();
      _spectrumController.value = 0;
    }
  }

  Future<void> _confirmResetDefaults(AudioSettingsProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: _borderColor),
          ),
          title: const Text(
            'Reset Audio Settings?',
            style: TextStyle(
              fontFamily: AppFonts.display,
              color: _textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: const Text(
            'Restore default High Fidelity cellular quality, Lossless Wi-Fi/downloads, volume normalization, gapless playback, and flat equalizer bands.',
            style: TextStyle(
              fontFamily: AppFonts.primary,
              color: _textSecondary,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('audio_settings_reset_confirm'),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryContainer,
                foregroundColor: _onPrimary,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Reset Defaults'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;
    final ok = await provider.resetToDefaults();
    if (!mounted) return;
    if (ok) {
      _showSnackBar('Audio settings restored to defaults.');
    }
  }

  Future<void> _showQualityPickerSheet({
    required String title,
    required AudioQualityTier currentTier,
    required ValueChanged<AudioQualityTier> onSelected,
    required String keyPrefix,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surfaceLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: AppFonts.display,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: _textPrimary,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AudioQualitySelector(
                  keyPrefix: keyPrefix,
                  selectedQuality: currentTier.apiValue,
                  onTierSelected: (tier) {
                    Navigator.of(sheetContext).pop();
                    onSelected(tier);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showQualitySpecsDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: _borderColor),
          ),
          title: const Text(
            'Audio Resolution Specs',
            style: TextStyle(
              fontFamily: AppFonts.display,
              color: _textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '• Standard (160 kbps AAC): ~1.2 MB/min\n'
                '• High Fidelity (320 kbps — Default): ~2.4 MB/min\n'
                '• Lossless CD (16-bit / 44.1 kHz FLAC): ~10–12 MB/min\n'
                '• Hi-Res Master (24-bit / 96–192 kHz): ~25–45 MB/min\n\n'
                'Actual stream resolution depends on catalogue asset availability and device audio hardware.',
                style: TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 13,
                  height: 1.45,
                  color: _textSecondary,
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _primaryContainer,
                foregroundColor: _onPrimary,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatBalance(double balance) {
    if (balance.abs() < 0.05) return 'Center (0.0)';
    final pct = (balance.abs() * 100).round();
    return balance < 0 ? 'Left $pct%' : 'Right $pct%';
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;

    return ChangeNotifierProvider<AudioSettingsProvider>.value(
      value: provider,
      child: Consumer<AudioSettingsProvider>(
        builder: (context, audioProvider, _) {
          final player = _maybeWatch<PlayerProvider>(context);
          final activeTrack = player?.state.currentTrack;
          final isAudioPlaying = player?.state.status == PlaybackStatus.playing;
          _syncSpectrumAnimation(isAudioPlaying);

          final settings = audioProvider.settings;

          return Scaffold(
            backgroundColor: _surfaceCanvas,
            body: SafeArea(
              child: Column(
                children: [
                  _buildTopBar(context, audioProvider),
                  if (audioProvider.isLoading || audioProvider.isSaving)
                    const LinearProgressIndicator(
                      key: Key('audio_settings_progress_bar'),
                      minHeight: 2,
                      color: _primaryViolet,
                      backgroundColor: _surfaceLowest,
                    ),
                  Expanded(
                    child: ListView(
                      key: const Key('audio_settings_list'),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                      children: [
                        if (audioProvider.errorMessage != null ||
                            audioProvider.isSessionExpired) ...[
                          _buildErrorBanner(context, audioProvider),
                          const SizedBox(height: 14),
                        ],
                        _buildEngineStatusCard(
                          settings: settings,
                          player: player,
                          isPlaying: isAudioPlaying,
                        ),
                        const SizedBox(height: 22),
                        _buildStreamingResolutionSection(
                          audioProvider,
                          settings,
                        ),
                        const SizedBox(height: 22),
                        _buildSoundProcessingSection(
                          context,
                          audioProvider,
                          settings,
                        ),
                        const SizedBox(height: 22),
                        _buildTransitionsSection(audioProvider, settings),
                        const SizedBox(height: 22),
                        _buildOutputAndBufferSection(audioProvider, settings),
                        const SizedBox(height: 20),
                        _buildDiagnosticsFooter(context, audioProvider),
                      ],
                    ),
                  ),
                  if (activeTrack != null) const MiniPlayer(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, AudioSettingsProvider provider) {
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
            key: const Key('audio_settings_back_button'),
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
                  'Audio Settings & Engine',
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
            key: const Key('audio_settings_reset_button'),
            tooltip: 'Reset to defaults',
            onPressed: provider.isLoading || provider.isSaving
                ? null
                : () => _confirmResetDefaults(provider),
            icon: const Icon(
              Icons.restart_alt_rounded,
              color: _textSecondary,
              size: 22,
            ),
          ),
          PopupMenuButton<String>(
            key: const Key('audio_settings_more_menu'),
            tooltip: 'More options',
            color: _surfaceContainer,
            icon: const Icon(
              Icons.more_vert_rounded,
              color: _textSecondary,
              size: 22,
            ),
            onSelected: (value) {
              if (value == 'equalizer') {
                Navigator.of(context).pushNamed(RouteNames.equalizer);
              } else if (value == 'diagnostics') {
                Navigator.of(context).pushNamed(RouteNames.playbackDiagnostics);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem<String>(
                value: 'equalizer',
                child: Text(
                  'Open Equalizer',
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

  Widget _buildErrorBanner(
    BuildContext context,
    AudioSettingsProvider provider,
  ) {
    return Container(
      key: const Key('audio_settings_error_banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _errorColor.withValues(alpha: 0.55)),
      ),
      child: Row(
        children: [
          Icon(
            provider.isSessionExpired
                ? Icons.lock_outline_rounded
                : Icons.error_outline_rounded,
            size: 18,
            color: _errorColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              provider.errorMessage ?? 'Unable to sync audio preferences.',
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
              key: const Key('audio_settings_signin_button'),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
              child: const Text('Sign In'),
            )
          else
            TextButton(
              key: const Key('audio_settings_retry_button'),
              onPressed: () => provider.retrySync(),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }

  Widget _buildEngineStatusCard({
    required AudioSettingsModel settings,
    required PlayerProvider? player,
    required bool isPlaying,
  }) {
    final activeTrack = player?.state.currentTrack;
    final tier = settings.streamingTier;
    final statusBadge = isPlaying
        ? 'ACTIVE PLAYBACK ENGINE'
        : 'AUDIO ENGINE READY';
    final gainLabel = settings.normalizeVolume
        ? 'Normalized Output Ceiling'
        : 'Full-Scale Output Gain';

    return Container(
      key: const Key('audio_settings_engine_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            _primaryContainer.withValues(alpha: 0.12),
            _surfaceLow,
            _tertiaryGreen.withValues(alpha: 0.06),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isPlaying ? _tertiaryGreen : _primaryViolet,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    statusBadge,
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: _tertiaryGreen,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _surfaceHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.verified_rounded,
                      size: 13,
                      color: _tertiaryGreen,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      tier.shortTag,
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Cadence Playback Engine',
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            activeTrack != null
                ? 'Active: ${activeTrack.title} • ${activeTrack.artistName}'
                : 'Configured playback settings synchronize automatically with the audio player.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppFonts.primary,
              fontSize: 12,
              color: _textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderColor),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _surfaceHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.graphic_eq_rounded,
                    color: _primaryViolet,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tier.title,
                        key: const Key('audio_settings_active_tier_title'),
                        style: const TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: _textPrimary,
                        ),
                      ),
                      Text(
                        '${tier.summaryLabel} • $gainLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppFonts.primary,
                          fontSize: 12,
                          color: _primaryViolet,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedBuilder(
                  animation: _spectrumController,
                  builder: (context, _) {
                    final v = isPlaying ? _spectrumController.value : 0.0;
                    final bars = <({double base, Color color})>[
                      (base: 10 + (v * 10), color: _tertiaryGreen),
                      (base: 20 - (v * 8), color: _primaryViolet),
                      (base: 14 + (v * 10), color: _primaryContainer),
                      (base: 24 - (v * 10), color: _tertiaryGreen),
                      (base: 16 + (v * 6), color: _secondaryBlue),
                    ];
                    return SizedBox(
                      height: 26,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < bars.length; i++) ...[
                            Container(
                              width: 4,
                              height: bars[i].base.clamp(6.0, 26.0),
                              decoration: BoxDecoration(
                                color: bars[i].color,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            if (i < bars.length - 1) const SizedBox(width: 3),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.speaker_group_rounded,
                      size: 16,
                      color: _secondaryBlue,
                    ),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Standard OS Audio Output (Platform Mixer)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppFonts.primary,
                          fontSize: 12,
                          color: _textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                settings.resolvedBufferProfile.label,
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _tertiaryGreen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStreamingResolutionSection(
    AudioSettingsProvider provider,
    AudioSettingsModel settings,
  ) {
    final cellularTier = settings.streamingTier;
    final wifiTier = settings.wifiStreamingTier;
    final downloadTier = settings.downloadTier;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BITRATE & DATA PIPELINE',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: _primaryViolet,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Streaming Resolution',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            TextButton.icon(
              key: const Key('audio_settings_specs_button'),
              style: TextButton.styleFrom(
                foregroundColor: _secondaryBlue,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: _showQualitySpecsDialog,
              icon: const Icon(Icons.info_outline_rounded, size: 15),
              label: const Text(
                'Specs',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Cellular Mobile Data Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(12),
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
                      Icon(
                        Icons.signal_cellular_alt_rounded,
                        size: 19,
                        color: _secondaryBlue,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Cellular Mobile Data',
                        style: TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: _textPrimary,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _surfaceHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      cellularTier.shortTag,
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: _textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AudioQualitySelector(
                keyPrefix: 'cellular_quality',
                selectedQuality: cellularTier.apiValue,
                enabled: !provider.isLoading,
                onTierSelected: provider.setStreamingQuality,
              ),
              if (cellularTier.isHighData) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('audio_settings_cellular_data_notice'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _surfaceContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: _secondaryBlue,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Lossless and Hi-Res streaming over cellular uses significantly more mobile data (~10–45 MB/min).',
                          style: TextStyle(
                            fontFamily: AppFonts.primary,
                            fontSize: 12,
                            color: _textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Wi-Fi & Ethernet Streaming Preset Card
        _PresetPickerRow(
          key: const Key('audio_settings_wifi_card'),
          icon: Icons.wifi_rounded,
          title: 'Wi-Fi & Ethernet Streaming',
          subtitle: '${wifiTier.title} (${wifiTier.summaryLabel})',
          subtitleColor: _tertiaryGreen,
          buttonKey: const Key('audio_settings_wifi_change_button'),
          onPressed: () => _showQualityPickerSheet(
            title: 'Wi-Fi Streaming Quality',
            currentTier: wifiTier,
            keyPrefix: 'wifi_quality',
            onSelected: provider.setWifiStreamingQuality,
          ),
        ),
        const SizedBox(height: 10),

        // Offline Download Quality Preset Card
        _PresetPickerRow(
          key: const Key('audio_settings_download_card'),
          icon: Icons.download_for_offline_outlined,
          title: 'Offline Download Quality',
          subtitle: '${downloadTier.title} (${downloadTier.summaryLabel})',
          subtitleColor: _secondaryBlue,
          buttonKey: const Key('audio_settings_download_change_button'),
          onPressed: () => _showQualityPickerSheet(
            title: 'Offline Download Quality',
            currentTier: downloadTier,
            keyPrefix: 'download_quality',
            onSelected: provider.setDownloadQuality,
          ),
        ),
      ],
    );
  }

  Widget _buildSoundProcessingSection(
    BuildContext context,
    AudioSettingsProvider provider,
    AudioSettingsModel settings,
  ) {
    final hasNonFlatEq = settings.equalizerBands.any((g) => g.abs() >= 0.1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'LOUDNESS & EQUALIZATION',
          style: TextStyle(
            fontFamily: AppFonts.interactive,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: _primaryViolet,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Sound Processing',
          style: TextStyle(
            fontFamily: AppFonts.display,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            children: [
              _SwitchSettingRow(
                icon: Icons.equalizer_rounded,
                iconColor: _secondaryBlue,
                title: 'Volume Normalization',
                subtitle: 'Applies a consistent loudness ceiling across tracks directly in the audio player.',
                switchKey: const Key('audio_settings_normalize_switch'),
                value: settings.normalizeVolume,
                onChanged: provider.setNormalizeVolume,
              ),
              const Divider(color: _surfaceContainer, height: 22),
              InkWell(
                key: const Key('audio_settings_equalizer_row'),
                borderRadius: BorderRadius.circular(8),
                onTap: () =>
                    Navigator.of(context).pushNamed(RouteNames.equalizer),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: _surfaceContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.tune_rounded,
                          size: 20,
                          color: _primaryViolet,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Equalizer & Frequency Bands',
                              style: TextStyle(
                                fontFamily: AppFonts.interactive,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: _textPrimary,
                              ),
                            ),
                            Text(
                              settings.equalizerEnabled
                                  ? (hasNonFlatEq
                                        ? 'Custom 5-band profile active'
                                        : 'Enabled • Flat response')
                                  : 'Off • Tap to configure bands (where supported)',
                              style: const TextStyle(
                                fontFamily: AppFonts.primary,
                                fontSize: 12,
                                color: _textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: _textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(color: _surfaceContainer, height: 22),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _surfaceContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.usb_rounded,
                      size: 19,
                      color: _tertiaryGreen,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hardware DAC & Advanced DSP',
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _textPrimary,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Direct USB DAC passthrough and pitch retuning depend on native OS hardware support and fall back to the standard OS audio mixer on unsupported devices.',
                          style: TextStyle(
                            fontFamily: AppFonts.primary,
                            fontSize: 12,
                            height: 1.35,
                            color: _textSecondary,
                          ),
                        ),
                      ],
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

  Widget _buildTransitionsSection(
    AudioSettingsProvider provider,
    AudioSettingsModel settings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'TRANSITIONS & FLOW',
          style: TextStyle(
            fontFamily: AppFonts.interactive,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: _primaryViolet,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Queue Transition Ergonomics',
          style: TextStyle(
            fontFamily: AppFonts.display,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SwitchSettingRow(
                icon: Icons.all_inclusive_rounded,
                iconColor: _primaryViolet,
                title: 'Gapless Playback',
                subtitle:
                    'Eliminates pause gaps between consecutive queue items.',
                switchKey: const Key('audio_settings_gapless_switch'),
                value: settings.gaplessPlayback,
                onChanged: provider.setGaplessPlayback,
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Crossfade Duration',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: _textPrimary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _surfaceContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      settings.crossfadeSeconds == 0
                          ? 'Off (0s)'
                          : '${settings.crossfadeSeconds}s Smooth Fade',
                      key: const Key('audio_settings_crossfade_label'),
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _primaryViolet,
                      ),
                    ),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 5,
                  activeTrackColor: _primaryContainer,
                  inactiveTrackColor: _surfaceHighest,
                  thumbColor: _primaryViolet,
                ),
                child: Slider(
                  key: const Key('audio_settings_crossfade_slider'),
                  value: settings.crossfadeSeconds.toDouble(),
                  min: 0,
                  max: 12,
                  divisions: 12,
                  label: '${settings.crossfadeSeconds}s',
                  onChanged: (v) => provider.setCrossfadeSeconds(v.round()),
                ),
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Off (Cut)',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _textSecondary,
                    ),
                  ),
                  Text(
                    '6s Balanced',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _textSecondary,
                    ),
                  ),
                  Text(
                    '12s Ambient',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 10,
                      color: _textSecondary,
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

  Widget _buildOutputAndBufferSection(
    AudioSettingsProvider provider,
    AudioSettingsModel settings,
  ) {
    final activeBuffer = settings.resolvedBufferProfile;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'PLAYBACK OUTPUT & BUFFER',
          style: TextStyle(
            fontFamily: AppFonts.interactive,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: _primaryViolet,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Output Routing & Balance',
          style: TextStyle(
            fontFamily: AppFonts.display,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Buffer Strategy',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: _textPrimary,
                    ),
                  ),
                  Text(
                    '${activeBuffer.label} Selected',
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _secondaryBlue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: AudioBufferProfile.values
                    .map((profile) {
                      final selected = profile == activeBuffer;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: profile != AudioBufferProfile.values.last
                                ? 8
                                : 0,
                          ),
                          child: Material(
                            color: selected
                                ? _surfaceHighest
                                : _surfaceContainer,
                            borderRadius: BorderRadius.circular(10),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: Key(
                                'audio_settings_buffer_${profile.apiValue}',
                              ),
                              onTap: () => provider.setBufferProfile(profile),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: selected
                                        ? _primaryViolet.withValues(alpha: 0.6)
                                        : _borderColor,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      profile.label,
                                      style: TextStyle(
                                        fontFamily: AppFonts.interactive,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: selected
                                            ? _primaryViolet
                                            : _textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      profile.caption,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: AppFonts.interactive,
                                        fontSize: 10,
                                        color: _textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
              const Divider(color: _surfaceContainer, height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Stereo Channel Balance',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: _textPrimary,
                    ),
                  ),
                  Text(
                    _formatBalance(settings.channelBalance),
                    key: const Key('audio_settings_balance_label'),
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _textSecondary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const Text(
                    'L',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _textSecondary,
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 5,
                        activeTrackColor: _secondaryBlue,
                        inactiveTrackColor: _surfaceHighest,
                        thumbColor: _secondaryBlue,
                      ),
                      child: Slider(
                        key: const Key('audio_settings_balance_slider'),
                        value: settings.channelBalance,
                        min: -1.0,
                        max: 1.0,
                        divisions: 20,
                        onChanged: provider.setChannelBalance,
                      ),
                    ),
                  ),
                  const Text(
                    'R',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              _SwitchSettingRow(
                icon: Icons.hearing_rounded,
                iconColor: _secondaryBlue,
                title: 'Mono Audio Mixdown',
                subtitle: 'Combines left and right channels when supported by device audio.',
                switchKey: const Key('audio_settings_mono_switch'),
                value: settings.monoAudio,
                onChanged: provider.setMonoAudio,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDiagnosticsFooter(
    BuildContext context,
    AudioSettingsProvider provider,
  ) {
    final syncLabel = provider.isSaving
        ? 'Saving preferences to account...'
        : (provider.isSyncedWithAccount
              ? 'Synced to account preferences'
              : (provider.isUnauthenticated
                    ? 'Local session only • Sign in to sync across devices'
                    : 'Using local settings • Tap Retry to sync'));

    return Container(
      key: const Key('audio_settings_sync_footer'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                provider.isSyncedWithAccount
                    ? Icons.cloud_done_rounded
                    : Icons.memory_rounded,
                size: 16,
                color: provider.isSyncedWithAccount
                    ? _tertiaryGreen
                    : _secondaryBlue,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  syncLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Cadence Audio Engine • Platform-Managed Playback Pipeline',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.primary,
              fontSize: 11.5,
              color: _outline,
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            key: const Key('audio_settings_diagnostics_button'),
            style: TextButton.styleFrom(
              foregroundColor: _primaryViolet,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () =>
                Navigator.of(context).pushNamed(RouteNames.playbackDiagnostics),
            icon: const Icon(Icons.monitor_heart_outlined, size: 16),
            label: const Text('View Playback Diagnostics'),
          ),
        ],
      ),
    );
  }
}

class _PresetPickerRow extends StatelessWidget {
  const _PresetPickerRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.subtitleColor,
    required this.buttonKey,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color subtitleColor;
  final Key buttonKey;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B24),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF28283F)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFF1F1F28),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 21, color: const Color(0xFFD0BCFF)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFE4E1EE),
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 12,
                    color: subtitleColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: buttonKey,
            style: TextButton.styleFrom(
              backgroundColor: const Color(0xFF1F1F28),
              foregroundColor: const Color(0xFFE4E1EE),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: onPressed,
            child: const Text(
              'Change',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchSettingRow extends StatelessWidget {
  const _SwitchSettingRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.switchKey,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Key switchKey;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          margin: const EdgeInsets.only(top: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF1F1F28),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 19, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFE4E1EE),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 12,
                  height: 1.35,
                  color: Color(0xFFCBC3D7),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Switch(
          key: switchKey,
          value: value,
          activeThumbColor: const Color(0xFFE4E1EE),
          activeTrackColor: const Color(0xFFA078FF),
          inactiveThumbColor: const Color(0xFFCBC3D7),
          inactiveTrackColor: const Color(0xFF34343E),
          onChanged: onChanged,
        ),
      ],
    );
  }
}
