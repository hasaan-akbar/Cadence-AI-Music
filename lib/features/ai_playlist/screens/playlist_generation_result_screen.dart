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

/// Cadence AI Playlist Generation Result screen (SRS Screen 02, FR-PL-04,
/// BR-004, BR-013, US-11) matching Stitch `cadence_ai_ai_playlist_generator`
/// and `DESIGN.md`.
///
/// Shares live state with [AiPlaylistGeneratorScreen] through the app-level
/// [AiPlaylistProvider], displays the real backend-generated playlist proposal
/// and its validated catalogue tracks, supports Play All, individual track
/// playback, pre-save track curation, regeneration, and confirmation-gated
/// persistence via [PlaylistProvider] (`POST /api/v1/playlists`).
class PlaylistGenerationResultScreen extends StatefulWidget {
  const PlaylistGenerationResultScreen({super.key, this.provider});

  /// Optional provider override for tests or isolated route injection.
  final AiPlaylistProvider? provider;

  @override
  State<PlaylistGenerationResultScreen> createState() =>
      _PlaylistGenerationResultScreenState();
}

class _PlaylistGenerationResultScreenState
    extends State<PlaylistGenerationResultScreen> {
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

  AiPlaylistProvider? _ownedProvider;
  AiPlaylistProvider? _activeProvider;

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
  }

  @override
  void didUpdateWidget(covariant PlaylistGenerationResultScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.provider != oldWidget.provider && widget.provider != null) {
      _activeProvider = widget.provider;
    }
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

  Future<void> _handlePlayAll(PlaylistGenerationModel proposal) async {
    if (proposal.tracks.isEmpty) return;
    final playerProvider = _maybeRead<PlayerProvider>(context);
    final queueProvider = _maybeRead<QueueProvider>(context);
    if (playerProvider == null && queueProvider == null) return;

    final hasExistingQueue =
        (queueProvider != null && !queueProvider.isEmpty) ||
        playerProvider?.state.currentTrack != null;

    var action = QueueOverwriteAction.replace;
    if (hasExistingQueue) {
      final existingCount = queueProvider?.length ?? 0;
      final choice = await AppDialog.showQueueOverwrite(
        context,
        title: 'Play Generated Playlist',
        message:
            'You already have an active playback queue. Would you like to append ${proposal.tracks.length} generated '
            '${proposal.tracks.length == 1 ? 'track' : 'tracks'} or replace the current queue and start playing now?',
        hasExistingQueue: true,
        statusTag: existingCount > 0
            ? '$existingCount in Queue'
            : 'Session Active',
        artworkUrl: proposal.tracks.first.artworkUrl,
        appendLabel: 'Append to Queue',
        replaceLabel: 'Replace & Play',
        appendButtonKey: const Key('result_play_all_append'),
        replaceButtonKey: const Key('result_play_all_replace'),
      );
      if (!mounted || choice == QueueOverwriteAction.cancel) return;
      action = choice;
    }

    final tracks = proposal.tracks
        .map((t) => t.toTrackModel())
        .toList(growable: false);

    if (action == QueueOverwriteAction.append && queueProvider != null) {
      for (final track in tracks) {
        queueProvider.addToQueue(track);
      }
      _showSnackBar(
        'Appended ${tracks.length} ${tracks.length == 1 ? 'track' : 'tracks'} to your queue.',
      );
      return;
    }

    if (playerProvider != null) {
      await playerProvider.playTrack(
        tracks.first,
        queue: tracks,
        queueIndex: 0,
        contextLabel: proposal.title ?? 'Generated Playlist',
      );
      if (mounted) {
        _showSnackBar(
          'Playing "${proposal.title ?? 'Generated Playlist'}" (${tracks.length} tracks).',
        );
      }
    } else if (queueProvider != null) {
      queueProvider.setQueue(tracks, initialIndex: 0);
      _showSnackBar('Loaded ${tracks.length} tracks into your queue.');
    }
  }

  Future<void> _handleTrackTap(
    PlaylistGenerationModel proposal,
    int index,
  ) async {
    final playerProvider = _maybeRead<PlayerProvider>(context);
    final queueProvider = _maybeRead<QueueProvider>(context);
    if (index < 0 || index >= proposal.tracks.length) return;

    final selected = proposal.tracks[index];
    if (playerProvider != null) {
      final active = playerProvider.state.currentTrack;
      if (active != null && active.id == selected.id) {
        await playerProvider.togglePlayPause();
        return;
      }
      final allTracks = proposal.tracks
          .map((t) => t.toTrackModel())
          .toList(growable: false);
      await playerProvider.playTrack(
        selected.toTrackModel(),
        queue: allTracks,
        queueIndex: index,
        contextLabel: proposal.title ?? 'Generated Playlist',
      );
    } else if (queueProvider != null) {
      queueProvider.addToQueue(selected.toTrackModel());
      _showSnackBar('Added "${selected.title}" to queue.');
    }
  }

  void _handleAppendSingleTrack(GeneratedTrackItem track) {
    final queueProvider = _maybeRead<QueueProvider>(context);
    if (queueProvider == null) return;
    queueProvider.addToQueue(track.toTrackModel());
    _showSnackBar('Added "${track.title}" to queue.');
  }

  /// Opens confirmation dialog to edit title, description, and visibility before
  /// persisting the generated playlist through [PlaylistProvider] -> MongoDB
  /// (`POST /api/v1/playlists`, SRS FR-PL-04, BR-013, FR-AI-03).
  Future<void> _handleSavePlaylist(
    AiPlaylistProvider generator,
    PlaylistGenerationModel proposal,
  ) async {
    if (proposal.tracks.isEmpty) {
      _showSnackBar('There are no tracks in this proposal to save.');
      return;
    }

    final playlistProvider = _maybeRead<PlaylistProvider>(context);
    if (playlistProvider == null) {
      _showSnackBar('Playlist persistence service is unavailable right now.');
      return;
    }

    final draft = await showDialog<_SavePlaylistDraft>(
      context: context,
      builder: (_) => _SaveGeneratedPlaylistDialog(
        initialTitle: proposal.title ?? '${proposal.mood} AI Mix',
        initialDescription:
            proposal.description ??
            'Generated with Cadence AI from "${proposal.prompt}"',
        trackCount: proposal.tracks.length,
      ),
    );

    if (!mounted || draft == null) return;
    if (draft.name.isEmpty) {
      _showSnackBar('Playlist title cannot be empty.');
      return;
    }

    generator.updateProposalMetadata(
      title: draft.name,
      description: draft.description,
    );

    final created = await playlistProvider.createPlaylist(
      name: draft.name,
      description: draft.description,
      visibility: draft.visibility,
      trackIds: proposal.tracks.map((t) => t.id).toList(growable: false),
      artworkUrl: proposal.tracks.first.artworkUrl,
      isAiGenerated: true,
    );

    if (!mounted) return;
    if (created != null) {
      generator.markSaved(playlistId: created.id);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Saved "${created.title}" to your playlists.'),
            action: SnackBarAction(
              label: 'Open',
              onPressed: () {
                Navigator.of(
                  context,
                ).pushNamed(RouteNames.playlistDetails, arguments: created.id);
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

  Future<void> _handleRegenerate(AiPlaylistProvider generator) async {
    final ok = await generator.regenerate();
    if (!mounted) return;
    if (ok) {
      _showSnackBar('Generated a refreshed playlist proposal.');
    }
  }

  void _openSavedPlaylist(String playlistId) {
    Navigator.of(context)
        .pushNamed(RouteNames.playlistDetails, arguments: playlistId);
  }

  void _navigateToGenerator() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context)
          .pushReplacementNamed(RouteNames.aiPlaylistGenerator);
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
          final playlistProvider = _maybeWatch<PlaylistProvider>(context);
          final activeTrack = player?.state.currentTrack;
          final isAudioPlaying = player?.state.status == PlaybackStatus.playing;
          final isSaving = playlistProvider?.isCreating ?? false;

          return Scaffold(
            backgroundColor: _surfaceCanvas,
            body: SafeArea(
              child: Column(
                children: [
                  _buildTopBar(context, generator),
                  if (generator.isGenerating && generator.hasResult)
                    const LinearProgressIndicator(
                      key: Key('result_regenerating_progress'),
                      minHeight: 2.5,
                      backgroundColor: _surfaceLowest,
                      valueColor: AlwaysStoppedAnimation<Color>(_primaryViolet),
                    ),
                  Expanded(
                    child: _buildBody(
                      context: context,
                      generator: generator,
                      activeTrackId: activeTrack?.id,
                      isAudioPlaying: isAudioPlaying,
                      isSaving: isSaving,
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

  Widget _buildTopBar(BuildContext context, AiPlaylistProvider generator) {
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
            key: const Key('result_back_button'),
            tooltip: 'Back to Generator',
            onPressed: _navigateToGenerator,
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: _textSecondary,
              size: 22,
            ),
          ),
          const Expanded(
            child: Text(
              'Generated Playlist',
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
          if (generator.hasResult)
            IconButton(
              key: const Key('result_top_regenerate_button'),
              tooltip: 'Regenerate Proposal',
              onPressed: generator.isGenerating
                  ? null
                  : () => unawaited(_handleRegenerate(generator)),
              icon: const Icon(
                Icons.refresh_rounded,
                color: _textSecondary,
                size: 22,
              ),
            ),
          IconButton(
            key: const Key('result_tune_parameters_button'),
            tooltip: 'Tune Parameters',
            onPressed: _navigateToGenerator,
            icon: const Icon(
              Icons.tune_rounded,
              color: _primaryViolet,
              size: 21,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required AiPlaylistProvider generator,
    required String? activeTrackId,
    required bool isAudioPlaying,
    required bool isSaving,
  }) {
    if (generator.isGenerating && !generator.hasResult) {
      return const Center(
        key: Key('result_loading_state'),
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                strokeWidth: 2.4,
                color: _primaryViolet,
              ),
              SizedBox(height: 14),
              Text(
                'Generating curated playlist proposal...',
                style: TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 14,
                  color: _textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final proposal = generator.result;
    if (proposal == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            key: const Key('result_empty_state'),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _borderColor),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: _primaryContainer.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: _primaryViolet,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'No Generated Playlist Yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Describe a mood, duration, and acoustic preferences in the AI Playlist Generator to curate a validated proposal from the Cadence catalogue.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 13.5,
                    height: 1.45,
                    color: _textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  key: const Key('result_open_generator_cta'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryContainer,
                    foregroundColor: _onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _navigateToGenerator,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Configure & Generate'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      key: const Key('result_scroll_view'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (generator.errorMessage != null) ...[
          _buildInlineErrorBanner(context, generator),
          const SizedBox(height: 12),
        ],
        _buildHeroCard(generator, proposal),
        const SizedBox(height: 14),
        _buildPrimaryActionRow(
          generator: generator,
          proposal: proposal,
          isSaving: isSaving,
        ),
        const SizedBox(height: 18),
        if (proposal.tracks.isEmpty)
          _buildNoTracksCard(generator, proposal)
        else
          _buildTrackListSection(
            generator: generator,
            proposal: proposal,
            activeTrackId: activeTrackId,
            isAudioPlaying: isAudioPlaying,
          ),
      ],
    );
  }

  Widget _buildInlineErrorBanner(
    BuildContext context,
    AiPlaylistProvider generator,
  ) {
    final authIssue = generator.isUnauthenticated || generator.isSessionExpired;
    return Container(
      key: const Key('result_error_banner'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _errorColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, size: 18, color: _errorColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  generator.errorMessage!,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 13,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  key: const Key('result_error_action_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _surfaceHigh,
                    foregroundColor: _textPrimary,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: authIssue
                      ? () => Navigator.of(context).pushNamed(RouteNames.signIn)
                      : () => unawaited(_handleRegenerate(generator)),
                  icon: Icon(
                    authIssue ? Icons.login_rounded : Icons.refresh_rounded,
                    size: 16,
                  ),
                  label: Text(authIssue ? 'Sign In' : 'Retry'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroCard(
    AiPlaylistProvider generator,
    PlaylistGenerationModel proposal,
  ) {
    final durationLabel = proposal.totalDurationSeconds > 0
        ? '${DurationUtils.formatTrackDuration(proposal.totalDuration)}'
              '${proposal.hasApproximateDuration ? ' approx.' : ''}'
        : 'Duration varies';

    final activeTags = <String>[
      proposal.mood,
      proposal.energyArc.label,
      '${proposal.noveltyRatio}% Discovery',
      if (proposal.losslessOnly) 'Lossless',
      if (proposal.instrumentalOnly) 'Instrumental',
      if (proposal.includeLikedArtists) 'Liked Artists',
      if (proposal.customStemsOnly) 'Stem-Ready',
    ];

    return Container(
      key: const Key('result_hero_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      generator.isSaved
                          ? Icons.check_circle_rounded
                          : Icons.graphic_eq_rounded,
                      size: 15,
                      color: _tertiaryGreen,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      generator.isSaved
                          ? 'SAVED PLAYLIST'
                          : 'VALIDATED PROPOSAL',
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: _tertiaryGreen,
                      ),
                    ),
                  ],
                ),
              ),
              if (generator.isSaved && generator.savedPlaylistId != null)
                TextButton.icon(
                  key: const Key('result_open_saved_playlist_button'),
                  style: TextButton.styleFrom(
                    foregroundColor: _primaryViolet,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () =>
                      _openSavedPlaylist(generator.savedPlaylistId!),
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: const Text('Open'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PlaylistCover(
                coverUrl: proposal.tracks.isNotEmpty
                    ? proposal.tracks.first.artworkUrl
                    : null,
                size: 64,
                borderRadius: 12,
                seedKey: proposal.proposalId ?? proposal.prompt,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      proposal.title ?? '${proposal.mood} AI Proposal',
                      key: const Key('result_playlist_title'),
                      style: const TextStyle(
                        fontFamily: AppFonts.display,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${proposal.tracks.length} ${proposal.tracks.length == 1 ? 'Track' : 'Tracks'} • $durationLabel',
                      key: const Key('result_playlist_stats'),
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _textSecondary,
                      ),
                    ),
                    if (proposal.description != null &&
                        proposal.description!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        proposal.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppFonts.primary,
                          fontSize: 12,
                          height: 1.35,
                          color: _outline,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (proposal.prompt.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: _surfaceLowest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _borderColor),
              ),
              child: Text(
                '"${proposal.prompt.trim()}"',
                style: const TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 12.5,
                  fontStyle: FontStyle.italic,
                  height: 1.4,
                  color: _textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: activeTags
                .map(
                  (tag) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _surfaceHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      tag,
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: _secondaryBlue,
                      ),
                    ),
                  ),
                )
                .toList(growable: false),
          ),
          if (proposal.tracks.isNotEmpty) ...[
            const SizedBox(height: 12),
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
          ],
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
        ],
      ),
    );
  }

  Widget _buildPrimaryActionRow({
    required AiPlaylistProvider generator,
    required PlaylistGenerationModel proposal,
    required bool isSaving,
  }) {
    final hasTracks = proposal.tracks.isNotEmpty;
    final busy = generator.isGenerating || isSaving;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: FilledButton.icon(
                  key: const Key('result_play_all_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryContainer,
                    foregroundColor: _onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: hasTracks && !busy
                      ? () => unawaited(_handlePlayAll(proposal))
                      : null,
                  icon: const Icon(Icons.play_arrow_rounded, size: 22),
                  label: const Text(
                    'Play All',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontWeight: FontWeight.w700,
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
                  key: const Key('result_save_playlist_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: generator.isSaved
                        ? _surfaceHigh
                        : _primaryViolet,
                    foregroundColor: generator.isSaved
                        ? _tertiaryGreen
                        : _onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: !hasTracks || busy
                      ? null
                      : () {
                          if (generator.isSaved &&
                              generator.savedPlaylistId != null) {
                            _openSavedPlaylist(generator.savedPlaylistId!);
                          } else {
                            unawaited(_handleSavePlaylist(generator, proposal));
                          }
                        },
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _onPrimary,
                          ),
                        )
                      : Icon(
                          generator.isSaved
                              ? Icons.bookmark_added_rounded
                              : Icons.bookmark_add_outlined,
                          size: 19,
                        ),
                  label: Text(
                    isSaving
                        ? 'Saving...'
                        : (generator.isSaved ? 'Saved' : 'Save Playlist'),
                    style: const TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 44,
          child: OutlinedButton.icon(
            key: const Key('result_regenerate_button'),
            style: OutlinedButton.styleFrom(
              backgroundColor: _surfaceContainer,
              foregroundColor: _textPrimary,
              side: const BorderSide(color: _borderColor),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: busy
                ? null
                : () => unawaited(_handleRegenerate(generator)),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(
              generator.isGenerating
                  ? 'Regenerating Proposal...'
                  : 'Regenerate Proposal',
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNoTracksCard(
    AiPlaylistProvider generator,
    PlaylistGenerationModel proposal,
  ) {
    return Container(
      key: const Key('result_no_tracks_card'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'No Tracks in Proposal',
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            proposal.warnings.isNotEmpty ? proposal.warnings.join(' ') : 'No catalogue tracks remain in this proposal. Regenerate or adjust your parameters to build a new tracklist.',
            style: const TextStyle(
              fontFamily: AppFonts.primary,
              fontSize: 13,
              height: 1.45,
              color: _textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (generator.losslessOnly ||
                  generator.instrumentalOnly ||
                  generator.customStemsOnly)
                FilledButton.icon(
                  key: const Key('result_relax_filters_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                  ),
                  onPressed: generator.isGenerating
                      ? null
                      : () => unawaited(generator.relaxFiltersAndRetry()),
                  icon: const Icon(Icons.filter_alt_off_rounded, size: 17),
                  label: const Text('Relax Filters & Retry'),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _textPrimary,
                  side: const BorderSide(color: _borderColor),
                ),
                onPressed: _navigateToGenerator,
                icon: const Icon(Icons.tune_rounded, size: 17),
                label: const Text('Adjust Parameters'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTrackListSection({
    required AiPlaylistProvider generator,
    required PlaylistGenerationModel proposal,
    required String? activeTrackId,
    required bool isAudioPlaying,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'GENERATED TRACKLIST',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: _textSecondary,
              ),
            ),
            Text(
              'Tap any track to preview',
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 11,
                color: _outline,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < proposal.tracks.length; i++) ...[
          _ResultTrackTile(
            index: i,
            track: proposal.tracks[i],
            isActive: activeTrackId == proposal.tracks[i].id,
            isPlaying: activeTrackId == proposal.tracks[i].id && isAudioPlaying,
            onTap: () => unawaited(_handleTrackTap(proposal, i)),
            onAddToQueue: () => _handleAppendSingleTrack(proposal.tracks[i]),
            onRemove: () =>
                generator.removeTrackFromProposal(proposal.tracks[i].id),
          ),
          if (i < proposal.tracks.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _ResultTrackTile extends StatelessWidget {
  const _ResultTrackTile({
    required this.index,
    required this.track,
    required this.isActive,
    required this.isPlaying,
    required this.onTap,
    required this.onAddToQueue,
    required this.onRemove,
  });

  final int index;
  final GeneratedTrackItem track;
  final bool isActive;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onAddToQueue;
  final VoidCallback onRemove;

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
      color: isActive ? const Color(0xFF292933) : const Color(0xFF1F1F28),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('result_track_tile_${track.id}'),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive
                  ? const Color(0xFFD0BCFF).withValues(alpha: 0.6)
                  : const Color(0xFF28283F),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  (index + 1).toString().padLeft(2, '0'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isActive
                        ? const Color(0xFFD0BCFF)
                        : const Color(0xFF958EA0),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Stack(
                alignment: Alignment.center,
                children: [
                  PlaylistCover(
                    coverUrl: track.artworkUrl,
                    size: 44,
                    borderRadius: 9,
                    seedKey: track.id,
                  ),
                  if (isActive)
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 22,
                        color: const Color(0xFFD0BCFF),
                      ),
                    ),
                ],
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
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isActive
                            ? const Color(0xFFD0BCFF)
                            : const Color(0xFFE4E1EE),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.matchReason.isNotEmpty
                          ? '${track.artistName} • ${track.matchReason}'
                          : track.artistName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.primary,
                        fontSize: 12,
                        color: Color(0xFFCBC3D7),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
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
                  if (track.durationSeconds > 0 &&
                      badgeText !=
                          DurationUtils.formatTrackDuration(
                            track.duration,
                          )) ...[
                    const SizedBox(height: 3),
                    Text(
                      DurationUtils.formatTrackDuration(track.duration),
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 10,
                        color: Color(0xFF958EA0),
                      ),
                    ),
                  ],
                ],
              ),
              PopupMenuButton<String>(
                key: Key('result_track_menu_${track.id}'),
                tooltip: 'Track options',
                color: const Color(0xFF292933),
                icon: const Icon(
                  Icons.more_vert_rounded,
                  size: 19,
                  color: Color(0xFFCBC3D7),
                ),
                onSelected: (value) {
                  switch (value) {
                    case 'play':
                      onTap();
                    case 'queue':
                      onAddToQueue();
                    case 'remove':
                      onRemove();
                  }
                },
                itemBuilder: (_) => const <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(
                    value: 'play',
                    child: Row(
                      children: [
                        Icon(
                          Icons.play_arrow_rounded,
                          size: 18,
                          color: Color(0xFFE4E1EE),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Play Track',
                          style: TextStyle(color: Color(0xFFE4E1EE)),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'queue',
                    child: Row(
                      children: [
                        Icon(
                          Icons.add_to_queue_rounded,
                          size: 18,
                          color: Color(0xFFE4E1EE),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Add to Queue',
                          style: TextStyle(color: Color(0xFFE4E1EE)),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'remove',
                    child: Row(
                      children: [
                        Icon(
                          Icons.remove_circle_outline_rounded,
                          size: 18,
                          color: Color(0xFFFFB4AB),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Remove from Proposal',
                          style: TextStyle(color: Color(0xFFFFB4AB)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavePlaylistDraft {
  const _SavePlaylistDraft({
    required this.name,
    required this.description,
    required this.visibility,
  });

  final String name;
  final String description;
  final String visibility;
}

class _SaveGeneratedPlaylistDialog extends StatefulWidget {
  const _SaveGeneratedPlaylistDialog({
    required this.initialTitle,
    required this.initialDescription,
    required this.trackCount,
  });

  final String initialTitle;
  final String initialDescription;
  final int trackCount;

  @override
  State<_SaveGeneratedPlaylistDialog> createState() =>
      _SaveGeneratedPlaylistDialogState();
}

class _SaveGeneratedPlaylistDialogState
    extends State<_SaveGeneratedPlaylistDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _descController;
  String _visibility = 'private';

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialTitle);
    _descController = TextEditingController(text: widget.initialDescription);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1F1F28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF28283F)),
      ),
      title: const Text(
        'Save Generated Playlist',
        style: TextStyle(
          fontFamily: AppFonts.display,
          color: Color(0xFFE4E1EE),
          fontWeight: FontWeight.w700,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Confirm saving ${widget.trackCount} validated '
              '${widget.trackCount == 1 ? 'track' : 'tracks'} to your personal playlists.',
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                fontSize: 13,
                color: Color(0xFFCBC3D7),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('result_save_title_input'),
              controller: _titleController,
              style: const TextStyle(color: Color(0xFFE4E1EE)),
              decoration: const InputDecoration(labelText: 'Playlist Title'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('result_save_description_input'),
              controller: _descController,
              maxLines: 2,
              style: const TextStyle(color: Color(0xFFE4E1EE)),
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text(
                  'Visibility:',
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 12,
                    color: Color(0xFFCBC3D7),
                  ),
                ),
                const SizedBox(width: 10),
                ChoiceChip(
                  label: const Text('Private'),
                  selected: _visibility == 'private',
                  onSelected: (_) => setState(() => _visibility = 'private'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Public'),
                  selected: _visibility == 'public',
                  onSelected: (_) => setState(() => _visibility = 'public'),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('result_save_confirm_button'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFD0BCFF),
            foregroundColor: const Color(0xFF3C0091),
          ),
          onPressed: () => Navigator.of(context).pop(
            _SavePlaylistDraft(
              name: _titleController.text.trim(),
              description: _descController.text.trim(),
              visibility: _visibility,
            ),
          ),
          child: const Text('Save Playlist'),
        ),
      ],
    );
  }
}
