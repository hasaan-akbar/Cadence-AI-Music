import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../../shared/enums/playback_status.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/studio_settings_model.dart';
import '../providers/studio_provider.dart';
import '../widgets/bpm_selector.dart';

/// Cadence AI Acoustic Prompt & Mood Calibration screen (SRS Screen 04,
/// §6.4–6.6, §18.5) matching Stitch `cadence_ai_mood_acoustic_selection` and
/// `DESIGN.md`.
///
/// Reuses [StudioSettingsModel] and [StudioProvider] to compose natural-language
/// acoustic prompts, blend target moods, configure harmonic saturation, spatial
/// stage, room atmosphere, tempo, and listening context, and dispatch real
/// synthesis requests to `POST /api/v1/studio/synthesize`.
class AcousticPromptScreen extends StatefulWidget {
  const AcousticPromptScreen({super.key, this.provider});

  /// Optional provider override for tests or isolated route injection.
  final StudioProvider? provider;

  @override
  State<AcousticPromptScreen> createState() => _AcousticPromptScreenState();
}

class _AcousticPromptScreenState extends State<AcousticPromptScreen>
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
  static const Color _secondaryContainer = Color(0xFF0566D9);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _errorColor = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  /// 6 interactive calibration nodes mapped directly to the backend-validated
  /// `SynthesizeStudioDto.allowedMoods`.
  static const List<
    ({
      String moodKey,
      String title,
      String badge,
      String subtitle,
      IconData icon,
      Color accent,
    })
  >
  _moodNodes =
      <
        ({
          String moodKey,
          String title,
          String badge,
          String subtitle,
          IconData icon,
          Color accent,
        })
      >[
        (
          moodKey: 'Deep Focus',
          title: 'Deep Focus',
          badge: 'Steady Flow',
          subtitle: 'Target: Sustained attention & clean melodic structure',
          icon: Icons.center_focus_strong_rounded,
          accent: _primaryContainer,
        ),
        (
          moodKey: 'Melancholic',
          title: 'Nocturnal Solitude',
          badge: 'Slow Ambient',
          subtitle: 'Target: Reflective creative flow, logic & late-night work',
          icon: Icons.bedtime_rounded,
          accent: _secondaryContainer,
        ),
        (
          moodKey: 'Euphoric',
          title: 'Euphoric Uplift',
          badge: 'Uplifting',
          subtitle: 'Target: Bright harmonic momentum & energized drive',
          icon: Icons.bolt_rounded,
          accent: _tertiaryGreen,
        ),
        (
          moodKey: 'Ambient Chill',
          title: 'Ambient Recovery',
          badge: 'Spacious',
          subtitle: 'Target: Soft pads, unhurried textures & gentle drift',
          icon: Icons.nights_stay_rounded,
          accent: _secondaryBlue,
        ),
        (
          moodKey: 'Dark Synth',
          title: 'Cyberpunk Grit',
          badge: 'Analog Drive',
          subtitle: 'Target: High-velocity synthwave & resonant low-end',
          icon: Icons.electric_bolt_rounded,
          accent: _primaryViolet,
        ),
        (
          moodKey: 'Energetic',
          title: 'Kinetic Pulse',
          badge: '130+ BPM',
          subtitle: 'Target: Driving percussion, rhythmic focus & forward pace',
          icon: Icons.graphic_eq_rounded,
          accent: _primaryContainer,
        ),
      ];

  static const List<({String label, IconData icon})> _listeningContexts =
      <({String label, IconData icon})>[
        (label: 'Deep Work', icon: Icons.headphones_rounded),
        (label: 'Midnight Sprint', icon: Icons.directions_run_rounded),
        (label: 'Rainy Commute', icon: Icons.water_drop_rounded),
        (label: 'Stargazing', icon: Icons.auto_awesome_rounded),
        (label: 'Quiet Espresso', icon: Icons.local_cafe_rounded),
      ];

  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late final AnimationController _pulseController;

  StudioProvider? _ownedProvider;
  StudioProvider? _activeProvider;
  String? _lastAuthUserId;
  bool _hasObservedAuth = false;
  String? _promptValidationError;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = _maybeWatch<AuthProvider>(context);
    final currentUserId = auth?.user?.id;

    if (_activeProvider == null) {
      final inherited = _maybeRead<StudioProvider>(context);
      if (widget.provider != null) {
        _activeProvider = widget.provider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = StudioProvider(readAccessToken: auth?.getAccessToken);
        _activeProvider = _ownedProvider;
      }

      if (_promptController.text.isEmpty &&
          _activeProvider!.settings.prompt.isNotEmpty) {
        _promptController.text = _activeProvider!.settings.prompt;
      }

      _lastAuthUserId = currentUserId;
      _hasObservedAuth = true;

      if (!_activeProvider!.hasLoaded && !_activeProvider!.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(_activeProvider?.loadOverview());
        });
      }
      return;
    }

    if (_hasObservedAuth && _lastAuthUserId != currentUserId) {
      final previous = _lastAuthUserId;
      _lastAuthUserId = currentUserId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final provider = _activeProvider;
        if (provider == null) return;
        if (previous != null && currentUserId == null) {
          provider.clearForSignOut();
        }
        unawaited(provider.loadOverview(refresh: provider.hasLoaded));
      });
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _promptController.dispose();
    _scrollController.dispose();
    _ownedProvider?.dispose();
    super.dispose();
  }

  void _syncPulseAnimation(bool shouldPulse) {
    if (shouldPulse && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!shouldPulse && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0;
    }
  }

  String _composePromptFromSettings(StudioSettingsModel settings) {
    final moods = settings.selectedMoods.isNotEmpty
        ? settings.selectedMoods.join(' and ').toLowerCase()
        : 'focused ambient';
    final saturationDesc = _saturationDescriptor(settings.saturation)
        .toLowerCase();
    final spaceDesc = settings.atmosphereSpace == 'punchy_drum_room'
        ? 'tight dry room percussion'
        : 'spacious atmospheric reverb';
    final stageDesc = settings.spatialStage == 'nearfield_studio'
        ? 'nearfield studio stereo imaging'
        : 'wide 3D binaural staging';
    return 'Create a $moods acoustic soundscape for ${settings.listeningContext.toLowerCase()} at ${settings.bpm} BPM in ${settings.musicalKey} with $saturationDesc texture, $spaceDesc, and $stageDesc.';
  }

  void _autoFillPrompt(StudioProvider provider) {
    final generated = _composePromptFromSettings(provider.settings);
    final maxLen = provider.capabilities.maxPromptLength;
    final trimmed = generated.length > maxLen
        ? generated.substring(0, maxLen)
        : generated;
    _promptController.text = trimmed;
    _promptController.selection = TextSelection.fromPosition(
      TextPosition(offset: trimmed.length),
    );
    provider.updatePrompt(trimmed);
    if (_promptValidationError != null) {
      setState(() => _promptValidationError = null);
    }
  }

  void _handleReset(StudioProvider provider) {
    provider.resetAcousticCalibration();
    _promptController.clear();
    setState(() => _promptValidationError = null);
    _showSnackBar('Acoustic calibration reset to defaults.');
  }

  Future<void> _handleApplyAndSynthesize(StudioProvider provider) async {
    final prompt = _promptController.text.trim();
    if (prompt.length < 3) {
      setState(() {
        _promptValidationError = 'Enter an acoustic prompt (at least 3 characters) or tap "Compose from Calibration".';
      });
      if (_scrollController.hasClients) {
        unawaited(
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
          ),
        );
      }
      return;
    }
    if (prompt.length > provider.capabilities.maxPromptLength) {
      setState(() {
        _promptValidationError =
            'Prompt cannot exceed ${provider.capabilities.maxPromptLength} characters.';
      });
      return;
    }
    if (_promptValidationError != null) {
      setState(() => _promptValidationError = null);
    }

    provider.updatePrompt(prompt);
    FocusScope.of(context).unfocus();

    final task = await provider.synthesize();
    if (!mounted) return;
    if (task == null) {
      final err = provider.actionErrorMessage;
      if (err != null && err.isNotEmpty) {
        _showSnackBar(err, isError: true);
      }
      return;
    }

    _showSnackBar(
      task.isCompleted
          ? 'Acoustic prompt synthesized: "${task.title}".'
          : 'Acoustic synthesis queued (${task.status}).',
    );
  }

  Future<void> _playTrack(TrackModel track, {String? contextLabel}) async {
    final playerProvider = _maybeRead<PlayerProvider>(context);
    final queueProvider = _maybeRead<QueueProvider>(context);
    if (playerProvider == null) return;

    if (playerProvider.state.currentTrack?.id == track.id) {
      await playerProvider.togglePlayPause();
      return;
    }

    if (playerProvider.queueProvider == null && queueProvider != null) {
      playerProvider.attachCoordinators(queueProvider: queueProvider);
    }
    await playerProvider.playTrack(
      track,
      queue: <TrackModel>[track],
      queueIndex: 0,
      contextLabel: contextLabel ?? 'Acoustic Prompt Studio',
    );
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
    final hasActiveTrack = playerProvider?.state.currentTrack != null;

    return AnimatedBuilder(
      animation: provider,
      builder: (context, _) {
        _syncPulseAnimation(provider.isProcessing);

        return Scaffold(
          backgroundColor: _surfaceCanvas,
          appBar: _buildAppBar(context),
          body: SafeArea(
            top: false,
            child: RefreshIndicator(
              color: _primaryViolet,
              backgroundColor: _surfaceHigh,
              onRefresh: () => provider.loadOverview(refresh: true),
              child: ListView(
                key: const Key('acoustic_prompt_scroll_view'),
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  _buildSubheader(provider),
                  if (provider.isSessionExpired) ...[
                    const SizedBox(height: 12),
                    _buildSessionExpiredBanner(context),
                  ],
                  if (provider.actionErrorMessage != null &&
                      provider.actionErrorMessage!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildFeedbackBanner(
                      context,
                      key: const Key('acoustic_action_error_banner'),
                      message: provider.actionErrorMessage!,
                      isError: true,
                      onDismiss: provider.clearActionMessages,
                    ),
                  ] else if (provider.successMessage != null &&
                      provider.successMessage!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildFeedbackBanner(
                      context,
                      key: const Key('acoustic_action_success_banner'),
                      message: provider.successMessage!,
                      isError: false,
                      onDismiss: provider.clearActionMessages,
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (provider.isLoading && !provider.hasLoaded) ...[
                    _buildLoadingSkeleton(),
                  ] else if (provider.errorMessage != null &&
                      !provider.hasLoaded) ...[
                    AppErrorWidget(
                      message: provider.errorMessage!,
                      onRetry: () => provider.loadOverview(),
                    ),
                  ] else ...[
                    _buildPromptComposerCard(provider),
                    const SizedBox(height: 16),
                    _buildCalibrationVisualizerCard(provider),
                    const SizedBox(height: 20),
                    _buildMoodSelectionSection(provider),
                    const SizedBox(height: 20),
                    _buildAcousticTextureSection(provider),
                    const SizedBox(height: 20),
                    _buildListeningContextSection(provider),
                    if (provider.lastTask != null &&
                        provider.lastTask!.hasPlayableAudio) ...[
                      const SizedBox(height: 20),
                      _buildLatestResultCard(
                        provider.lastTask!,
                        playerProvider,
                      ),
                    ],
                    if (provider.hiddenGem != null) ...[
                      const SizedBox(height: 20),
                      _buildMatchedInspirationCard(
                        provider.hiddenGem!,
                        playerProvider,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasActiveTrack) const MiniPlayer(floating: true),
                _buildStickyActionFooter(provider),
              ],
            ),
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return AppBar(
      backgroundColor: _surfaceLowest.withValues(alpha: 0.92),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: canPop
          ? IconButton(
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back_rounded, color: _textSecondary),
            )
          : null,
      title: const Text(
        'Mood & Acoustic Prompt',
        style: TextStyle(
          fontFamily: AppFonts.primary,
          color: _textPrimary,
          fontSize: 16.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      actions: [
        if (canPop)
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, color: _textSecondary),
          ),
      ],
    );
  }

  Widget _buildSubheader(StudioProvider provider) {
    final caps = provider.capabilities;
    final settings = provider.settings;
    final String engineLabel;
    final Color dotColor;
    if (provider.isProcessing) {
      engineLabel = 'SYNTHESIZING';
      dotColor = _primaryViolet;
    } else if (caps.audioSynthesisAvailable) {
      engineLabel = 'ACOUSTIC ENGINE READY';
      dotColor = _tertiaryGreen;
    } else {
      engineLabel = 'AUDIO ENGINE OFFLINE';
      dotColor = _outline;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              key: const Key('acoustic_engine_pill'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _surfaceHigh,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _borderColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, _) {
                      final alpha = provider.isProcessing
                          ? 0.35 + (_pulseController.value * 0.65)
                          : 1.0;
                      return Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: dotColor.withValues(alpha: alpha),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 6),
                  Text(
                    engineLabel,
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      color: caps.audioSynthesisAvailable
                          ? _tertiaryGreen
                          : _textSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.graphic_eq_rounded,
                  size: 14,
                  color: _primaryViolet,
                ),
                const SizedBox(width: 4),
                Text(
                  '${settings.bpm} BPM • ${settings.musicalKey}',
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'Sonic Valence Calibration',
          style: TextStyle(
            fontFamily: AppFonts.display,
            color: _textPrimary,
            fontSize: 24,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Compose an acoustic prompt, blend target moods, and sculpt harmonic texture for Cadence Studio synthesis.',
          style: TextStyle(
            fontFamily: AppFonts.primary,
            color: _textSecondary,
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _buildPromptComposerCard(StudioProvider provider) {
    final maxChars = provider.capabilities.maxPromptLength;
    final len = _promptController.text.length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor.withValues(alpha: 0.85)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                size: 17,
                color: _primaryViolet,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Acoustic Prompt',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('acoustic_autofill_prompt_button'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _autoFillPrompt(provider),
                icon: const Icon(
                  Icons.auto_fix_high_rounded,
                  size: 14,
                  color: _secondaryBlue,
                ),
                label: const Text(
                  'Compose from Calibration',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _secondaryBlue,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            decoration: BoxDecoration(
              color: _surfaceLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('acoustic_prompt_input'),
                  controller: _promptController,
                  maxLines: 3,
                  minLines: 2,
                  maxLength: maxChars,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    color: _textPrimary,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                  onChanged: (value) {
                    if (_promptValidationError != null) {
                      setState(() => _promptValidationError = null);
                    }
                    provider.updatePrompt(value);
                  },
                  decoration: const InputDecoration(
                    counterText: '',
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'Describe instrumentation, harmonic mood, space, and pacing...',
                    hintStyle: TextStyle(color: _outline, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '$len / $maxChars',
                    key: const Key('acoustic_prompt_counter'),
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      color: _outline,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_promptValidationError != null) ...[
            const SizedBox(height: 6),
            Text(
              _promptValidationError!,
              key: const Key('acoustic_prompt_error'),
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                color: _errorColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCalibrationVisualizerCard(StudioProvider provider) {
    final settings = provider.settings;
    const baseHeights = <double>[
      0.30,
      0.58,
      0.86,
      0.66,
      0.95,
      0.48,
      0.78,
      0.94,
      0.66,
      0.40,
      0.76,
      0.92,
      0.56,
      0.30,
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor.withValues(alpha: 0.75)),
        gradient: LinearGradient(
          colors: <Color>[
            _primaryContainer.withValues(alpha: 0.12),
            _surfaceLow,
            _secondaryContainer.withValues(alpha: 0.10),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.all_inclusive_rounded,
                size: 18,
                color: _primaryViolet,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Acoustic Calibration Profile',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${settings.selectedMoods.length} ${settings.selectedMoods.length == 1 ? 'mood' : 'moods'}',
                key: const Key('acoustic_mood_count_label'),
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _primaryViolet,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 36,
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (context, _) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: List<Widget>.generate(baseHeights.length, (i) {
                    final saturationScale = 0.75 + (settings.saturation / 400);
                    final animOffset = provider.isProcessing
                        ? ((i.isEven ? 1 : -1) *
                              (_pulseController.value - 0.5) *
                              0.25)
                        : 0.0;
                    final factor =
                        (baseHeights[i] * saturationScale + animOffset).clamp(
                          0.18,
                          1.0,
                        );
                    final Color color;
                    if (i == 9) {
                      color = _tertiaryGreen;
                    } else if (i == 5 || i == 6 || i == 12) {
                      color = _secondaryBlue;
                    } else {
                      color = _primaryViolet;
                    }
                    return Container(
                      width: 4.5,
                      height: 36 * factor,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _spatialStageLabel(settings.spatialStage),
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                _atmosphereLabel(settings.atmosphereSpace),
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMoodSelectionSection(StudioProvider provider) {
    final selected = provider.settings.selectedMoods;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.psychology_rounded, size: 20, color: _primaryViolet),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Target Mood & State Nodes',
                style: TextStyle(
                  fontFamily: AppFonts.primary,
                  color: _textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              'Tap to blend',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                color: _textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...List<Widget>.generate(_moodNodes.length, (i) {
          final node = _moodNodes[i];
          final isSelected = selected.contains(node.moodKey);
          return Padding(
            padding: EdgeInsets.only(
              bottom: i == _moodNodes.length - 1 ? 0 : 9,
            ),
            child: Material(
              color: isSelected ? _surfaceContainer : _surfaceLow,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: Key('acoustic_mood_${node.moodKey}'),
                onTap: () => provider.toggleMood(node.moodKey),
                child: Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? node.accent.withValues(alpha: 0.65)
                          : _borderColor.withValues(alpha: 0.7),
                    ),
                    gradient: isSelected
                        ? LinearGradient(
                            colors: <Color>[
                              node.accent.withValues(alpha: 0.18),
                              _surfaceContainer,
                            ],
                          )
                        : null,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: isSelected ? node.accent : _surfaceHigh,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          node.icon,
                          size: 21,
                          color: isSelected ? _onPrimary : _textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    node.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: AppFonts.primary,
                                      color: _textPrimary,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _surfaceVariant,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    node.badge,
                                    style: TextStyle(
                                      fontFamily: AppFonts.interactive,
                                      color: isSelected
                                          ? _primaryViolet
                                          : _textSecondary,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              node.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppFonts.primary,
                                color: _textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected ? node.accent : _surfaceHigh,
                        ),
                        child: Icon(
                          isSelected ? Icons.check_rounded : Icons.add_rounded,
                          size: 17,
                          color: isSelected ? _onPrimary : _outline,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildAcousticTextureSection(StudioProvider provider) {
    final settings = provider.settings;
    final saturationDesc = _saturationDescriptor(settings.saturation);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.equalizer_rounded, size: 20, color: _primaryViolet),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Acoustic Texture & Space',
                style: TextStyle(
                  fontFamily: AppFonts.primary,
                  color: _textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Harmonic Saturation
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor.withValues(alpha: 0.7)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Harmonic Saturation',
                    style: TextStyle(
                      fontFamily: AppFonts.primary,
                      color: _textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${settings.saturation}% $saturationDesc',
                    key: const Key('acoustic_saturation_label'),
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      color: _primaryViolet,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  activeTrackColor: _primaryContainer,
                  inactiveTrackColor: _surfaceVariant,
                  thumbColor: _primaryViolet,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 7,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 14,
                  ),
                ),
                child: Slider(
                  key: const Key('acoustic_saturation_slider'),
                  value: settings.saturation.clamp(0, 100).toDouble(),
                  min: 0,
                  max: 100,
                  divisions: 20,
                  onChanged: (v) => provider.updateSaturation(v.round()),
                ),
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '0% Clean',
                    style: TextStyle(color: _outline, fontSize: 10),
                  ),
                  Text(
                    '50% Warm Analog',
                    style: TextStyle(color: _outline, fontSize: 10),
                  ),
                  Text(
                    '100% Grit',
                    style: TextStyle(color: _outline, fontSize: 10),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Spatial Audio Stage Toggle
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor.withValues(alpha: 0.7)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Spatial Staging Target',
                    style: TextStyle(
                      fontFamily: AppFonts.primary,
                      color: _textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Stereo Profile',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      color: _secondaryBlue,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: _surfaceVariant,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _SpatialOptionButton(
                      key: const Key('acoustic_spatial_binaural'),
                      label: '3D Binaural Stage',
                      icon: Icons.spatial_audio_rounded,
                      selected: settings.spatialStage == 'binaural_3d',
                      onTap: () => provider.updateSpatialStage('binaural_3d'),
                    ),
                    const SizedBox(width: 6),
                    _SpatialOptionButton(
                      key: const Key('acoustic_spatial_nearfield'),
                      label: 'Nearfield Studio',
                      icon: Icons.speaker_rounded,
                      selected: settings.spatialStage == 'nearfield_studio',
                      onTap: () =>
                          provider.updateSpatialStage('nearfield_studio'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Atmosphere & Space Cards
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor.withValues(alpha: 0.7)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Atmosphere & Room Space',
                style: TextStyle(
                  fontFamily: AppFonts.primary,
                  color: _textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _AtmosphereRoomCard(
                      key: const Key('acoustic_space_cathedral'),
                      title: 'Ethereal Cathedral',
                      subtitle: 'Long Decay • Spacious',
                      icon: Icons.account_balance_rounded,
                      selected:
                          settings.atmosphereSpace == 'ethereal_cathedral',
                      onTap: () =>
                          provider.updateAtmosphereSpace('ethereal_cathedral'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _AtmosphereRoomCard(
                      key: const Key('acoustic_space_drum_room'),
                      title: 'Punchy Drum Room',
                      subtitle: 'Short Decay • Dry & Tight',
                      icon: Icons.square_foot_rounded,
                      selected: settings.atmosphereSpace == 'punchy_drum_room',
                      onTap: () =>
                          provider.updateAtmosphereSpace('punchy_drum_room'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              BpmSelector(bpm: settings.bpm, onChanged: provider.updateBpm),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildListeningContextSection(StudioProvider provider) {
    final activeContext = provider.settings.listeningContext;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Listening Context',
              style: TextStyle(
                fontFamily: AppFonts.primary,
                color: _textPrimary,
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'Activity anchor',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                color: _textSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _listeningContexts.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final item = _listeningContexts[index];
              final selected = activeContext == item.label;
              return Material(
                color: selected ? _primaryContainer : _surfaceContainer,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('acoustic_context_${item.label}'),
                  onTap: () => provider.updateListeningContext(item.label),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.icon,
                          size: 15,
                          color: selected ? _onPrimary : _primaryViolet,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            color: selected ? _onPrimary : _textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLatestResultCard(
    StudioTaskModel task,
    PlayerProvider? playerProvider,
  ) {
    final track = task.toPlayableTrack();
    if (track == null) return const SizedBox.shrink();
    final isPlaying =
        playerProvider?.state.currentTrack?.id == track.id &&
        playerProvider?.state.status == PlaybackStatus.playing;

    return Container(
      key: Key('acoustic_result_card_${task.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _tertiaryGreen.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          PlaylistCover(
            coverUrl: track.artworkUrl,
            size: 52,
            borderRadius: 10,
            isAiGenerated: true,
            seedKey: task.id,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SYNTHESIS READY',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _tertiaryGreen,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    color: _textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${task.bpm} BPM • ${task.musicalKey}',
                  style: const TextStyle(color: _textSecondary, fontSize: 11.5),
                ),
              ],
            ),
          ),
          Material(
            color: _primaryViolet,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: Key('acoustic_result_play_${task.id}'),
              onTap: () => _playTrack(track, contextLabel: task.title),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 22,
                  color: _onPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMatchedInspirationCard(
    TrackModel track,
    PlayerProvider? playerProvider,
  ) {
    final isPlaying =
        playerProvider?.state.currentTrack?.id == track.id &&
        playerProvider?.state.status == PlaybackStatus.playing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Matched Aesthetic Inspiration',
          style: TextStyle(
            fontFamily: AppFonts.primary,
            color: _textPrimary,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          key: Key('acoustic_inspiration_track_${track.id}'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor.withValues(alpha: 0.8)),
          ),
          child: Row(
            children: [
              PlaylistCover(
                coverUrl: track.artworkUrl,
                size: 56,
                borderRadius: 10,
                seedKey: track.id.isNotEmpty ? track.id : track.title,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'CATALOG REFERENCE',
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: _primaryViolet,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.primary,
                        color: _textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      track.albumTitle?.isNotEmpty == true
                          ? '${track.artistName} • ${track.albumTitle}'
                          : track.artistName,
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
              Material(
                color: isPlaying ? _primaryViolet : _surfaceHigh,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('acoustic_inspiration_play_${track.id}'),
                  onTap: () =>
                      _playTrack(track, contextLabel: 'Acoustic Inspiration'),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 22,
                      color: isPlaying ? _onPrimary : _primaryViolet,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStickyActionFooter(StudioProvider provider) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: _surfaceLowest.withValues(alpha: 0.96),
        border: const Border(top: BorderSide(color: _borderColor)),
      ),
      child: Row(
        children: [
          TextButton.icon(
            key: const Key('acoustic_reset_button'),
            style: TextButton.styleFrom(
              foregroundColor: _textSecondary,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
            onPressed: provider.isProcessing
                ? null
                : () => _handleReset(provider),
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: const Text(
              'Reset',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 48,
              child: FilledButton.icon(
                key: const Key('acoustic_apply_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryContainer,
                  foregroundColor: _onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: provider.isProcessing
                    ? null
                    : () => _handleApplyAndSynthesize(provider),
                icon: provider.isProcessing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: _onPrimary,
                        ),
                      )
                    : const Icon(Icons.tune_rounded, size: 19),
                label: Text(
                  provider.isProcessing
                      ? 'Synthesizing...'
                      : 'Apply & Synthesize',
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionExpiredBanner(BuildContext context) {
    return Container(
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
              'Your session expired. Sign in again to run acoustic synthesis.',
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

  Widget _buildFeedbackBanner(
    BuildContext context, {
    required Key key,
    required String message,
    required bool isError,
    required VoidCallback onDismiss,
  }) {
    final suggestsSignIn = isError && message.toLowerCase().contains('sign in');
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (isError ? _errorColor : _tertiaryGreen).withValues(
            alpha: 0.55,
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.task_alt_rounded,
            color: isError ? _errorColor : _tertiaryGreen,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: _textPrimary, fontSize: 12),
            ),
          ),
          if (suggestsSignIn)
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
              child: const Text('Sign In'),
            )
          else
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded, size: 16, color: _outline),
            ),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return Column(
      key: const Key('acoustic_loading_skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 140,
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          height: 180,
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ],
    );
  }

  String _saturationDescriptor(int value) {
    if (value < 30) return 'Clean Solid-State';
    if (value < 75) return 'Warm Analog';
    return 'Industrial Grit';
  }

  String _spatialStageLabel(String stage) {
    return stage == 'nearfield_studio'
        ? 'Nearfield Studio'
        : '3D Binaural Stage';
  }

  String _atmosphereLabel(String space) {
    return space == 'punchy_drum_room'
        ? 'Punchy Drum Room'
        : 'Ethereal Cathedral';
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

class _SpatialOptionButton extends StatelessWidget {
  const _SpatialOptionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected ? const Color(0xFF1B1B24) : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 40,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? const Color(0xFFD0BCFF)
                      : const Color(0xFFCBC3D7),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      color: selected
                          ? const Color(0xFFE4E1EE)
                          : const Color(0xFFCBC3D7),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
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
}

class _AtmosphereRoomCard extends StatelessWidget {
  const _AtmosphereRoomCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF1F1F28) : const Color(0xFF292933),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? const Color(0xFFD0BCFF).withValues(alpha: 0.6)
                  : const Color(0xFF28283F),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(
                    icon,
                    size: 19,
                    color: selected
                        ? const Color(0xFFD0BCFF)
                        : const Color(0xFFCBC3D7),
                  ),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? const Color(0xFFD0BCFF)
                          : const Color(0xFF34343E),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppFonts.primary,
                  color: Color(0xFFE4E1EE),
                  fontSize: 13.5,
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
                  color: Color(0xFFCBC3D7),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
