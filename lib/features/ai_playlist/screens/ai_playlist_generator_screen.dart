import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../shared/enums/playback_status.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../../playlists/providers/playlist_provider.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/playlist_generation_model.dart';
import '../providers/ai_playlist_provider.dart';
import '../widgets/playlist_generation_options.dart';

/// Cadence AI Playlist Generator screen (SRS Screen 02, FR-PL-04, BR-013,
/// US-11) matching Stitch `cadence_ai_ai_playlist_generator` and `DESIGN.md`.
///
/// Validates prompt & synthesis parameters, queries `POST /api/v1/playlists/ai-proposals`
/// for real catalogue-backed proposals (never fabricating placeholder tracks),
/// allows pre-save track preview & pruning, and confirms before saving via
/// `POST /api/v1/playlists` or modifying the active playback queue.
class AiPlaylistGeneratorScreen extends StatefulWidget {
  const AiPlaylistGeneratorScreen({super.key, this.provider});

  /// Optional provider override for tests or isolated route injection.
  final AiPlaylistProvider? provider;

  @override
  State<AiPlaylistGeneratorScreen> createState() =>
      _AiPlaylistGeneratorScreenState();
}

class _AiPlaylistGeneratorScreenState extends State<AiPlaylistGeneratorScreen> {
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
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

  static const List<({String label, String snippet, IconData icon})>
  _promptSnippets = <({String label, String snippet, IconData icon})>[
    (
      label: '+ Late-Night Focus',
      snippet: 'late night focus session with steady ambient rhythm',
      icon: Icons.nightlight_round,
    ),
    (
      label: '+ Ambient Synth',
      snippet: 'deep analog synthwave and warm modular pads',
      icon: Icons.waves_rounded,
    ),
    (
      label: '+ Acoustic Calm',
      snippet: 'warm acoustic textures and minimal vocals',
      icon: Icons.music_note_rounded,
    ),
  ];

  final TextEditingController _promptController = TextEditingController();
  final FocusNode _promptFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  AiPlaylistProvider? _ownedProvider;
  AiPlaylistProvider? _activeProvider;
  bool _hasFocusedPrompt = false;

  @override
  void initState() {
    super.initState();
    _promptFocusNode.addListener(_onPromptFocusChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_activeProvider != null) return;

    final inherited = _maybeRead<AiPlaylistProvider>(context);
    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      final auth = _maybeRead<AuthProvider>(context);
      _ownedProvider = AiPlaylistProvider(
        readAccessToken: auth?.getAccessToken,
      );
      _activeProvider = _ownedProvider;
    }

    if (_activeProvider!.prompt.isNotEmpty) {
      _promptController.text = _activeProvider!.prompt;
    }
  }

  @override
  void dispose() {
    _promptFocusNode.removeListener(_onPromptFocusChange);
    _promptController.dispose();
    _promptFocusNode.dispose();
    _scrollController.dispose();
    _ownedProvider?.dispose();
    super.dispose();
  }

  void _onPromptFocusChange() {
    if (mounted && _promptFocusNode.hasFocus != _hasFocusedPrompt) {
      setState(() => _hasFocusedPrompt = _promptFocusNode.hasFocus);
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

  void _appendPromptSnippet(AiPlaylistProvider provider, String snippet) {
    final current = _promptController.text.trim();
    final updated = current.isEmpty ? snippet : '$current, $snippet';
    final bounded = updated.length > AiPlaylistProvider.maxPromptLength
        ? updated.substring(0, AiPlaylistProvider.maxPromptLength)
        : updated;
    _promptController.text = bounded;
    _promptController.selection = TextSelection.fromPosition(
      TextPosition(offset: bounded.length),
    );
    provider.setPrompt(bounded);
  }

  void _resetPromptOnly(AiPlaylistProvider provider) {
    _promptController.clear();
    provider.setPrompt('');
    _promptFocusNode.requestFocus();
  }

  Future<void> _handleGenerate(AiPlaylistProvider provider) async {
    _promptFocusNode.unfocus();
    provider.setPrompt(_promptController.text);
    final ok = await provider.generateFromCurrentOptions();
    if (ok && mounted && _scrollController.hasClients) {
      unawaited(
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  Future<void> _handlePreviewTrack(GeneratedTrackItem track) async {
    final player = _maybeRead<PlayerProvider>(context);
    if (player == null) return;
    final active = player.state.currentTrack;
    if (active != null && active.id == track.id) {
      await player.togglePlayPause();
      return;
    }
    await player.playTrack(
      track.toTrackModel(),
      contextLabel: 'AI Playlist Preview',
    );
  }

  /// Confirms before saving the AI-proposed playlist to MongoDB via
  /// `POST /api/v1/playlists` (SRS FR-PL-04, BR-013, FR-AI-03).
  Future<void> _confirmAndSaveProposal(
    AiPlaylistProvider generator,
    PlaylistGenerationModel proposal,
  ) async {
    if (proposal.tracks.isEmpty) {
      _showSnackBar('There are no tracks in this proposal to save.');
      return;
    }
    final playlistProvider = _maybeRead<PlaylistProvider>(context);
    if (playlistProvider == null) {
      _showSnackBar('Playlist service is unavailable right now.');
      return;
    }

    final titleController = TextEditingController(
      text: proposal.title ?? '${proposal.mood} AI Mix',
    );
    final descController = TextEditingController(
      text: proposal.description ?? 'Curated from prompt: ${proposal.prompt}',
    );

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
            'Save Generated Playlist',
            style: TextStyle(
              fontFamily: AppFonts.display,
              color: _textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Confirm saving ${proposal.tracks.length} validated catalogue '
                '${proposal.tracks.length == 1 ? 'track' : 'tracks'} to your personal playlists.',
                style: const TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 13,
                  color: _textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('ai_playlist_save_title_input'),
                controller: titleController,
                style: const TextStyle(color: _textPrimary),
                decoration: const InputDecoration(labelText: 'Playlist Title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descController,
                maxLines: 2,
                style: const TextStyle(color: _textPrimary),
                decoration: const InputDecoration(labelText: 'Description'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('ai_playlist_save_confirm_button'),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryViolet,
                foregroundColor: _onPrimary,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Save Playlist'),
            ),
          ],
        );
      },
    );

    final name = titleController.text.trim();
    final description = descController.text.trim();
    titleController.dispose();
    descController.dispose();

    if (!mounted || confirmed != true) return;
    if (name.isEmpty) {
      _showSnackBar('Playlist title cannot be empty.');
      return;
    }

    final created = await playlistProvider.createPlaylist(
      name: name,
      description: description,
      visibility: 'private',
      trackIds: proposal.tracks.map((t) => t.id).toList(growable: false),
      isAiGenerated: true,
    );

    if (!mounted) return;
    if (created != null) {
      generator.markSaved(playlistId: created.id);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved "${created.title}" to your playlists.'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () {
              Navigator.of(context)
                  .pushNamed(RouteNames.playlistDetails, arguments: created.id);
            },
          ),
        ),
      );
    } else {
      _showSnackBar(
        playlistProvider.errorMessage ??
            'Could not save playlist right now. Please try again.',
      );
    }
  }

  /// Prompts Append vs Replace before modifying the active playback queue
  /// (SRS BR-004, FR-AI-04).
  Future<void> _confirmAndLoadQueue(PlaylistGenerationModel proposal) async {
    if (proposal.tracks.isEmpty) return;
    final queueProvider = _maybeRead<QueueProvider>(context);
    final playerProvider = _maybeRead<PlayerProvider>(context);
    if (queueProvider == null && playerProvider == null) return;

    final hasExisting =
        (queueProvider != null && !queueProvider.isEmpty) ||
        playerProvider?.state.currentTrack != null;

    final existingCount = queueProvider?.length ?? 0;
    final choice = await AppDialog.showQueueOverwrite(
      context,
      title: 'Load Proposal to Queue',
      message: hasExisting
          ? 'Append ${proposal.tracks.length} proposed tracks to your existing queue or replace your current playback queue?'
          : 'Load ${proposal.tracks.length} proposed tracks into your playback queue?',
      hasExistingQueue: hasExisting,
      statusTag: hasExisting
          ? (existingCount > 0 ? '$existingCount in Queue' : 'Session Active')
          : null,
      artworkUrl: proposal.tracks.first.artworkUrl,
      appendLabel: 'Append to Queue',
      replaceLabel: 'Replace Queue',
      singleLoadLabel: 'Load Queue',
      appendButtonKey: const Key('ai_playlist_queue_confirm'),
      replaceButtonKey: const Key('ai_playlist_queue_replace'),
    );

    if (!mounted || choice == QueueOverwriteAction.cancel) return;

    final tracks = proposal.tracks
        .map((t) => t.toTrackModel())
        .toList(growable: false);

    if (choice == QueueOverwriteAction.append && queueProvider != null) {
      for (final track in tracks) {
        queueProvider.addToQueue(track);
      }
      _showSnackBar('Appended ${tracks.length} tracks to your queue.');
    } else if (playerProvider != null) {
      await playerProvider.playTrack(
        tracks.first,
        queue: tracks,
        queueIndex: 0,
        contextLabel: proposal.title ?? 'AI Playlist Proposal',
      );
      if (mounted) {
        _showSnackBar('Loaded "${proposal.title ?? 'Proposal'}" into queue.');
      }
    } else if (queueProvider != null) {
      queueProvider.setQueue(tracks, initialIndex: 0);
      _showSnackBar('Loaded ${tracks.length} tracks into your queue.');
    }
  }

  String? _buildAcousticSummary(AiPlaylistProvider generator) {
    if (!generator.hasCustomAcousticCalibration) return null;
    final spatial = generator.spatialMode == 'binaural_3d'
        ? '3D Binaural'
        : 'Nearfield Studio';
    final room = generator.atmosphereSpace == 'ethereal_cathedral'
        ? 'Cathedral'
        : 'Drum Room';
    final bpmPart = generator.targetBpm != null
        ? ' • ${generator.targetBpm} BPM'
        : '';
    return '${generator.listeningContext} • $spatial • $room • ${generator.harmonicSaturation}% Warmth$bpmPart';
  }

  Future<void> _openMoodAcousticCalibration(
    AiPlaylistProvider generator,
  ) async {
    await Navigator.of(context).pushNamed(RouteNames.moodAcousticSelection);
    if (!mounted) return;
    if (generator.prompt.isNotEmpty &&
        _promptController.text != generator.prompt) {
      _promptController.text = generator.prompt;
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

    return ChangeNotifierProvider<AiPlaylistProvider>.value(
      value: provider,
      child: Consumer<AiPlaylistProvider>(
        builder: (context, generator, _) {
          final player = _maybeWatch<PlayerProvider>(context);
          final activeTrack = player?.state.currentTrack;
          final isAudioPlaying = player?.state.status == PlaybackStatus.playing;

          return Scaffold(
            backgroundColor: _surfaceCanvas,
            body: SafeArea(
              child: Column(
                children: [
                  _buildTopBar(context),
                  Expanded(
                    child: ListView(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                      children: [
                        _buildEngineBadge(generator.isGenerating),
                        const SizedBox(height: 14),
                        _buildPromptStudioCard(generator),
                        const SizedBox(height: 16),
                        PlaylistGenerationOptions(
                          selectedMood: generator.mood,
                          selectedMoods: generator.selectedMoods,
                          durationMinutes: generator.targetDurationMinutes,
                          targetTrackCount: generator.targetTrackCount,
                          energyArc: generator.energyArc,
                          noveltyRatio: generator.noveltyRatio,
                          losslessOnly: generator.losslessOnly,
                          instrumentalOnly: generator.instrumentalOnly,
                          customStemsOnly: generator.customStemsOnly,
                          acousticSummary: _buildAcousticSummary(generator),
                          enabled: !generator.isGenerating,
                          onMoodSelected: generator.setMood,
                          onOpenMoodAcousticCalibration: () =>
                              _openMoodAcousticCalibration(generator),
                          onDurationPresetSelected: (mins, tracks) {
                            generator.setDurationPreset(
                              minutes: mins,
                              trackCount: tracks,
                            );
                          },
                          onDurationChanged: generator.setTargetDurationMinutes,
                          onEnergyArcChanged: generator.setEnergyArc,
                          onNoveltyChanged: generator.setNoveltyRatio,
                          onToggleLossless: generator.toggleLosslessOnly,
                          onToggleInstrumental:
                              generator.toggleInstrumentalOnly,
                          onToggleCustomStems: generator.toggleCustomStemsOnly,
                        ),
                        const SizedBox(height: 16),
                        _buildProposalSection(
                          context: context,
                          generator: generator,
                          activeTrackId: activeTrack?.id,
                          isAudioPlaying: isAudioPlaying,
                        ),
                        const SizedBox(height: 16),
                        _buildActionStack(generator),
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

  Widget _buildTopBar(BuildContext context) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: _surfaceLowest,
        border: Border(bottom: BorderSide(color: _borderColor, width: 1)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('ai_playlist_back_button'),
            tooltip: 'Go Back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: _textSecondary,
              size: 22,
            ),
          ),
          const Expanded(
            child: Text(
              'AI Playlist Generator',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
            ),
          ),
          IconButton(
            key: const Key('ai_playlist_close_button'),
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.close_rounded,
              color: _textSecondary,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEngineBadge(bool isGenerating) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: _surfaceHigh,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: _borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: isGenerating ? _primaryViolet : _tertiaryGreen,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              isGenerating ? 'GENERATING PROPOSAL' : 'PLAYLIST GENERATOR',
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: _textSecondary,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text('•', style: TextStyle(color: _outline, fontSize: 10)),
            ),
            const Text(
              'Prompt to Curated Flow',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: _primaryViolet,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromptStudioCard(AiPlaylistProvider generator) {
    final charCount = _promptController.text.length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceContainer,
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
                  Icon(Icons.auto_awesome, size: 18, color: _primaryViolet),
                  SizedBox(width: 6),
                  Text(
                    'ACOUSTIC PROMPT',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              TextButton(
                key: const Key('ai_playlist_reset_prompt'),
                style: TextButton.styleFrom(
                  foregroundColor: _primaryViolet,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: generator.isGenerating
                    ? null
                    : () => _resetPromptOnly(generator),
                child: const Text(
                  'Reset',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              color: _surfaceLowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: generator.validationError != null
                    ? _errorColor
                    : (_hasFocusedPrompt ? _primaryViolet : _borderColor),
              ),
            ),
            child: Column(
              children: [
                TextField(
                  key: const Key('ai_playlist_prompt_input'),
                  controller: _promptController,
                  focusNode: _promptFocusNode,
                  enabled: !generator.isGenerating,
                  maxLines: 3,
                  minLines: 3,
                  maxLength: AiPlaylistProvider.maxPromptLength,
                  onChanged: generator.setPrompt,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 14,
                    height: 1.45,
                    color: _textPrimary,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    counterText: '',
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: 'Describe mood, tempo, genres, or activity (e.g. late night coding, ambient synthwave, 115 BPM)...',
                    hintStyle: TextStyle(
                      fontFamily: AppFonts.primary,
                      fontSize: 13.5,
                      color: _outline,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: _primaryViolet,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${generator.mood} • ${generator.energyArc.label}',
                          style: const TextStyle(
                            fontFamily: AppFonts.interactive,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: _textSecondary,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '$charCount / ${AiPlaylistProvider.maxPromptLength}',
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 10.5,
                        color: _outline,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (generator.validationError != null) ...[
            const SizedBox(height: 8),
            Text(
              generator.validationError!,
              key: const Key('ai_playlist_validation_error'),
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: _errorColor,
              ),
            ),
          ],
          const SizedBox(height: 10),

          // Honest Quick Context Chips (real Liked Artists preference toggle + prompt builders)
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _ContextChip(
                  key: const Key('ai_playlist_chip_liked_artists'),
                  icon: Icons.star_rounded,
                  iconColor: _tertiaryGreen,
                  label: '+ Liked Artists',
                  selected: generator.includeLikedArtists,
                  enabled: !generator.isGenerating,
                  onTap: generator.toggleIncludeLikedArtists,
                ),
                const SizedBox(width: 8),
                for (var i = 0; i < _promptSnippets.length; i++) ...[
                  _ContextChip(
                    key: Key('ai_playlist_snippet_$i'),
                    icon: _promptSnippets[i].icon,
                    iconColor: _secondaryBlue,
                    label: _promptSnippets[i].label,
                    selected: false,
                    enabled: !generator.isGenerating,
                    onTap: () => _appendPromptSnippet(
                      generator,
                      _promptSnippets[i].snippet,
                    ),
                  ),
                  if (i < _promptSnippets.length - 1) const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProposalSection({
    required BuildContext context,
    required AiPlaylistProvider generator,
    required String? activeTrackId,
    required bool isAudioPlaying,
  }) {
    if (generator.isGenerating) {
      return Container(
        key: const Key('ai_playlist_loading_state'),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _borderColor),
        ),
        child: const Column(
          children: [
            CircularProgressIndicator(strokeWidth: 2.4, color: _primaryViolet),
            SizedBox(height: 12),
            Text(
              'Curating playlist proposal from Cadence catalogue...',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 13.5,
                color: _textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (generator.isUnauthenticated || generator.isSessionExpired) {
      return Container(
        key: const Key('ai_playlist_auth_error'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _errorColor.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: _errorColor,
                ),
                const SizedBox(width: 8),
                Text(
                  generator.isSessionExpired
                      ? 'Session Expired'
                      : 'Sign In Required',
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              generator.errorMessage ?? 'Sign in to generate and save personalized AI playlist proposals.',
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 13,
                color: _textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('ai_playlist_signin_button'),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryViolet,
                foregroundColor: _onPrimary,
              ),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
              icon: const Icon(Icons.login_rounded, size: 17),
              label: const Text('Sign In'),
            ),
          ],
        ),
      );
    }

    if (generator.errorMessage != null) {
      return Container(
        key: const Key('ai_playlist_error_state'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _errorColor.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 18,
                  color: _errorColor,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Generation Failed',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              generator.errorMessage!,
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 13,
                color: _textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('ai_playlist_retry_button'),
              style: FilledButton.styleFrom(
                backgroundColor: _surfaceHigh,
                foregroundColor: _textPrimary,
              ),
              onPressed: () => _handleGenerate(generator),
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final proposal = generator.result;
    if (proposal == null) {
      return Container(
        key: const Key('ai_playlist_idle_preview'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.graphic_eq_rounded, size: 15, color: _tertiaryGreen),
                SizedBox(width: 6),
                Text(
                  'PROPOSAL PREVIEW',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: _tertiaryGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Ready to Curate',
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Configure your prompt, mood (${generator.mood}), duration (${generator.targetDurationMinutes} min), and energy arc (${generator.energyArc.label}), then tap Generate Playlist Proposal. Real catalogue tracks will appear here for review before saving.',
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 13,
                height: 1.45,
                color: _textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    // Honest empty catalogue match (never fabricate fake tracks!)
    if (proposal.tracks.isEmpty) {
      return Container(
        key: const Key('ai_playlist_empty_result'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.search_off_rounded, size: 18, color: _secondaryBlue),
                SizedBox(width: 8),
                Text(
                  'No Matching Catalogue Tracks',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              proposal.warnings.isNotEmpty ? proposal.warnings.join(' ') : 'No tracks in the current Cadence catalogue matched all active filters.',
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 13,
                height: 1.45,
                color: _textSecondary,
              ),
            ),
            if (generator.losslessOnly ||
                generator.instrumentalOnly ||
                generator.customStemsOnly) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('ai_playlist_relax_filters'),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryViolet,
                  foregroundColor: _onPrimary,
                ),
                onPressed: () => generator.relaxFiltersAndRetry(),
                icon: const Icon(Icons.filter_alt_off_rounded, size: 17),
                label: const Text('Relax Filters & Retry'),
              ),
            ],
          ],
        ),
      );
    }

    // Real validated proposal preview
    final durationLabel = proposal.totalDurationSeconds > 0
        ? '${DurationUtils.formatTrackDuration(proposal.totalDuration)}'
              '${proposal.hasApproximateDuration ? ' approx.' : ''}'
        : 'Duration varies';

    return Container(
      key: const Key('ai_playlist_result_preview'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          generator.isSaved
                              ? Icons.check_circle_rounded
                              : Icons.graphic_eq_rounded,
                          size: 14,
                          color: _tertiaryGreen,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          generator.isSaved
                              ? 'SAVED TO PLAYLISTS'
                              : 'VALIDATED PROPOSAL',
                          style: const TextStyle(
                            fontFamily: AppFonts.interactive,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            color: _tertiaryGreen,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      proposal.title ?? '${proposal.mood} Proposal',
                      style: const TextStyle(
                        fontFamily: AppFonts.display,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${proposal.tracks.length} ${proposal.tracks.length == 1 ? 'Track' : 'Tracks'} • $durationLabel • ${proposal.energyArc.label}',
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 11.5,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: _surfaceHigh,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  size: 20,
                  color: _primaryViolet,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Energy wave preview derived from real tracks' BPM / durations
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _surfaceLowest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: List<Widget>.generate(proposal.tracks.length, (i) {
                final bpm = proposal.tracks[i].bpm ?? 105;
                final normalized = ((bpm - 60) / 120).clamp(0.25, 1.0);
                return Expanded(
                  child: Center(
                    child: Container(
                      width: 6,
                      height: 28 * normalized,
                      decoration: BoxDecoration(
                        color: _primaryViolet.withValues(
                          alpha: 0.45 + (0.55 * normalized),
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),

          if (proposal.warnings.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              proposal.warnings.join(' '),
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 11,
                color: _secondaryBlue,
              ),
            ),
          ],

          const SizedBox(height: 12),
          for (var i = 0; i < proposal.tracks.length; i++) ...[
            _ProposedTrackRow(
              index: i,
              track: proposal.tracks[i],
              isPlaying:
                  activeTrackId == proposal.tracks[i].id && isAudioPlaying,
              onPlayTap: () => _handlePreviewTrack(proposal.tracks[i]),
              onRemoveTap: () =>
                  generator.removeTrackFromProposal(proposal.tracks[i].id),
            ),
            if (i < proposal.tracks.length - 1) const SizedBox(height: 6),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('ai_playlist_save_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: generator.isSaved
                      ? null
                      : () => _confirmAndSaveProposal(generator, proposal),
                  icon: Icon(
                    generator.isSaved
                        ? Icons.bookmark_added_rounded
                        : Icons.bookmark_add_outlined,
                    size: 17,
                  ),
                  label: Text(generator.isSaved ? 'Saved' : 'Save Playlist'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('ai_playlist_load_queue_button'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _textPrimary,
                    side: const BorderSide(color: _borderColor),
                    backgroundColor: _surfaceHigh,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => _confirmAndLoadQueue(proposal),
                  icon: const Icon(Icons.queue_music_rounded, size: 17),
                  label: const Text('Load Queue'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionStack(AiPlaylistProvider generator) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 54,
          child: FilledButton.icon(
            key: const Key('ai_playlist_generate_button'),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryContainer,
              foregroundColor: _onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: generator.isGenerating
                ? null
                : () => _handleGenerate(generator),
            icon: generator.isGenerating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: _onPrimary,
                    ),
                  )
                : const Icon(Icons.auto_awesome, size: 20),
            label: Text(
              generator.isGenerating
                  ? 'Generating Proposal...'
                  : 'Generate & Build Playlist',
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 44,
          child: OutlinedButton.icon(
            key: const Key('ai_playlist_secondary_action'),
            style: OutlinedButton.styleFrom(
              backgroundColor: _surfaceContainer,
              foregroundColor: _textSecondary,
              side: const BorderSide(color: _borderColor),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: generator.isGenerating
                ? null
                : () {
                    if (generator.hasResult &&
                        generator.result!.tracks.isNotEmpty) {
                      Navigator.of(context)
                          .pushNamed(RouteNames.playlistGenerationResult);
                    } else {
                      _promptController.clear();
                      generator.resetParameters();
                    }
                  },
            icon: Icon(
              generator.hasResult && generator.result!.tracks.isNotEmpty
                  ? Icons.open_in_new_rounded
                  : Icons.tune_rounded,
              size: 17,
            ),
            label: Text(
              generator.hasResult && generator.result!.tracks.isNotEmpty
                  ? 'Open Full Proposal Preview'
                  : 'Reset Parameters',
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ContextChip extends StatelessWidget {
  const _ContextChip({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.selected,
    required this.enabled,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? const Color(0xFFA078FF).withValues(alpha: 0.22)
          : const Color(0xFF292933),
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? const Color(0xFFD0BCFF)
                  : const Color(0xFF28283F),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? const Color(0xFFE4E1EE)
                      : const Color(0xFFCBC3D7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProposedTrackRow extends StatelessWidget {
  const _ProposedTrackRow({
    required this.index,
    required this.track,
    required this.isPlaying,
    required this.onPlayTap,
    required this.onRemoveTap,
  });

  final int index;
  final GeneratedTrackItem track;
  final bool isPlaying;
  final VoidCallback onPlayTap;
  final VoidCallback onRemoveTap;

  @override
  Widget build(BuildContext context) {
    final badgeText = track.hasStems
        ? 'Stems'
        : (track.isLossless
              ? 'Lossless'
              : (track.bpm != null
                    ? '${track.bpm} BPM'
                    : DurationUtils.formatTrackDuration(track.duration)));

    return Material(
      color: const Color(0xFF292933).withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPlayTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  (index + 1).toString().padLeft(2, '0'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF958EA0),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Stack(
                alignment: Alignment.center,
                children: [
                  PlaylistCover(
                    coverUrl: track.artworkUrl,
                    size: 40,
                    borderRadius: 8,
                    seedKey: track.id,
                  ),
                  if (isPlaying)
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.pause_rounded,
                        size: 18,
                        color: Color(0xFFD0BCFF),
                      ),
                    ),
                ],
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
                        fontFamily: AppFonts.primary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFE4E1EE),
                      ),
                    ),
                    Text(
                      track.matchReason.isNotEmpty
                          ? '${track.artistName} • ${track.matchReason}'
                          : track.artistName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.primary,
                        fontSize: 11.5,
                        color: Color(0xFFCBC3D7),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D0D16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFADC6FF),
                  ),
                ),
              ),
              IconButton(
                key: Key('ai_playlist_remove_${track.id}'),
                tooltip: 'Remove from proposal',
                visualDensity: VisualDensity.compact,
                onPressed: onRemoveTap,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: Color(0xFF958EA0),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
