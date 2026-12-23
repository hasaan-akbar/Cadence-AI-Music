import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/duration_utils.dart';
import '../../../shared/enums/playback_status.dart';
import '../../music_player/providers/player_provider.dart';
import '../models/lyrics_model.dart';
import '../models/user_lyrics_model.dart';
import '../providers/lyrics_provider.dart';
import '../services/lyrics_sync_draft_service.dart';
import '../services/lyrics_sync_editor_controller.dart';

/// Phase 6 — Stage 3: Manual Lyrics Timing Adjustment & Synchronization Editor.
///
/// Allows users to adjust individual or batch lyric timestamps, sync lines to
/// the real audio playback position from [PlayerProvider], preview modified
/// synchronization using Stage 1's `O(log n)` engine and Stage 2 smooth
/// auto-scroll, undo/reset edits, and save eligible personal lyrics through
/// Phase 5 Stage 6 authenticated APIs.
class LyricsSyncEditorScreen extends StatefulWidget {
  const LyricsSyncEditorScreen({
    super.key,
    this.title = 'Synchronization Editor',
    this.artist = '',
    this.sourceTrackId,
    this.userLyrics,
    this.trackLyrics,
    this.controller,
    this.draftService,
    this.playbackPositionOverride,
    this.activeTrackIdOverride,
  });

  final String title;
  final String artist;
  final String? sourceTrackId;
  final UserLyricsModel? userLyrics;
  final LyricsModel? trackLyrics;
  final LyricsSyncEditorController? controller;
  final LyricsSyncDraftService? draftService;
  final Duration? playbackPositionOverride;
  final String? activeTrackIdOverride;

  @override
  State<LyricsSyncEditorScreen> createState() => _LyricsSyncEditorScreenState();
}

class _LyricsSyncEditorScreenState extends State<LyricsSyncEditorScreen> {
  static const Color _bgLowest = Color(0xFF0D0D16);
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _warningAmber = Color(0xFFF59E0B);
  static const Color _errorColor = Color(0xFFFFB4AB);

  late final LyricsSyncEditorController _controller;
  late final bool _ownsController;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _customOffsetController = TextEditingController();
  List<GlobalKey> _lineKeys = const <GlobalKey>[];

  bool _previewFollowEnabled = true;
  bool _userManualScroll = false;
  bool _isProgrammaticScroll = false;
  int _lastScrolledIndex = -1;
  int _scrollToken = 0;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = LyricsSyncEditorController(
        title: widget.userLyrics?.title ?? widget.title,
        artist: widget.userLyrics?.artist ?? widget.artist,
        sourceTrackId: widget.sourceTrackId ?? widget.trackLyrics?.trackId,
        userLyrics: widget.userLyrics,
        trackLyrics: widget.trackLyrics,
        draftService: widget.draftService,
      );
      _ownsController = true;
    }
    _syncLineKeys(_controller.editedLines.length);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_checkAndPromptDraftRecovery());
    });
  }

  Future<void> _checkAndPromptDraftRecovery() async {
    final found = await _controller.checkForRecoverableDraft();
    if (!found || !mounted) return;
    final choice = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceContainer,
        title: const Text(
          'Recover Unsaved Timing Draft?',
          style: TextStyle(color: _textPrimary),
        ),
        content: const Text(
          'An unsaved lyrics timing draft was found from a previous session. Would you like to restore it or discard it?',
          style: TextStyle(color: _textSecondary),
        ),
        actions: [
          TextButton(
            key: const Key('sync_editor_recovery_discard_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Discard Draft'),
          ),
          FilledButton(
            key: const Key('sync_editor_recovery_restore_button'),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryViolet,
              foregroundColor: _onPrimary,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Restore Draft'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == true) {
      _controller.restoreRecoveredDraft();
    } else if (choice == false) {
      await _controller.discardRecoveredDraft();
    }
  }

  @override
  void dispose() {
    _scrollToken++;
    _scrollController.dispose();
    _customOffsetController.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _syncLineKeys(int count) {
    if (_lineKeys.length != count) {
      _lineKeys = List<GlobalKey>.generate(count, (_) => GlobalKey());
    }
  }

  PlayerProvider? _watchOptionalPlayer(BuildContext context) {
    try {
      return context.watch<PlayerProvider>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  LyricsProvider? _readOptionalLyrics(BuildContext context) {
    try {
      return context.read<LyricsProvider>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  void _schedulePreviewScroll(int activeIdx, {bool force = false}) {
    if (!_previewFollowEnabled ||
        (_userManualScroll && !force) ||
        activeIdx < 0 ||
        activeIdx >= _lineKeys.length) {
      return;
    }
    if (!force && activeIdx == _lastScrolledIndex) return;

    _lastScrolledIndex = activeIdx;
    final token = ++_scrollToken;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          token != _scrollToken ||
          (_userManualScroll && !force) ||
          activeIdx >= _lineKeys.length ||
          !_scrollController.hasClients) {
        return;
      }
      final targetContext = _lineKeys[activeIdx].currentContext;
      if (targetContext == null) return;
      final renderObject = targetContext.findRenderObject();
      final viewport = RenderAbstractViewport.maybeOf(renderObject);
      if (renderObject == null || viewport == null) return;

      final pos = _scrollController.position;
      final revealed = viewport.getOffsetToReveal(renderObject, 0.42);
      final target = revealed.offset.clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      if ((pos.pixels - target).abs() < 2.0) return;

      _isProgrammaticScroll = true;
      unawaited(
        _scrollController
            .animateTo(
              target,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
            )
            .whenComplete(() {
              if (token == _scrollToken) {
                _isProgrammaticScroll = false;
              }
            }),
      );
    });
  }

  Future<bool> _confirmDiscardIfNeeded() async {
    if (!_controller.hasUnsavedChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceContainer,
        title: const Text(
          'Discard Unsaved Timing Changes?',
          style: TextStyle(color: _textPrimary),
        ),
        content: const Text(
          'You have unsaved lyrics timing adjustments. Leave without saving?',
          style: TextStyle(color: _textSecondary),
        ),
        actions: [
          TextButton(
            key: const Key('sync_editor_keep_editing_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            key: const Key('sync_editor_discard_button'),
            style: FilledButton.styleFrom(
              backgroundColor: _errorColor,
              foregroundColor: const Color(0xFF690005),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard == true;
  }

  String _formatMs(int ms) {
    final safe = ms < 0 ? 0 : ms;
    final dur = Duration(milliseconds: safe);
    final base = DurationUtils.formatTrackDuration(dur);
    final tenths = (safe % 1000) ~/ 10;
    return '$base.${tenths.toString().padLeft(2, '0')}';
  }

  void _applyCustomBatchOffset({bool allTimedLines = false}) {
    final parsed = int.tryParse(_customOffsetController.text.trim());
    if (parsed == null || parsed == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a non-zero offset in milliseconds (e.g. -150 or 200).'),
        ),
      );
      return;
    }
    _controller.applyBatchOffset(parsed, allTimedLines: allTimedLines);
  }

  @override
  Widget build(BuildContext context) {
    final playerProvider = _watchOptionalPlayer(context);
    final playbackPos =
        widget.playbackPositionOverride ??
        playerProvider?.state.position ??
        Duration.zero;
    final activeTrackId =
        widget.activeTrackIdOverride ?? playerProvider?.state.currentTrack?.id;
    final isPlaying = playerProvider?.state.isPlaying ?? false;
    final isPaused = playerProvider?.state.status == PlaybackStatus.paused;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final lines = _controller.editedLines;
        _syncLineKeys(lines.length);

        final preview = _controller.evaluatePreview(
          playbackPos,
          isPaused: isPaused,
        );
        if (preview.activeLineIndex >= 0 && !isPaused) {
          _schedulePreviewScroll(preview.activeLineIndex);
        }

        final trackMatches = _controller.matchesActiveTrack(activeTrackId);

        return PopScope(
          canPop: !_controller.hasUnsavedChanges,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final shouldPop = await _confirmDiscardIfNeeded();
            if (shouldPop && context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: Scaffold(
            backgroundColor: _bgLowest,
            appBar: AppBar(
              backgroundColor: _surfaceCanvas,
              foregroundColor: _textPrimary,
              elevation: 0,
              leading: IconButton(
                key: const Key('sync_editor_back_button'),
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () async {
                  final canLeave = await _confirmDiscardIfNeeded();
                  if (canLeave && context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
              ),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _controller.title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      if (_controller.hasUnsavedChanges ||
                          _controller.draftStatus !=
                              LyricsSyncDraftStatus.idle) ...[
                        const SizedBox(width: 8),
                        _buildDraftStatusBadge(),
                      ],
                    ],
                  ),
                  if (_controller.artist.isNotEmpty)
                    Text(
                      _controller.artist,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
              actions: [
                IconButton(
                  key: const Key('sync_editor_undo_button'),
                  tooltip: 'Undo',
                  onPressed: _controller.canUndo ? _controller.undo : null,
                  icon: const Icon(Icons.undo_rounded),
                ),
                IconButton(
                  key: const Key('sync_editor_reset_all_button'),
                  tooltip: 'Reset all timing changes',
                  onPressed: _controller.hasUnsavedChanges
                      ? _controller.resetAll
                      : null,
                  icon: const Icon(Icons.restore_rounded),
                ),
                if (_controller.canPersist)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TextButton(
                      key: const Key('sync_editor_save_button'),
                      onPressed:
                          (_controller.hasUnsavedChanges &&
                              !_controller.isSaving)
                          ? () async {
                              final lyricsProv = _readOptionalLyrics(context);
                              if (lyricsProv == null) return;
                              await _controller.saveChanges(lyricsProv);
                            }
                          : null,
                      child: Text(
                        _controller.isSaving ? 'Saving...' : 'Save',
                        style: TextStyle(
                          color:
                              (_controller.hasUnsavedChanges &&
                                  !_controller.isSaving)
                              ? _primaryViolet
                              : _textSecondary.withValues(alpha: 0.4),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            body: SafeArea(
              child: Column(
                children: [
                  _buildPlaybackBar(
                    playbackPos: playbackPos,
                    isPlaying: isPlaying,
                    playerProvider: playerProvider,
                    previewActiveIndex: preview.activeLineIndex,
                    trackMatches: trackMatches,
                  ),
                  if (!_controller.canPersist)
                    _buildNoticeBanner(
                      key: const Key('sync_editor_preview_only_banner'),
                      text: _controller.persistenceRestrictionReason!,
                      color: _secondaryBlue,
                      icon: Icons.info_outline_rounded,
                    ),
                  if (_controller.versionConflict)
                    _buildConflictBanner(context),
                  if (_controller.errorMessage != null &&
                      !_controller.versionConflict)
                    _buildErrorWithRetryBanner(context),
                  if (_controller.statusMessage != null)
                    _buildNoticeBanner(
                      key: const Key('sync_editor_status_banner'),
                      text: _controller.statusMessage!,
                      color: _primaryViolet,
                      icon: Icons.check_circle_outline_rounded,
                    ),
                  if (_controller.orderingWarning != null)
                    _buildNoticeBanner(
                      key: const Key('sync_editor_ordering_warning'),
                      text: _controller.orderingWarning!,
                      color: _warningAmber,
                      icon: Icons.warning_amber_rounded,
                    ),
                  _buildControlsPanel(
                    playbackPos: playbackPos,
                    activeTrackId: activeTrackId,
                  ),
                  Expanded(
                    child: _buildLyricsList(
                      lines: lines,
                      activePreviewIndex: preview.activeLineIndex,
                      upcomingPreviewIndex: preview.nextLineIndex,
                      playerProvider: playerProvider,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPlaybackBar({
    required Duration playbackPos,
    required bool isPlaying,
    required PlayerProvider? playerProvider,
    required int previewActiveIndex,
    required bool trackMatches,
  }) {
    final selectedIdx = _controller.selectedIndex;
    final selectedMs =
        (selectedIdx != null && selectedIdx < _controller.editedLines.length)
        ? _controller.editedLines[selectedIdx].startTimeMs
        : null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      color: _surfaceCanvas,
      child: Row(
        children: [
          IconButton.filledTonal(
            key: const Key('sync_editor_play_pause_button'),
            onPressed: playerProvider != null
                ? () => unawaited(playerProvider.togglePlayPause())
                : null,
            style: IconButton.styleFrom(
              backgroundColor: _primaryViolet.withValues(alpha: 0.2),
              foregroundColor: _primaryViolet,
            ),
            icon: Icon(
              isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Playback: ${_formatMs(playbackPos.inMilliseconds)}',
                  key: const Key('sync_editor_playback_position'),
                  style: const TextStyle(
                    color: _textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  !trackMatches
                      ? 'Different track playing — return to this song to sync'
                      : (selectedMs != null
                            ? 'Selected Line ${selectedIdx! + 1}: ${_formatMs(selectedMs)} • Preview: ${previewActiveIndex >= 0 ? 'Line ${previewActiveIndex + 1}' : 'Waiting'}'
                            : 'Select a line below to adjust timing'),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: trackMatches ? _textSecondary : _warningAmber,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          FilterChip(
            key: const Key('sync_editor_preview_follow_chip'),
            label: const Text('Preview'),
            selected: _previewFollowEnabled,
            onSelected: (v) => setState(() => _previewFollowEnabled = v),
            selectedColor: _secondaryBlue.withValues(alpha: 0.22),
            backgroundColor: _surfaceContainer,
            labelStyle: TextStyle(
              color: _previewFollowEnabled ? _secondaryBlue : _textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConflictBanner(BuildContext context) {
    return Container(
      key: const Key('sync_editor_conflict_banner'),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _warningAmber),
      ),
      child: Row(
        children: [
          const Icon(Icons.sync_problem_rounded, color: _warningAmber, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _controller.errorMessage ?? 'Version conflict detected.',
              style: const TextStyle(color: _textSecondary, fontSize: 12),
            ),
          ),
          TextButton(
            key: const Key('sync_editor_reload_latest_button'),
            onPressed: () async {
              final lyricsProv = _readOptionalLyrics(context);
              if (lyricsProv != null) {
                await _controller.reloadLatestFromServer(lyricsProv);
              }
            },
            child: const Text('Reload'),
          ),
        ],
      ),
    );
  }

  Widget _buildDraftStatusBadge() {
    final status = _controller.draftStatus;
    final String label;
    final Color color;
    switch (status) {
      case LyricsSyncDraftStatus.savingDraft:
        label = 'Saving Draft';
        color = _secondaryBlue;
      case LyricsSyncDraftStatus.draftSaved:
        label = 'Draft Saved';
        color = _primaryViolet;
      case LyricsSyncDraftStatus.recoveryAvailable:
        label = 'Recovery Available';
        color = _secondaryBlue;
      case LyricsSyncDraftStatus.saveFailed:
        label = 'Save Failed';
        color = _errorColor;
      case LyricsSyncDraftStatus.unsavedChanges:
      case LyricsSyncDraftStatus.idle:
        label = 'Unsaved Changes';
        color = _warningAmber;
    }
    return Container(
      key: const Key('sync_editor_unsaved_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildErrorWithRetryBanner(BuildContext context) {
    final canRetry =
        _controller.draftStatus == LyricsSyncDraftStatus.saveFailed;
    return Container(
      key: const Key('sync_editor_error_banner'),
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _errorColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _errorColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: _errorColor, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _controller.errorMessage!,
              style: const TextStyle(color: _errorColor, fontSize: 11.5),
            ),
          ),
          if (canRetry)
            TextButton(
              key: const Key('sync_editor_retry_save_button'),
              onPressed: () async {
                if (_controller.canPersist) {
                  final lyricsProv = _readOptionalLyrics(context);
                  if (lyricsProv != null) {
                    await _controller.saveChanges(lyricsProv);
                    return;
                  }
                }
                await _controller.persistDraftNow();
              },
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }

  Widget _buildNoticeBanner({
    required Key key,
    required String text,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      key: key,
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlsPanel({
    required Duration playbackPos,
    required String? activeTrackId,
  }) {
    final step = _controller.stepMs;
    final inBatch = _controller.isBatchMode;
    final selectedCount = _controller.batchSelectedIndices.length;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _primaryViolet.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final ms in const <int>[50, 100, 250]) ...[
                ChoiceChip(
                  key: Key('sync_editor_step_$ms'),
                  label: Text('${ms}ms'),
                  selected: step == ms,
                  onSelected: (_) => _controller.setStepMs(ms),
                  selectedColor: _primaryViolet.withValues(alpha: 0.25),
                  backgroundColor: _surfaceCanvas,
                  labelStyle: TextStyle(
                    color: step == ms ? _primaryViolet : _textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              const Spacer(),
              FilterChip(
                key: const Key('sync_editor_batch_mode_chip'),
                label: Text(inBatch ? 'Batch ($selectedCount)' : 'Batch'),
                selected: inBatch,
                onSelected: _controller.setBatchMode,
                selectedColor: _secondaryBlue.withValues(alpha: 0.25),
                backgroundColor: _surfaceCanvas,
                labelStyle: TextStyle(
                  color: inBatch ? _secondaryBlue : _textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (!inBatch)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  key: const Key('sync_editor_shift_back_button'),
                  onPressed: _controller.selectedIndex != null
                      ? () => _controller.adjustSelectedLine(-step)
                      : null,
                  child: Text('-${step}ms'),
                ),
                OutlinedButton(
                  key: const Key('sync_editor_shift_forward_button'),
                  onPressed: _controller.selectedIndex != null
                      ? () => _controller.adjustSelectedLine(step)
                      : null,
                  child: Text('+${step}ms'),
                ),
                FilledButton.icon(
                  key: const Key('sync_editor_sync_now_button'),
                  onPressed: _controller.selectedIndex != null
                      ? () => _controller.syncSelectedToPosition(
                          playbackPos,
                          activePlaybackTrackId: activeTrackId,
                        )
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                  ),
                  icon: const Icon(Icons.my_location_rounded, size: 15),
                  label: const Text('Sync to Current Position'),
                ),
                TextButton(
                  key: const Key('sync_editor_reset_line_button'),
                  onPressed:
                      (_controller.selectedIndex != null &&
                          _controller.isLineModified(_controller.selectedIndex!))
                      ? _controller.resetSelectedLine
                      : null,
                  child: const Text('Reset Line'),
                ),
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    OutlinedButton(
                      key: const Key('sync_editor_batch_back_button'),
                      onPressed: selectedCount > 0
                          ? () => _controller.applyBatchOffset(-step)
                          : null,
                      child: Text('Selected -${step}ms'),
                    ),
                    OutlinedButton(
                      key: const Key('sync_editor_batch_forward_button'),
                      onPressed: selectedCount > 0
                          ? () => _controller.applyBatchOffset(step)
                          : null,
                      child: Text('Selected +${step}ms'),
                    ),
                    TextButton(
                      key: const Key('sync_editor_select_all_timed_button'),
                      onPressed: _controller.selectAllTimedLines,
                      child: const Text('Select All Timed'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('sync_editor_custom_offset_input'),
                        controller: _customOffsetController,
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                        ),
                        style: const TextStyle(
                          color: _textPrimary,
                          fontSize: 12.5,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Custom offset ms (e.g. -150 or 200)',
                          hintStyle: TextStyle(
                            color: _textSecondary.withValues(alpha: 0.6),
                            fontSize: 12,
                          ),
                          filled: true,
                          fillColor: _surfaceCanvas,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('sync_editor_apply_custom_offset_button'),
                      onPressed: selectedCount > 0
                          ? () => _applyCustomBatchOffset()
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: _secondaryBlue,
                        foregroundColor: _onPrimary,
                      ),
                      child: const Text('Apply'),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildLyricsList({
    required List<dynamic> lines,
    required int activePreviewIndex,
    required int upcomingPreviewIndex,
    required PlayerProvider? playerProvider,
  }) {
    if (lines.isEmpty) {
      return const Center(
        child: Text(
          'No lyric lines available for timing adjustment.',
          style: TextStyle(color: _textSecondary),
        ),
      );
    }

    final isRtl = _controller.isRtl;

    return Stack(
      children: [
        NotificationListener<UserScrollNotification>(
          onNotification: (notification) {
            if (notification.direction != ScrollDirection.idle &&
                !_isProgrammaticScroll &&
                !_userManualScroll) {
              setState(() => _userManualScroll = true);
            }
            return false;
          },
          child: SingleChildScrollView(
            key: const Key('sync_editor_scroll_view'),
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < _controller.editedLines.length; i++)
                  _buildEditableLineTile(
                    index: i,
                    isActivePreview: i == activePreviewIndex,
                    isUpcomingPreview:
                        i == upcomingPreviewIndex && i != activePreviewIndex,
                    isRtl: isRtl,
                    playerProvider: playerProvider,
                  ),
              ],
            ),
          ),
        ),
        if (_userManualScroll && activePreviewIndex >= 0)
          Positioned(
            right: 14,
            bottom: 12,
            child: FilledButton.tonalIcon(
              key: const Key('sync_editor_resume_auto_scroll_button'),
              onPressed: () {
                setState(() {
                  _userManualScroll = false;
                  _lastScrolledIndex = -1;
                });
                _schedulePreviewScroll(activePreviewIndex, force: true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: _surfaceHigh,
                foregroundColor: _primaryViolet,
              ),
              icon: const Icon(Icons.my_location_rounded, size: 15),
              label: const Text('Resume Auto-Scroll'),
            ),
          ),
      ],
    );
  }

  Widget _buildEditableLineTile({
    required int index,
    required bool isActivePreview,
    required bool isUpcomingPreview,
    required bool isRtl,
    required PlayerProvider? playerProvider,
  }) {
    final line = _controller.editedLines[index];
    final original = _controller.originalLines[index];
    final isSelected = _controller.selectedIndex == index;
    final isBatchSelected = _controller.batchSelectedIndices.contains(index);
    final isModified = _controller.isLineModified(index);

    final bgColor = isSelected
        ? _primaryViolet.withValues(alpha: 0.16)
        : (isActivePreview
              ? _secondaryBlue.withValues(alpha: 0.12)
              : _surfaceCanvas);
    final borderColor = isSelected
        ? _primaryViolet
        : (isActivePreview
              ? _secondaryBlue.withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.06));

    return KeyedSubtree(
      key: _lineKeys[index],
      child: RepaintBoundary(
        child: Container(
          key: Key('sync_editor_line_$index'),
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: isSelected ? 1.4 : 1),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              if (_controller.isBatchMode) {
                _controller.toggleBatchLine(index);
              } else {
                _controller.selectLine(index);
              }
            },
            onDoubleTap: (playerProvider != null && line.hasTimestamp)
                ? () => unawaited(playerProvider.seek(line.startDuration))
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: isRtl
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (_controller.isBatchMode)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(
                            isBatchSelected
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            color: isBatchSelected
                                ? _secondaryBlue
                                : _textSecondary,
                            size: 18,
                          ),
                        ),
                      Text(
                        '#${index + 1}',
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        key: Key('sync_editor_ts_$index'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isModified
                              ? _primaryViolet.withValues(alpha: 0.22)
                              : _surfaceContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          line.hasTimestamp || index == 0
                              ? _formatMs(line.startTimeMs)
                              : 'Untimed',
                          style: TextStyle(
                            color: isModified ? _primaryViolet : _textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (isModified) ...[
                        const SizedBox(width: 6),
                        Text(
                          'orig ${_formatMs(original.startTimeMs)}',
                          style: TextStyle(
                            color: _textSecondary.withValues(alpha: 0.7),
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                      const Spacer(),
                      if (isActivePreview)
                        Container(
                          key: Key('sync_editor_active_badge_$index'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _secondaryBlue.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'ACTIVE',
                            style: TextStyle(
                              color: _secondaryBlue,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      else if (isUpcomingPreview)
                        Text(
                          'NEXT',
                          style: TextStyle(
                            color: _secondaryBlue.withValues(alpha: 0.7),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Directionality(
                    textDirection: isRtl
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    child: Text(
                      line.text,
                      softWrap: true,
                      textAlign: isRtl ? TextAlign.right : TextAlign.left,
                      style: TextStyle(
                        color: (isActivePreview || isSelected)
                            ? _textPrimary
                            : _textSecondary,
                        fontSize: isRtl ? 16 : 14.5,
                        fontWeight: (isActivePreview || isSelected)
                            ? FontWeight.w700
                            : FontWeight.w500,
                        height: isRtl ? 1.65 : 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
