import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_empty_state.dart';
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
import '../widgets/synthesis_parameter_panel.dart';

/// Cadence AI Studio screen (SRS Screen 45 & Screen 04, §6.4–6.6, §18.5)
/// matching Stitch `cadence_ai_studio_generator` and `DESIGN.md`.
///
/// Connects strictly to the Dart backend (`/api/v1/studio`) and configured
/// AI/audio-processing engine; never simulates successful audio generation when
/// the upstream audio engine is unconfigured or fails.
class AiStudioScreen extends StatefulWidget {
  const AiStudioScreen({super.key, this.provider});

  /// Optional provider override for tests or isolated route injection.
  final StudioProvider? provider;

  @override
  State<AiStudioScreen> createState() => _AiStudioScreenState();
}

class _AiStudioScreenState extends State<AiStudioScreen>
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

  static const List<
    ({
      String label,
      String prompt,
      List<String> moods,
      int bpm,
      IconData icon,
      Color color,
    })
  >
  _promptInspirations =
      <
        ({
          String label,
          String prompt,
          List<String> moods,
          int bpm,
          IconData icon,
          Color color,
        })
      >[
        (
          label: 'Late-night highway drive',
          prompt: 'Late-night highway drive through misty neon rain with analog synth pulses',
          moods: <String>['Dark Synth'],
          bpm: 118,
          icon: Icons.navigation_rounded,
          color: _primaryViolet,
        ),
        (
          label: 'Deep focus coding flow',
          prompt: 'Deep focus coding flow with steady lo-fi polyrhythms and warm sub-bass',
          moods: <String>['Deep Focus'],
          bpm: 96,
          icon: Icons.terminal_rounded,
          color: _secondaryBlue,
        ),
        (
          label: 'Melodic Lo-Fi study session',
          prompt: 'Melodic lo-fi study session with warm vinyl texture and gentle piano chords',
          moods: <String>['Ambient Chill'],
          bpm: 84,
          icon: Icons.local_cafe_rounded,
          color: _tertiaryGreen,
        ),
        (
          label: 'High-tempo gym cardio',
          prompt: 'High-tempo gym cardio with 140 BPM driving industrial techno percussion',
          moods: <String>['Energetic'],
          bpm: 140,
          icon: Icons.bolt_rounded,
          color: _errorColor,
        ),
      ];

  static const List<
    ({
      String name,
      String subtitle,
      int energyTarget,
      int suggestedBpm,
      Color accent,
    })
  >
  _moodMatrix =
      <
        ({
          String name,
          String subtitle,
          int energyTarget,
          int suggestedBpm,
          Color accent,
        })
      >[
        (
          name: 'Energetic',
          subtitle: '135 BPM • Drive',
          energyTarget: 88,
          suggestedBpm: 135,
          accent: _primaryViolet,
        ),
        (
          name: 'Melancholic',
          subtitle: 'Slow Ambient • Felt',
          energyTarget: 32,
          suggestedBpm: 76,
          accent: _secondaryBlue,
        ),
        (
          name: 'Deep Focus',
          subtitle: 'Steady Flow • Minimal',
          energyTarget: 54,
          suggestedBpm: 98,
          accent: _primaryViolet,
        ),
        (
          name: 'Euphoric',
          subtitle: 'Uplifting House',
          energyTarget: 91,
          suggestedBpm: 126,
          accent: _tertiaryGreen,
        ),
        (
          name: 'Ambient Chill',
          subtitle: 'Warm Pads • Spacious',
          energyTarget: 24,
          suggestedBpm: 72,
          accent: _secondaryBlue,
        ),
        (
          name: 'Dark Synth',
          subtitle: 'Cyber & Low-End',
          energyTarget: 76,
          suggestedBpm: 118,
          accent: _primaryViolet,
        ),
      ];

  final TextEditingController _promptController = TextEditingController();
  final FocusNode _promptFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  late final AnimationController _pulseController;

  StudioProvider? _ownedProvider;
  StudioProvider? _activeProvider;
  String? _lastAuthUserId;
  bool _hasObservedAuth = false;
  bool _showStemWeights = false;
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
    _promptFocusNode.dispose();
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

  Future<void> _handleSynthesize(StudioProvider provider) async {
    final text = _promptController.text.trim();
    if (text.length < 3) {
      setState(() {
        _promptValidationError = 'Describe the soundscape you want to synthesize (at least 3 characters).';
      });
      return;
    }
    if (text.length > provider.capabilities.maxPromptLength) {
      setState(() {
        _promptValidationError =
            'Prompt cannot exceed ${provider.capabilities.maxPromptLength} characters.';
      });
      return;
    }
    if (_promptValidationError != null) {
      setState(() => _promptValidationError = null);
    }

    provider.updatePrompt(text);
    FocusScope.of(context).unfocus();

    final task = await provider.synthesize();
    if (!mounted) return;

    if (task == null) {
      final message = provider.actionErrorMessage;
      if (message != null && message.isNotEmpty) {
        _showSnackBar(message, isError: true);
      }
      return;
    }

    _showSnackBar(
      task.isCompleted
          ? 'Soundscape "${task.title}" ready to play.'
          : 'Synthesis job "${task.title}" queued (${task.status}).',
    );
  }

  Future<void> _playTrack(TrackModel track, {String? contextLabel}) async {
    final playerProvider = _maybeRead<PlayerProvider>(context);
    final queueProvider = _maybeRead<QueueProvider>(context);

    final isSameTrack = playerProvider?.state.currentTrack?.id == track.id;
    if (isSameTrack && playerProvider != null) {
      await playerProvider.togglePlayPause();
      return;
    }

    if (playerProvider != null) {
      if (playerProvider.queueProvider == null && queueProvider != null) {
        playerProvider.attachCoordinators(queueProvider: queueProvider);
      }
      await playerProvider.playTrack(
        track,
        queue: <TrackModel>[track],
        queueIndex: 0,
        contextLabel: contextLabel ?? 'Cadence AI Studio',
      );
    }
  }

  void _applyPreset(
    StudioProvider provider,
    String prompt, {
    List<String>? moods,
    int? bpm,
  }) {
    _promptController.text = prompt;
    _promptController.selection = TextSelection.fromPosition(
      TextPosition(offset: _promptController.text.length),
    );
    if (_promptValidationError != null) {
      setState(() => _promptValidationError = null);
    }
    provider.applyPromptPreset(prompt, moods: moods, bpm: bpm);
    _promptFocusNode.requestFocus();
  }

  void _handleRemixTask(StudioProvider provider, StudioTaskModel task) {
    provider.remixTask(task);
    _promptController.text = task.prompt;
    _promptController.selection = TextSelection.fromPosition(
      TextPosition(offset: _promptController.text.length),
    );
    if (_promptValidationError != null) {
      setState(() => _promptValidationError = null);
    }
    if (_scrollController.hasClients) {
      unawaited(
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        ),
      );
    }
    _showSnackBar('Loaded "${task.title}" into composer.');
  }

  Future<void> _handleDeleteTask(
    StudioProvider provider,
    StudioTaskModel task,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceHigh,
        title: const Text(
          'Delete Studio Session',
          style: TextStyle(color: _textPrimary),
        ),
        content: Text(
          'Remove "${task.title}" from your recent syntheses?',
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

    final deleted = await provider.deleteTask(task.id);
    if (!mounted) return;
    if (deleted) {
      _showSnackBar('Removed "${task.title}".');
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

    final authProvider = _maybeWatch<AuthProvider>(context);
    final playerProvider = _maybeWatch<PlayerProvider>(context);
    final hasActiveTrack = playerProvider?.state.currentTrack != null;

    return AnimatedBuilder(
      animation: provider,
      builder: (context, _) {
        _syncPulseAnimation(provider.isProcessing);

        return Scaffold(
          backgroundColor: _surfaceCanvas,
          appBar: _buildAppBar(context, authProvider),
          body: SafeArea(
            top: false,
            child: RefreshIndicator(
              color: _primaryViolet,
              backgroundColor: _surfaceHigh,
              onRefresh: () => provider.loadOverview(refresh: true),
              child: ListView(
                key: const Key('ai_studio_scroll_view'),
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                children: [
                  _buildEditorialHeader(provider),
                  if (provider.isSessionExpired) ...[
                    const SizedBox(height: 12),
                    _buildSessionExpiredBanner(context),
                  ],
                  if (provider.actionErrorMessage != null &&
                      provider.actionErrorMessage!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildFeedbackBanner(
                      context,
                      key: const Key('studio_action_error_banner'),
                      message: provider.actionErrorMessage!,
                      isError: true,
                      onDismiss: provider.clearActionMessages,
                    ),
                  ] else if (provider.successMessage != null &&
                      provider.successMessage!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildFeedbackBanner(
                      context,
                      key: const Key('studio_action_success_banner'),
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
                    _buildPromptEngineCard(provider),
                    const SizedBox(height: 22),
                    _buildMoodMatrixSection(provider),
                    const SizedBox(height: 22),
                    _buildParametersSection(context, provider),
                    const SizedBox(height: 22),
                    _buildTasteRadarSection(provider, playerProvider),
                    const SizedBox(height: 22),
                    _buildRecentSynthesesSection(
                      context,
                      provider,
                      playerProvider,
                    ),
                  ],
                ],
              ),
            ),
          ),
          bottomNavigationBar: hasActiveTrack
              ? const SafeArea(top: false, child: MiniPlayer(floating: true))
              : null,
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    AuthProvider? authProvider,
  ) {
    final canPop = Navigator.of(context).canPop();
    final isSignedIn = authProvider?.isAuthenticated ?? false;

    return AppBar(
      backgroundColor: _surfaceCanvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      automaticallyImplyLeading: false,
      titleSpacing: canPop ? 4 : 16,
      leading: canPop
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
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderColor),
            ),
            child: const Icon(
              Icons.graphic_eq_rounded,
              color: _primaryViolet,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Cadence',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                ),
              ),
              Text(
                'AI MUSIC STUDIO',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _textSecondary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Notifications',
          onPressed: () =>
              Navigator.of(context).pushNamed(RouteNames.notifications),
          icon: const Icon(Icons.notifications_outlined, color: _textSecondary),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Tooltip(
            message: isSignedIn ? 'Profile' : 'Sign In',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(
                context,
              ).pushNamed(isSignedIn ? RouteNames.profile : RouteNames.signIn),
              child: Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: _primaryViolet,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person_rounded,
                  size: 18,
                  color: _onPrimary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEditorialHeader(StudioProvider provider) {
    final caps = provider.capabilities;
    final kicker = caps.audioSynthesisAvailable
        ? 'STUDIO ENGINE • ${caps.provider.toUpperCase()}'
        : 'STUDIO SYNTHESIZER';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.graphic_eq_rounded,
              size: 17,
              color: _primaryViolet,
            ),
            const SizedBox(width: 6),
            Text(
              kicker,
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                color: _primaryViolet,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Cadence AI Studio',
          style: TextStyle(
            fontFamily: AppFonts.display,
            color: _textPrimary,
            fontSize: 27,
            fontWeight: FontWeight.w700,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Prompt, configure, and dispatch soundscape synthesis through your backend audio engine.',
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

  Widget _buildPromptEngineCard(StudioProvider provider) {
    final caps = provider.capabilities;
    final maxChars = caps.maxPromptLength;
    final currentLen = _promptController.text.length;

    final String statusText;
    final Color statusDotColor;
    if (provider.isProcessing) {
      statusText = 'Synthesizing...';
      statusDotColor = _primaryViolet;
    } else if (caps.audioSynthesisAvailable) {
      statusText = 'Engine Ready';
      statusDotColor = _tertiaryGreen;
    } else {
      statusText = 'Audio Engine Offline';
      statusDotColor = _outline;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor.withValues(alpha: 0.85)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.psychology_rounded,
                size: 19,
                color: _secondaryBlue,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Acoustic Natural Language',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _secondaryBlue,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                key: const Key('studio_engine_status_pill'),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: _surfaceVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, _) {
                        final opacity = provider.isProcessing
                            ? 0.4 + (_pulseController.value * 0.6)
                            : 1.0;
                        return Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: statusDotColor.withValues(alpha: opacity),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: _textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            decoration: BoxDecoration(
              color: _surfaceLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _promptFocusNode.hasFocus
                    ? _primaryViolet.withValues(alpha: 0.7)
                    : _borderColor.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('studio_prompt_input'),
                  controller: _promptController,
                  focusNode: _promptFocusNode,
                  maxLines: 3,
                  minLines: 3,
                  maxLength: maxChars,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    color: _textPrimary,
                    fontSize: 14,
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
                    hintText: "e.g., 'Create a brooding cyberpunk soundscape for a rainy night drive with warm 808s and analog synth leads'",
                    hintStyle: TextStyle(color: _outline, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${provider.settings.bpm} BPM • ${provider.settings.musicalKey}',
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: _outline,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      '$currentLen / $maxChars',
                      key: const Key('studio_char_counter'),
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: currentLen > maxChars ? _errorColor : _outline,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_promptValidationError != null) ...[
            const SizedBox(height: 6),
            Text(
              _promptValidationError!,
              key: const Key('studio_prompt_error'),
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                color: _errorColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (provider.hasLoaded && !caps.audioSynthesisAvailable) ...[
            const SizedBox(height: 10),
            Container(
              key: const Key('studio_unconfigured_notice'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: _surfaceLowest.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _borderColor),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: _secondaryBlue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      caps.statusMessage ?? 'No external AI audio synthesis service is configured on the server yet.',
                      style: const TextStyle(
                        fontFamily: AppFonts.primary,
                        color: _textSecondary,
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              key: const Key('studio_generate_button'),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryContainer,
                foregroundColor: _onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: provider.isProcessing
                  ? null
                  : () => _handleSynthesize(provider),
              icon: provider.isProcessing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: _onPrimary,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded, size: 20),
              label: Text(
                provider.isProcessing
                    ? 'Synthesizing Soundscape...'
                    : 'Generate Soundscape',
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'INSTANT INSPIRATION',
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              color: _textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _promptInspirations.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = _promptInspirations[index];
                return Material(
                  color: _surfaceHigh,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: Key('studio_inspiration_$index'),
                    onTap: () => _applyPreset(
                      provider,
                      item.prompt,
                      moods: item.moods,
                      bpm: item.bpm,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(item.icon, size: 14, color: item.color),
                          const SizedBox(width: 6),
                          Text(
                            item.label,
                            style: const TextStyle(
                              fontFamily: AppFonts.interactive,
                              color: _textPrimary,
                              fontSize: 11.5,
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
      ),
    );
  }

  Widget _buildMoodMatrixSection(StudioProvider provider) {
    final selectedMoods = provider.settings.selectedMoods;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.tune_rounded, size: 20, color: _primaryViolet),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Mood & Energy Matrix',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              selectedMoods.isEmpty
                  ? 'Tap to fuse'
                  : '${selectedMoods.length} selected',
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                color: _textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.52,
          ),
          itemCount: _moodMatrix.length,
          itemBuilder: (context, index) {
            final mood = _moodMatrix[index];
            final selected = selectedMoods.contains(mood.name);

            return Material(
              color: selected ? _surfaceHigh : _surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: Key('studio_mood_${mood.name}'),
                onTap: () => provider.toggleMood(mood.name),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? _primaryViolet.withValues(alpha: 0.65)
                          : _borderColor.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  mood.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: AppFonts.primary,
                                    color: _textPrimary,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  mood.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: AppFonts.interactive,
                                    color: selected
                                        ? _primaryViolet
                                        : _textSecondary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (selected)
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 18,
                              color: _primaryViolet,
                            ),
                        ],
                      ),
                      Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Target Energy',
                                style: TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  color: _textSecondary,
                                  fontSize: 10,
                                ),
                              ),
                              Text(
                                '${mood.energyTarget}%',
                                style: TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  color: mood.accent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              minHeight: 4,
                              value: mood.energyTarget / 100.0,
                              backgroundColor: _surfaceVariant,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                mood.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildParametersSection(
    BuildContext context,
    StudioProvider provider,
  ) {
    final settings = provider.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.equalizer_rounded,
              size: 19,
              color: _secondaryBlue,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Synthesis Parameters',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              key: const Key('studio_toggle_stems_button'),
              onPressed: () =>
                  setState(() => _showStemWeights = !_showStemWeights),
              child: Text(
                _showStemWeights ? 'Hide Stems' : 'Stem Weights',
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
        const SizedBox(height: 10),
        SynthesisParameterPanel(
          bpm: settings.bpm,
          musicalKey: settings.musicalKey,
          supportedKeys: provider.capabilities.supportedKeys,
          durationSeconds: settings.durationSeconds,
          coherence: settings.coherence,
          vocalsVolume: settings.vocalsVolume,
          drumsVolume: settings.drumsVolume,
          bassVolume: settings.bassVolume,
          otherVolume: settings.otherVolume,
          showStemWeights: _showStemWeights,
          onBpmChanged: provider.updateBpm,
          onKeyChanged: provider.updateMusicalKey,
          onDurationChanged: provider.updateDurationSeconds,
          onCoherenceChanged: provider.updateCoherence,
          onStemVolumeChanged: provider.updateStemVolume,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _textPrimary,
                  backgroundColor: _surfaceContainer,
                  side: const BorderSide(color: _borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () =>
                    Navigator.of(context).pushNamed(RouteNames.acousticPrompt),
                icon: const Icon(
                  Icons.auto_fix_high_rounded,
                  size: 16,
                  color: _primaryViolet,
                ),
                label: const Text(
                  'Acoustic Prompt',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _textPrimary,
                  backgroundColor: _surfaceContainer,
                  side: const BorderSide(color: _borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () =>
                    Navigator.of(context).pushNamed(RouteNames.stemIsolation),
                icon: const Icon(
                  Icons.layers_rounded,
                  size: 16,
                  color: _secondaryBlue,
                ),
                label: const Text(
                  'Stem Isolation',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTasteRadarSection(
    StudioProvider provider,
    PlayerProvider? playerProvider,
  ) {
    final profile = provider.tasteProfile;
    final gem = provider.hiddenGem;
    final currentTrackId = playerProvider?.state.currentTrack?.id;
    final isGemPlaying =
        gem != null &&
        currentTrackId == gem.id &&
        playerProvider?.state.status == PlaybackStatus.playing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.radar_rounded, size: 20, color: _secondaryBlue),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Acoustic Taste Radar',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              profile.hasProfileData
                  ? '${profile.sampleCount} tracks analyzed'
                  : 'Awaiting history',
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                color: _textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          key: const Key('studio_taste_radar_card'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _borderColor.withValues(alpha: 0.8)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 104,
                    height: 104,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size.square(104),
                          painter: _AcousticRadarPainter(
                            hasData: profile.hasProfileData,
                            melodic: (profile.melodicDensity ?? 0) / 100.0,
                            electronic:
                                (profile.electronicResonance ?? 0) / 100.0,
                            harmonic: (profile.harmonicComplexity ?? 0) / 100.0,
                          ),
                        ),
                        const Icon(
                          Icons.audiotrack_rounded,
                          size: 18,
                          color: _primaryViolet,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: profile.hasProfileData
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _TasteMetricRow(
                                label: 'Melodic Density',
                                percent: profile.melodicDensity ?? 0,
                                color: _primaryViolet,
                              ),
                              const SizedBox(height: 8),
                              _TasteMetricRow(
                                label: 'Electronic Resonance',
                                percent: profile.electronicResonance ?? 0,
                                color: _secondaryBlue,
                              ),
                              const SizedBox(height: 8),
                              _TasteMetricRow(
                                label: 'Harmonic Complexity',
                                percent: profile.harmonicComplexity ?? 0,
                                color: _tertiaryGreen,
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'No listening profile yet',
                                style: TextStyle(
                                  fontFamily: AppFonts.primary,
                                  color: _textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                provider.isAuthenticated
                                    ? 'Play or like catalog tracks so Cadence can compute your acoustic profile from real listening history.'
                                    : 'Sign in and listen to tracks to compute your personal Acoustic Taste Radar.',
                                style: const TextStyle(
                                  fontFamily: AppFonts.primary,
                                  color: _textSecondary,
                                  fontSize: 12,
                                  height: 1.38,
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
              if (gem != null) ...[
                const SizedBox(height: 14),
                Container(
                  key: Key('studio_hidden_gem_${gem.id}'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _surfaceHigh,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      PlaylistCover(
                        coverUrl: gem.artworkUrl,
                        size: 52,
                        borderRadius: 9,
                        seedKey: gem.id.isNotEmpty ? gem.id : gem.title,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.auto_fix_high_rounded,
                                  size: 13,
                                  color: _tertiaryGreen,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'CURATED HIDDEN GEM',
                                  style: TextStyle(
                                    fontFamily: AppFonts.interactive,
                                    color: _tertiaryGreen,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              gem.title,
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
                              gem.albumTitle?.isNotEmpty == true
                                  ? '${gem.artistName} • ${gem.albumTitle}'
                                  : gem.artistName,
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
                      const SizedBox(width: 8),
                      Material(
                        color: isGemPlaying ? _primaryViolet : _surfaceVariant,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('studio_hidden_gem_play_${gem.id}'),
                          onTap: () => _playTrack(
                            gem,
                            contextLabel: 'Studio Hidden Gem',
                          ),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              isGemPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 22,
                              color: isGemPlaying ? _onPrimary : _textPrimary,
                            ),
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
      ],
    );
  }

  Widget _buildRecentSynthesesSection(
    BuildContext context,
    StudioProvider provider,
    PlayerProvider? playerProvider,
  ) {
    final tasks = provider.recentTasks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.history_rounded, size: 20, color: _textSecondary),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Recent Syntheses',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              '${tasks.length} ${tasks.length == 1 ? 'session' : 'sessions'}',
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                color: _primaryViolet,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (!provider.isAuthenticated && tasks.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _borderColor),
            ),
            child: AppEmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'Sign in to track your studio syntheses',
              subtitle: 'Authenticated sessions are stored privately under your Cadence account.',
              action: FilledButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed(RouteNames.signIn),
                child: const Text('Sign In'),
              ),
            ),
          ),
        ] else if (tasks.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _borderColor),
            ),
            child: const AppEmptyState(
              icon: Icons.auto_awesome_outlined,
              title: 'No studio syntheses yet',
              subtitle: 'Compose an acoustic prompt above and run synthesis when an audio engine is connected.',
            ),
          ),
        ] else ...[
          ...List<Widget>.generate(tasks.length, (index) {
            final task = tasks[index];
            final playable = task.toPlayableTrack();
            final isPlaying =
                playable != null &&
                playerProvider?.state.currentTrack?.id == playable.id &&
                playerProvider?.state.status == PlaybackStatus.playing;

            return Padding(
              padding: EdgeInsets.only(
                bottom: index == tasks.length - 1 ? 0 : 10,
              ),
              child: _StudioTaskCard(
                task: task,
                isPlaying: isPlaying,
                onRemix: () => _handleRemixTask(provider, task),
                onPlay: playable != null
                    ? () => _playTrack(playable, contextLabel: task.title)
                    : null,
                onDelete: () => _handleDeleteTask(provider, task),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildSessionExpiredBanner(BuildContext context) {
    return Container(
      key: const Key('studio_session_expired_banner'),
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
              'Your session expired. Sign in again to run studio synthesis.',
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
      key: const Key('studio_loading_skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 220,
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        const SizedBox(height: 16),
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

class _TasteMetricRow extends StatelessWidget {
  const _TasteMetricRow({
    required this.label,
    required this.percent,
    required this.color,
  });

  final String label;
  final int percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final clamped = percent.clamp(0, 100);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                color: Color(0xFFE4E1EE),
                fontSize: 12,
              ),
            ),
            Text(
              '$clamped%',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            minHeight: 4,
            value: clamped / 100.0,
            backgroundColor: const Color(0xFF34343E),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _AcousticRadarPainter extends CustomPainter {
  const _AcousticRadarPainter({
    required this.hasData,
    required this.melodic,
    required this.electronic,
    required this.harmonic,
  });

  final bool hasData;
  final double melodic;
  final double electronic;
  final double harmonic;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = (math.min(size.width, size.height) / 2) - 6;

    final guidePaint = Paint()
      ..color = const Color(0xFF34343E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (final scale in const <double>[1.0, 0.66, 0.34]) {
      canvas.drawPath(_hexagon(center, maxRadius * scale), guidePaint);
    }

    if (!hasData) return;

    final values = <double>[
      melodic.clamp(0.18, 1.0),
      electronic.clamp(0.18, 1.0),
      harmonic.clamp(0.18, 1.0),
      ((melodic + harmonic) / 2).clamp(0.18, 1.0),
      ((electronic + melodic) / 2).clamp(0.18, 1.0),
      ((harmonic + electronic) / 2).clamp(0.18, 1.0),
    ];

    final dataPath = Path();
    for (var i = 0; i < 6; i++) {
      final angle = (-math.pi / 2) + (i * math.pi / 3);
      final r = maxRadius * values[i];
      final pt = Offset(
        center.dx + r * math.cos(angle),
        center.dy + r * math.sin(angle),
      );
      if (i == 0) {
        dataPath.moveTo(pt.dx, pt.dy);
      } else {
        dataPath.lineTo(pt.dx, pt.dy);
      }
    }
    dataPath.close();

    canvas.drawPath(
      dataPath,
      Paint()
        ..color = const Color(0xFFD0BCFF).withValues(alpha: 0.25)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      dataPath,
      Paint()
        ..color = const Color(0xFFD0BCFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
  }

  Path _hexagon(Offset center, double radius) {
    final path = Path();
    for (var i = 0; i < 6; i++) {
      final angle = (-math.pi / 2) + (i * math.pi / 3);
      final pt = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _AcousticRadarPainter oldDelegate) {
    return oldDelegate.hasData != hasData ||
        oldDelegate.melodic != melodic ||
        oldDelegate.electronic != electronic ||
        oldDelegate.harmonic != harmonic;
  }
}

class _StudioTaskCard extends StatelessWidget {
  const _StudioTaskCard({
    required this.task,
    required this.isPlaying,
    required this.onRemix,
    required this.onDelete,
    this.onPlay,
  });

  final StudioTaskModel task;
  final bool isPlaying;
  final VoidCallback onRemix;
  final VoidCallback onDelete;
  final VoidCallback? onPlay;

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _errorColor = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _outline = Color(0xFF958EA0);

  @override
  Widget build(BuildContext context) {
    final statusColor = task.isCompleted
        ? _tertiaryGreen
        : (task.isFailed ? _errorColor : _secondaryBlue);
    final statusLabel = task.isCompleted
        ? 'Completed'
        : (task.isFailed ? 'Failed' : task.status);

    return Container(
      key: Key('studio_task_card_${task.id}'),
      padding: const EdgeInsets.all(12),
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
              PlaylistCover(
                coverUrl: task.artworkUrl,
                size: 46,
                borderRadius: 9,
                isAiGenerated: true,
                seedKey: task.id,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                    const SizedBox(height: 2),
                    Text(
                      '$statusLabel • ${task.bpm} BPM • ${task.musicalKey}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (onPlay != null) ...[
                Material(
                  color: isPlaying ? _primaryViolet : _surfaceVariant,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: Key('studio_task_play_${task.id}'),
                    onTap: onPlay,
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
                const SizedBox(width: 6),
              ],
              Material(
                color: _surfaceHigh,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('studio_task_remix_${task.id}'),
                  onTap: onRemix,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.restart_alt_rounded,
                          size: 15,
                          color: _primaryViolet,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Remix',
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            color: _textPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                key: Key('studio_task_delete_${task.id}'),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                tooltip: 'Delete session',
                onPressed: onDelete,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: _outline,
                ),
              ),
            ],
          ),
          if (task.errorMessage != null && task.isFailed) ...[
            const SizedBox(height: 6),
            Text(
              task.errorMessage!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _errorColor, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ...task.moods.map((m) => _TagChip(label: m)),
              _TagChip(label: '${task.durationSeconds}s'),
              if (task.provider != 'unconfigured')
                _TagChip(label: task.provider),
            ],
          ),
        ],
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF34343E),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: AppFonts.interactive,
          color: Color(0xFFCBC3D7),
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
