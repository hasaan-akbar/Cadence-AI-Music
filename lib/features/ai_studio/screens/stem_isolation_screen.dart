import 'dart:async';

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
import '../models/studio_settings_model.dart';
import '../providers/studio_provider.dart';
import '../widgets/stem_control_card.dart';

enum _StemWorkspaceMode { isolator, textToStems, mixLevels }

/// Cadence AI Studio Stem Generator / Stem Isolation screen
/// (SRS Screen 04, §6.4–6.6, §10.1–10.2, §18.5) matching Stitch
/// `cadence_ai_ai_studio_stem_generator` and `DESIGN.md`.
///
/// Supports catalog-track stem separation and prompt-driven multi-stem
/// generation backed by asynchronous `/api/v1/studio/stems` jobs, GridFS media
/// streaming (`/api/v1/media/<mediaId>/stream`), live status polling, job
/// cancellation, and shared [PlayerProvider] playback.
class StemIsolationScreen extends StatefulWidget {
  const StemIsolationScreen({super.key, this.provider, this.initialTrack});

  /// Optional provider override for tests or isolated route injection.
  final StudioProvider? provider;

  /// Optional source track pre-selected for stem separation.
  final TrackModel? initialTrack;

  @override
  State<StemIsolationScreen> createState() => _StemIsolationScreenState();
}

class _StemIsolationScreenState extends State<StemIsolationScreen>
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
    ({String key, String label, String shortLabel, IconData icon})
  >
  _stemChannels =
      <({String key, String label, String shortLabel, IconData icon})>[
        (
          key: 'vocals',
          label: 'Vocals',
          shortLabel: 'VOCAL',
          icon: Icons.mic_rounded,
        ),
        (
          key: 'drums',
          label: 'Drums',
          shortLabel: 'DRUM',
          icon: Icons.album_rounded,
        ),
        (
          key: 'bass',
          label: 'Bass',
          shortLabel: 'BASS',
          icon: Icons.graphic_eq_rounded,
        ),
        (
          key: 'other',
          label: 'Synths',
          shortLabel: 'SYNTH',
          icon: Icons.piano_rounded,
        ),
      ];

  static const List<String> _samplePrompts = <String>[
    'Analog modular synth arpeggios with deep warm sub-bass and rainy city ambience, 124 BPM, minor 9th chords.',
    'Nocturnal lo-fi tape saturation with Rhodes piano, distant vinyl warmth, muffled drums, 84 BPM in F# Minor.',
    'Cyberpunk driving breakbeats, resonant acid bassline, dark studio reverb, 136 BPM in D Minor.',
    'Meditative ambient drone with bowed cello harmonics and crystalline shimmer tail at 72 BPM.',
  ];

  static const List<({String label, String addition})> _quickChips =
      <({String label, String addition})>[
        (label: '+ Cyberpunk Arp', addition: 'cyberpunk analog arpeggios'),
        (label: '+ Lo-Fi Tape', addition: 'warm lo-fi tape saturation'),
        (label: '+ Ambient Drone', addition: 'spacious ambient pad drone'),
        (label: '+ Deep Sub-Bass', addition: 'deep warm sub-bass'),
      ];

  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late final AnimationController _pulseController;

  StudioProvider? _ownedProvider;
  StudioProvider? _activeProvider;
  String? _lastAuthUserId;
  bool _hasObservedAuth = false;
  _StemWorkspaceMode _mode = _StemWorkspaceMode.isolator;
  int _samplePromptCursor = 0;
  String? _validationError;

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

      final provider = _activeProvider!;
      final routeArg = ModalRoute.of(context)?.settings.arguments;
      final initialTrack =
          widget.initialTrack ??
          (routeArg is TrackModel ? routeArg : null) ??
          _maybeRead<PlayerProvider>(context)?.state.currentTrack;

      if (initialTrack != null && provider.selectedSourceTrack == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) provider.selectSourceTrack(initialTrack);
        });
      }

      _lastAuthUserId = currentUserId;
      _hasObservedAuth = true;

      if (!provider.hasLoaded && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(provider.loadOverview());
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

  Future<void> _handleSubmitJob(StudioProvider provider) async {
    setState(() => _validationError = null);

    if (_mode == _StemWorkspaceMode.textToStems) {
      final prompt = _promptController.text.trim();
      if (prompt.length < 3) {
        setState(() {
          _validationError =
              'Enter an acoustic stem prompt (at least 3 characters).';
        });
        return;
      }
      FocusScope.of(context).unfocus();
      final task = await provider.submitStemIsolation(prompt: prompt);
      if (!mounted) return;
      _handlePostSubmitFeedback(provider, task);
      return;
    }

    final track = _resolveEffectiveSourceTrack(provider);
    if (track == null || track.id.isEmpty) {
      setState(() {
        _validationError =
            'Select a catalog track below or switch to Text to Stems mode.';
      });
      return;
    }

    final task = await provider.submitStemIsolation(trackId: track.id);
    if (!mounted) return;
    _handlePostSubmitFeedback(provider, task);
  }

  void _handlePostSubmitFeedback(
    StudioProvider provider,
    StudioTaskModel? task,
  ) {
    if (task == null) {
      final error = provider.actionErrorMessage;
      if (error != null && error.isNotEmpty) {
        _showSnackBar(error, isError: true);
      }
      return;
    }
    if (task.isCompleted) {
      _showSnackBar('Stems ready for "${task.title}".');
    } else if (task.isInProgress) {
      _showSnackBar('Stem job queued (${task.status}). Checking status...');
    }
  }

  Future<void> _playStemChannel(StudioTaskModel task, String stemKey) async {
    final track = task.toPlayableStemTrack(stemKey);
    if (track == null) {
      _showSnackBar('Stem channel "$stemKey" is not ready yet.', isError: true);
      return;
    }

    final playerProvider = _maybeRead<PlayerProvider>(context);
    final queueProvider = _maybeRead<QueueProvider>(context);
    if (playerProvider == null) return;

    if (playerProvider.state.currentTrack?.id == track.id) {
      await playerProvider.togglePlayPause();
      return;
    }

    final allStemTracks = task.stems.keys
        .map(task.toPlayableStemTrack)
        .whereType<TrackModel>()
        .toList(growable: false);
    final index = allStemTracks.indexWhere((t) => t.id == track.id);

    if (playerProvider.queueProvider == null && queueProvider != null) {
      playerProvider.attachCoordinators(queueProvider: queueProvider);
    }
    await playerProvider.playTrack(
      track,
      queue: allStemTracks.isNotEmpty ? allStemTracks : <TrackModel>[track],
      queueIndex: index >= 0 ? index : 0,
      contextLabel: task.title,
    );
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
          'Delete Stem Session',
          style: TextStyle(color: _textPrimary),
        ),
        content: Text(
          'Remove "${task.title}" from your studio history?',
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
    final ok = await provider.deleteTask(task.id);
    if (!mounted) return;
    if (ok) {
      _showSnackBar('Deleted "${task.title}".');
    }
  }

  TrackModel? _resolveEffectiveSourceTrack(StudioProvider provider) {
    final selected = provider.selectedSourceTrack;
    if (selected != null) return selected;
    final playing = _maybeRead<PlayerProvider>(context)?.state.currentTrack;
    if (playing != null) return playing;
    if (provider.availableTracks.isNotEmpty) {
      return provider.availableTracks.first;
    }
    return provider.hiddenGem;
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
        final activeJob = provider.activeStemTask;
        final isAsyncRunning =
            provider.isSubmittingStemJob ||
            provider.isPollingTask ||
            (activeJob?.isInProgress ?? false);

        _syncPulseAnimation(isAsyncRunning);

        return Scaffold(
          backgroundColor: _surfaceCanvas,
          appBar: _buildAppBar(context, authProvider),
          body: SafeArea(
            top: false,
            child: RefreshIndicator(
              color: _primaryViolet,
              backgroundColor: _surfaceHigh,
              onRefresh: () async {
                await provider.loadOverview(refresh: true);
                if (provider.activeStemTask != null &&
                    provider.activeStemTask!.isInProgress) {
                  await provider.refreshTaskStatus(provider.activeStemTask!.id);
                }
              },
              child: ListView(
                key: const Key('stem_isolation_scroll_view'),
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                children: [
                  _buildHeaderRow(provider, isAsyncRunning),
                  if (provider.isSessionExpired) ...[
                    const SizedBox(height: 12),
                    _buildSessionExpiredBanner(context),
                  ],
                  if (provider.actionErrorMessage != null &&
                      provider.actionErrorMessage!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildFeedbackBanner(
                      context,
                      key: const Key('stem_action_error_banner'),
                      message: provider.actionErrorMessage!,
                      isError: true,
                      onDismiss: provider.clearActionMessages,
                    ),
                  ] else if (provider.successMessage != null &&
                      provider.successMessage!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildFeedbackBanner(
                      context,
                      key: const Key('stem_action_success_banner'),
                      message: provider.successMessage!,
                      isError: false,
                      onDismiss: provider.clearActionMessages,
                    ),
                  ],
                  const SizedBox(height: 14),
                  _buildModeSwitcher(),
                  const SizedBox(height: 16),
                  if (provider.isLoading && !provider.hasLoaded) ...[
                    _buildLoadingSkeleton(),
                  ] else if (provider.errorMessage != null &&
                      !provider.hasLoaded) ...[
                    AppErrorWidget(
                      message: provider.errorMessage!,
                      onRetry: () => provider.loadOverview(),
                    ),
                  ] else ...[
                    if (_mode == _StemWorkspaceMode.isolator)
                      _buildSourceTrackSelectorCard(provider, playerProvider)
                    else if (_mode == _StemWorkspaceMode.textToStems)
                      _buildAcousticPromptCard(provider)
                    else
                      _buildStemMixLevelsCard(provider),
                    if (_validationError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _validationError!,
                        key: const Key('stem_validation_error'),
                        style: const TextStyle(
                          fontFamily: AppFonts.interactive,
                          color: _errorColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    _buildSynthesisParametersGrid(provider),
                    const SizedBox(height: 16),
                    _buildStemIsolationMatrixCard(provider),
                    const SizedBox(height: 18),
                    _buildMasterActionCta(provider),
                    if (activeJob != null) ...[
                      const SizedBox(height: 20),
                      _buildActiveJobCard(provider, activeJob, playerProvider),
                    ],
                    const SizedBox(height: 22),
                    _buildRecentStemSessionsSection(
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
              Icons.layers_rounded,
              color: _primaryViolet,
              size: 19,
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
                'STEM STUDIO',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _primaryViolet,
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

  Widget _buildHeaderRow(StudioProvider provider, bool isAsyncRunning) {
    final caps = provider.capabilities;
    final String statusLabel;
    final Color statusColor;
    if (isAsyncRunning) {
      statusLabel = 'PROCESSING JOB';
      statusColor = _primaryViolet;
    } else if (caps.stemIsolationAvailable) {
      statusLabel = 'STEM ENGINE READY';
      statusColor = _tertiaryGreen;
    } else {
      statusLabel = 'STEM ENGINE OFFLINE';
      statusColor = _outline;
    }

    return Row(
      children: [
        const Expanded(
          child: Row(
            children: [
              Text(
                'Stem Studio',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(width: 6),
              Icon(Icons.auto_awesome_rounded, size: 19, color: _primaryViolet),
            ],
          ),
        ),
        Container(
          key: const Key('stem_engine_status_pill'),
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
                  final alpha = isAsyncRunning
                      ? 0.35 + (_pulseController.value * 0.65)
                      : 1.0;
                  return Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: statusColor.withValues(alpha: alpha),
                    ),
                  );
                },
              ),
              const SizedBox(width: 6),
              Text(
                statusLabel,
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _textPrimary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildModeSwitcher() {
    Widget tab({
      required Key key,
      required String label,
      required _StemWorkspaceMode target,
    }) {
      final active = _mode == target;
      return Expanded(
        child: Material(
          color: active ? _surfaceVariant : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: key,
            onTap: () => setState(() {
              _mode = target;
              _validationError = null;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: active ? _primaryViolet : _textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _borderColor.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          tab(
            key: const Key('stem_mode_isolator'),
            label: 'Stem Isolator',
            target: _StemWorkspaceMode.isolator,
          ),
          const SizedBox(width: 4),
          tab(
            key: const Key('stem_mode_prompt'),
            label: 'Text to Stems',
            target: _StemWorkspaceMode.textToStems,
          ),
          const SizedBox(width: 4),
          tab(
            key: const Key('stem_mode_mix'),
            label: 'Mix Levels',
            target: _StemWorkspaceMode.mixLevels,
          ),
        ],
      ),
    );
  }

  Widget _buildSourceTrackSelectorCard(
    StudioProvider provider,
    PlayerProvider? playerProvider,
  ) {
    final currentTrack = playerProvider?.state.currentTrack;
    final candidates = <TrackModel>[
      ?currentTrack,
      ...provider.availableTracks.where((t) => t.id != currentTrack?.id),
    ];
    final selected = _resolveEffectiveSourceTrack(provider);

    return Container(
      key: const Key('stem_source_track_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor.withValues(alpha: 0.8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.library_music_rounded,
                size: 18,
                color: _primaryViolet,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'SOURCE TRACK FOR ISOLATION',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _textPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              Text(
                'GridFS Output',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _secondaryBlue,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (selected != null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _surfaceLowest.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _primaryViolet.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  PlaylistCover(
                    coverUrl: selected.artworkUrl,
                    size: 48,
                    borderRadius: 9,
                    seedKey: selected.id.isNotEmpty
                        ? selected.id
                        : selected.title,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selected.title,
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
                          '${selected.artistName} • ${DurationUtils.formatTrackDuration(selected.duration)}',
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
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 19,
                    color: _primaryViolet,
                  ),
                ],
              ),
            ),
          ] else ...[
            const Text(
              'No catalog tracks loaded yet. Switch to "Text to Stems" mode or pull to refresh.',
              style: TextStyle(color: _textSecondary, fontSize: 12.5),
            ),
          ],
          if (candidates.length > 1) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: candidates.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final track = candidates[index];
                  final isSelected = selected?.id == track.id;
                  return Material(
                    color: isSelected ? _primaryViolet : _surfaceHigh,
                    borderRadius: BorderRadius.circular(999),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: Key('stem_pick_track_${track.id}'),
                      onTap: () => provider.selectSourceTrack(track),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Center(
                          child: Text(
                            track.title,
                            style: TextStyle(
                              fontFamily: AppFonts.interactive,
                              color: isSelected ? _onPrimary : _textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAcousticPromptCard(StudioProvider provider) {
    final len = _promptController.text.length;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor.withValues(alpha: 0.8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.psychology_rounded,
                size: 18,
                color: _primaryViolet,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'ACOUSTIC PROMPT',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              IconButton(
                key: const Key('stem_prompt_dice_button'),
                tooltip: 'Surprise prompt',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () {
                  final sample =
                      _samplePrompts[_samplePromptCursor %
                          _samplePrompts.length];
                  _samplePromptCursor++;
                  _promptController.text = sample;
                  provider.updatePrompt(sample);
                  setState(() => _validationError = null);
                },
                icon: const Icon(
                  Icons.casino_outlined,
                  size: 18,
                  color: _textSecondary,
                ),
              ),
              IconButton(
                key: const Key('stem_prompt_clear_button'),
                tooltip: 'Clear prompt',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () {
                  _promptController.clear();
                  provider.updatePrompt('');
                  setState(() => _validationError = null);
                },
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: _textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            decoration: BoxDecoration(
              color: _surfaceLowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('stem_prompt_input'),
                  controller: _promptController,
                  maxLines: 3,
                  minLines: 3,
                  maxLength: 300,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    color: _textPrimary,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                  onChanged: (value) {
                    if (_validationError != null) {
                      setState(() => _validationError = null);
                    }
                    provider.updatePrompt(value);
                  },
                  decoration: const InputDecoration(
                    counterText: '',
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'Describe instruments, groove, and texture to generate separate stem channels...',
                    hintStyle: TextStyle(color: _outline, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '$len / 300',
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
          const SizedBox(height: 10),
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _quickChips.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final chip = _quickChips[index];
                return Material(
                  color: _surfaceHigh,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: Key('stem_chip_$index'),
                    onTap: () {
                      final next =
                          '${_promptController.text.trim()} ${chip.addition}'
                              .trim();
                      _promptController.text = next;
                      provider.updatePrompt(next);
                      setState(() => _validationError = null);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      child: Center(
                        child: Text(
                          chip.label,
                          style: const TextStyle(
                            fontFamily: AppFonts.interactive,
                            color: _textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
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

  Widget _buildStemMixLevelsCard(StudioProvider provider) {
    final settings = provider.settings;
    return Container(
      key: const Key('stem_mix_levels_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor.withValues(alpha: 0.8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'STEM MIX TARGET WEIGHTS',
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              color: _textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 10),
          StemControlCard(
            stemName: 'Vocals',
            volume: settings.vocalsVolume,
            icon: Icons.mic_rounded,
            accentColor: _primaryViolet,
            onVolumeChanged: (v) => provider.updateStemVolume('vocals', v),
          ),
          const SizedBox(height: 8),
          StemControlCard(
            stemName: 'Drums',
            volume: settings.drumsVolume,
            icon: Icons.album_rounded,
            accentColor: _secondaryBlue,
            onVolumeChanged: (v) => provider.updateStemVolume('drums', v),
          ),
          const SizedBox(height: 8),
          StemControlCard(
            stemName: 'Bass',
            volume: settings.bassVolume,
            icon: Icons.graphic_eq_rounded,
            accentColor: _tertiaryGreen,
            onVolumeChanged: (v) => provider.updateStemVolume('bass', v),
          ),
          const SizedBox(height: 8),
          StemControlCard(
            stemName: 'Synths & Atmos',
            volume: settings.otherVolume,
            icon: Icons.piano_rounded,
            accentColor: _primaryViolet,
            onVolumeChanged: (v) => provider.updateStemVolume('other', v),
          ),
        ],
      ),
    );
  }

  Widget _buildSynthesisParametersGrid(StudioProvider provider) {
    final settings = provider.settings;
    final keys = provider.capabilities.supportedKeys;
    final coherenceFactor = (settings.coherence / 100.0).toStringAsFixed(2);
    final coherenceTag = settings.coherence < 40
        ? 'Exploratory'
        : (settings.coherence < 70 ? 'Balanced' : 'High Precision');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Synthesis Parameters',
              style: TextStyle(
                fontFamily: AppFonts.display,
                color: _textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'ASYNC PIPELINE',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                color: _secondaryBlue,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _borderColor.withValues(alpha: 0.7),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'CADENCE TEMPO',
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            color: _textSecondary,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                        Icon(
                          Icons.speed_rounded,
                          size: 16,
                          color: _tertiaryGreen,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '${settings.bpm}',
                          style: const TextStyle(
                            fontFamily: AppFonts.display,
                            color: _textPrimary,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'BPM',
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            color: _textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3.5,
                        activeTrackColor: _primaryViolet,
                        inactiveTrackColor: _surfaceVariant,
                        thumbColor: _primaryViolet,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                      ),
                      child: Slider(
                        key: const Key('stem_bpm_slider'),
                        value: settings.bpm.clamp(60, 200).toDouble(),
                        min: 60,
                        max: 200,
                        divisions: 28,
                        onChanged: (v) => provider.updateBpm(v.round()),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _borderColor.withValues(alpha: 0.7),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'SCALE & ROOT',
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            color: _textSecondary,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                        Icon(
                          Icons.music_note_rounded,
                          size: 16,
                          color: _secondaryBlue,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      settings.musicalKey,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.display,
                        color: _textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: keys
                          .take(4)
                          .map((k) {
                            final selected = settings.musicalKey == k;
                            return InkWell(
                              key: Key('stem_key_$k'),
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => provider.updateMusicalKey(k),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? _surfaceHigh
                                      : _surfaceLowest,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: selected
                                        ? _primaryViolet.withValues(alpha: 0.6)
                                        : _borderColor,
                                  ),
                                ),
                                child: Text(
                                  k,
                                  style: TextStyle(
                                    fontFamily: AppFonts.interactive,
                                    color: selected
                                        ? _primaryViolet
                                        : _textSecondary,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            );
                          })
                          .toList(growable: false),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderColor.withValues(alpha: 0.7)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.auto_fix_high_rounded,
                    size: 17,
                    color: _primaryViolet,
                  ),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Neural Coherence',
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: _textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '$coherenceFactor ($coherenceTag)',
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
                  activeTrackColor: _primaryViolet,
                  inactiveTrackColor: _surfaceVariant,
                  thumbColor: _primaryViolet,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6.5,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 13,
                  ),
                ),
                child: Slider(
                  key: const Key('stem_coherence_slider'),
                  value: settings.coherence.clamp(10, 100).toDouble(),
                  min: 10,
                  max: 100,
                  divisions: 18,
                  onChanged: (v) => provider.updateCoherence(v.round()),
                ),
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Loose Imagination',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      color: _outline,
                      fontSize: 10,
                    ),
                  ),
                  Text(
                    'Acoustic Rigor',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      color: _outline,
                      fontSize: 10,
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

  Widget _buildStemIsolationMatrixCard(StudioProvider provider) {
    final selected = provider.settings.selectedStems;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor.withValues(alpha: 0.8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.layers_rounded, size: 18, color: _tertiaryGreen),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Stem Isolation Matrix',
                  style: TextStyle(
                    fontFamily: AppFonts.primary,
                    color: _textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _tertiaryGreen.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${selected.length}-Stems On',
                  key: const Key('stem_matrix_count'),
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _tertiaryGreen,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Select which isolated audio channels the backend stem processor should separate and store in GridFS.',
            style: TextStyle(
              fontFamily: AppFonts.primary,
              color: _textSecondary,
              fontSize: 12,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: List<Widget>.generate(_stemChannels.length, (i) {
              final stem = _stemChannels[i];
              final isOn = selected.contains(stem.key);
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: i == _stemChannels.length - 1 ? 0 : 8,
                  ),
                  child: Material(
                    color: isOn ? _surfaceHigh : _surfaceLow,
                    borderRadius: BorderRadius.circular(10),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: Key('stem_matrix_tile_${stem.key}'),
                      onTap: () => provider.toggleStem(stem.key),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isOn
                                ? _primaryViolet.withValues(alpha: 0.6)
                                : _borderColor,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              stem.icon,
                              size: 20,
                              color: isOn ? _primaryViolet : _outline,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              stem.label,
                              style: TextStyle(
                                fontFamily: AppFonts.interactive,
                                color: isOn ? _textPrimary : _outline,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isOn ? _primaryViolet : _surfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildMasterActionCta(StudioProvider provider) {
    final caps = provider.capabilities;
    final buttonLabel = provider.isSubmittingStemJob
        ? 'Submitting Async Job...'
        : (_mode == _StemWorkspaceMode.textToStems
              ? 'Generate Isolated Stems'
              : 'Isolate Selected Stems');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 54,
          child: FilledButton(
            key: const Key('stem_submit_button'),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryContainer,
              foregroundColor: _onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            onPressed: provider.isSubmittingStemJob
                ? null
                : () => _handleSubmitJob(provider),
            child: Row(
              children: [
                if (provider.isSubmittingStemJob)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: _onPrimary,
                    ),
                  )
                else
                  const Icon(Icons.tune_rounded, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    buttonLabel,
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _onPrimary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${provider.settings.selectedStems.length} ch',
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      color: _onPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              caps.stemIsolationAvailable
                  ? Icons.check_circle_outline_rounded
                  : Icons.info_outline_rounded,
              size: 14,
              color: caps.stemIsolationAvailable
                  ? _tertiaryGreen
                  : _secondaryBlue,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                caps.stemIsolationAvailable
                    ? 'GridFS Media Storage • Asynchronous Stem Pipeline'
                    : (caps.statusMessage ??
                          'Stem isolation engine is not configured on this server.'),
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _textSecondary,
                  fontSize: 10.5,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActiveJobCard(
    StudioProvider provider,
    StudioTaskModel task,
    PlayerProvider? playerProvider,
  ) {
    final currentTrackId = playerProvider?.state.currentTrack?.id;
    final isPlaying = playerProvider?.state.status == PlaybackStatus.playing;

    final Color badgeColor;
    final String badgeText;
    if (task.isCompleted) {
      badgeColor = _tertiaryGreen;
      badgeText = 'STEMS READY';
    } else if (task.isFailed) {
      badgeColor = _errorColor;
      badgeText = 'FAILED';
    } else if (task.isCancelled) {
      badgeColor = _outline;
      badgeText = 'CANCELLED';
    } else {
      badgeColor = _primaryViolet;
      badgeText = task.status == 'processing_audio'
          ? 'PROCESSING AUDIO'
          : 'QUEUED';
    }

    return Container(
      key: Key('stem_active_job_card_${task.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: badgeColor.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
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
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Job ${task.id} • ${task.provider}',
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: _textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: badgeColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
            ],
          ),
          if (task.isInProgress) ...[
            const SizedBox(height: 12),
            const ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(999)),
              child: LinearProgressIndicator(
                minHeight: 4,
                backgroundColor: _surfaceVariant,
                valueColor: AlwaysStoppedAnimation<Color>(_primaryViolet),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('stem_refresh_status_button'),
                    onPressed: () => provider.refreshTaskStatus(task.id),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Check Status'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const Key('stem_cancel_job_button'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _errorColor,
                    side: BorderSide(color: _errorColor.withValues(alpha: 0.5)),
                  ),
                  onPressed: provider.cancelActiveStemTask,
                  icon: const Icon(Icons.cancel_outlined, size: 16),
                  label: const Text('Cancel'),
                ),
              ],
            ),
          ],
          if (task.isFailed && task.errorMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              task.errorMessage!,
              style: const TextStyle(color: _errorColor, fontSize: 12),
            ),
          ],
          if (task.hasPlayableStems) ...[
            const SizedBox(height: 12),
            const Text(
              'Tap any isolated stem channel to stream via Cadence Music Player:',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                color: _textSecondary,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: task.stems.keys
                  .map((stemKey) {
                    final stemTrackId = '${task.id}_stem_$stemKey';
                    final playingThisStem =
                        isPlaying && currentTrackId == stemTrackId;
                    return Material(
                      color: playingThisStem
                          ? _primaryViolet
                          : _surfaceContainer,
                      borderRadius: BorderRadius.circular(10),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: Key('stem_result_play_${task.id}_$stemKey'),
                        onTap: () => _playStemChannel(task, stemKey),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                playingThisStem
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: 18,
                                color: playingThisStem
                                    ? _onPrimary
                                    : _tertiaryGreen,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                stemKey.toUpperCase(),
                                style: TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  color: playingThisStem
                                      ? _onPrimary
                                      : _textPrimary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  })
                  .toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentStemSessionsSection(
    BuildContext context,
    StudioProvider provider,
    PlayerProvider? playerProvider,
  ) {
    final sessions = provider.stemTasks;
    final currentTrackId = playerProvider?.state.currentTrack?.id;
    final isPlaying = playerProvider?.state.status == PlaybackStatus.playing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Recent Stem Sessions',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              '${sessions.length} ${sessions.length == 1 ? 'job' : 'jobs'}',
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
        if (!provider.isAuthenticated && sessions.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _borderColor),
            ),
            child: AppEmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'Sign in to view your stem jobs',
              subtitle: 'Isolated stems and GridFS audio assets are stored privately per user account.',
              action: FilledButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed(RouteNames.signIn),
                child: const Text('Sign In'),
              ),
            ),
          ),
        ] else if (sessions.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _borderColor),
            ),
            child: const AppEmptyState(
              icon: Icons.layers_outlined,
              title: 'No stem isolation sessions yet',
              subtitle: 'Select a track or compose an acoustic prompt above to start an asynchronous stem separation job.',
            ),
          ),
        ] else ...[
          ...List<Widget>.generate(sessions.length, (index) {
            final task = sessions[index];
            return Padding(
              padding: EdgeInsets.only(
                bottom: index == sessions.length - 1 ? 0 : 10,
              ),
              child: Container(
                key: Key('stem_history_card_${task.id}'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _borderColor.withValues(alpha: 0.75),
                  ),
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
                                '${task.bpm} BPM • ${task.status.toUpperCase()}',
                                style: TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  color: task.isCompleted
                                      ? _tertiaryGreen
                                      : (task.isFailed
                                            ? _errorColor
                                            : _secondaryBlue),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (task.isInProgress)
                          IconButton(
                            tooltip: 'Refresh job status',
                            onPressed: () =>
                                provider.refreshTaskStatus(task.id),
                            icon: const Icon(
                              Icons.refresh_rounded,
                              size: 19,
                              color: _primaryViolet,
                            ),
                          ),
                        IconButton(
                          tooltip: 'Delete stem session',
                          onPressed: () => _handleDeleteTask(provider, task),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 19,
                            color: _outline,
                          ),
                        ),
                      ],
                    ),
                    if (task.hasPlayableStems) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _surfaceLow,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Isolated Channels',
                                  style: TextStyle(
                                    fontFamily: AppFonts.interactive,
                                    color: _textSecondary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Active (${task.stems.length})',
                                  style: const TextStyle(
                                    fontFamily: AppFonts.interactive,
                                    color: _primaryViolet,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: task.stems.keys
                                  .map((stemKey) {
                                    final stemTrackId =
                                        '${task.id}_stem_$stemKey';
                                    final active =
                                        isPlaying &&
                                        currentTrackId == stemTrackId;
                                    return InkWell(
                                      onTap: () =>
                                          _playStemChannel(task, stemKey),
                                      borderRadius: BorderRadius.circular(6),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: active
                                              ? _primaryViolet
                                              : _surfaceVariant,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              stemKey.toUpperCase(),
                                              style: TextStyle(
                                                fontFamily:
                                                    AppFonts.interactive,
                                                color: active
                                                    ? _onPrimary
                                                    : _textPrimary,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            Container(
                                              width: 6,
                                              height: 6,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: active
                                                    ? _onPrimary
                                                    : _tertiaryGreen,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  })
                                  .toList(growable: false),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ],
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
              'Your session expired. Sign in again to run stem isolation.',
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
      key: const Key('stem_loading_skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 150,
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          height: 170,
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
