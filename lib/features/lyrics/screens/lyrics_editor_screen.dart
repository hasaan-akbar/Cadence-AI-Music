import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../shared/enums/music_language.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/player_background.dart';
import '../models/lyrics_line_model.dart';
import '../models/lyrics_model.dart';
import '../providers/lyrics_provider.dart';
import '../widgets/lyrics_edit_toolbar.dart';

enum _SaveAction { newVersion, updateExisting }

/// Cadence AI Lyrics Editor screen (SRS §6.3, FR-LYR-07..09, BR-009, US-07).
///
/// Opens only for authenticated users when an existing/generated lyrics record
/// is available. Supports multi-line text & Roman transliteration editing,
/// undo/redo, manual & live-playback timestamp stamping, stale-timing flagging
/// on edited lines, discard confirmation, and persisting private personal
/// versions through the Dart backend without modifying protected canonical
/// lyrics.
class LyricsEditorScreen extends StatefulWidget {
  const LyricsEditorScreen({super.key, this.trackId});

  final String? trackId;

  @override
  State<LyricsEditorScreen> createState() => _LyricsEditorScreenState();
}

class _LyricsEditorScreenState extends State<LyricsEditorScreen> {
  static const Color _bgLowest = Color(0xFF0D0D16);
  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _warningAmber = Color(0xFFF59E0B);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _versionNameController = TextEditingController();

  String? _requestedTrackId;
  String? _hydratedLyricsKey;

  List<LyricsLineModel> _workingLines = <LyricsLineModel>[];
  final List<List<LyricsLineModel>> _undoStack = <List<LyricsLineModel>>[];
  final List<List<LyricsLineModel>> _redoStack = <List<LyricsLineModel>>[];

  int _selectedLineIndex = 0;
  _SaveAction _saveAction = _SaveAction.newVersion;
  bool _hasUnsavedChanges = false;
  int _editRevision = 0;
  String? _validationBanner;

  @override
  void dispose() {
    _versionNameController.dispose();
    super.dispose();
  }

  void _ensureLoadedAndHydrated({
    required String? resolvedTrackId,
    required LyricsProvider lyricsProvider,
  }) {
    if (resolvedTrackId == null || resolvedTrackId.isEmpty) return;

    if (_requestedTrackId != resolvedTrackId) {
      _requestedTrackId = resolvedTrackId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(lyricsProvider.loadLyrics(resolvedTrackId));
      });
    }

    final source = lyricsProvider.lyrics;
    if (source != null &&
        source.trackId == resolvedTrackId &&
        source.lines.isNotEmpty) {
      final key = '${source.trackId}:${source.lyricsId}:${source.versionNumber}';
      if (_hydratedLyricsKey != key) {
        _hydratedLyricsKey = key;
        _workingLines = List<LyricsLineModel>.from(source.lines);
        _undoStack.clear();
        _redoStack.clear();
        _selectedLineIndex = 0;
        _hasUnsavedChanges = false;
        _validationBanner = null;
        _saveAction = source.hasPersonalVersion
            ? _SaveAction.updateExisting
            : _SaveAction.newVersion;
        _versionNameController.text = source.hasPersonalVersion
            ? (source.versionName?.trim().isNotEmpty == true
                  ? source.versionName!.trim()
                  : 'Personal Edit v${source.versionNumber}')
            : 'Personal Edit v${source.versionNumber + 1}';
      }
    }
  }

  void _mutateLines(
    List<LyricsLineModel> Function(List<LyricsLineModel> current) transform, {
    bool bumpRevision = false,
  }) {
    _undoStack.add(List<LyricsLineModel>.from(_workingLines));
    if (_undoStack.length > 40) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
    setState(() {
      _workingLines = transform(List<LyricsLineModel>.from(_workingLines));
      if (_workingLines.isEmpty) {
        _selectedLineIndex = 0;
      } else {
        _selectedLineIndex = _selectedLineIndex.clamp(
          0,
          _workingLines.length - 1,
        );
      }
      _hasUnsavedChanges = true;
      _validationBanner = null;
      if (bumpRevision) {
        _editRevision++;
      }
    });
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(List<LyricsLineModel>.from(_workingLines));
    setState(() {
      _workingLines = _undoStack.removeLast();
      _selectedLineIndex = _workingLines.isEmpty
          ? 0
          : _selectedLineIndex.clamp(0, _workingLines.length - 1);
      _hasUnsavedChanges = _undoStack.isNotEmpty;
      _editRevision++;
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(List<LyricsLineModel>.from(_workingLines));
    setState(() {
      _workingLines = _redoStack.removeLast();
      _selectedLineIndex = _workingLines.isEmpty
          ? 0
          : _selectedLineIndex.clamp(0, _workingLines.length - 1);
      _hasUnsavedChanges = true;
      _editRevision++;
    });
  }

  void _updateLineText(int index, String newText) {
    if (index < 0 || index >= _workingLines.length) return;
    final line = _workingLines[index];
    if (line.text == newText) return;
    // SRS §6.3: invalidate/mark timing stale when line text changes without
    // recalculating or manually adjusting timestamps.
    _mutateLines((list) {
      list[index] = line.copyWith(
        text: newText,
        timingStale: line.hasTimestamp ? true : line.timingStale,
      );
      return list;
    });
  }

  void _updateLineRoman(int index, String newRoman) {
    if (index < 0 || index >= _workingLines.length) return;
    final line = _workingLines[index];
    if ((line.romanText ?? '') == newRoman) return;
    _mutateLines((list) {
      list[index] = line.copyWith(
        romanText: newRoman.trim().isEmpty ? null : newRoman,
        clearRomanText: newRoman.trim().isEmpty,
      );
      return list;
    });
  }

  void _stampLiveTimestamp(PlayerProvider playerProvider) {
    if (_workingLines.isEmpty) return;
    final idx = _selectedLineIndex.clamp(0, _workingLines.length - 1);
    final posMs = playerProvider.state.position.inMilliseconds;
    _mutateLines((list) {
      final line = list[idx];
      final nextEnd = (line.endTimeMs > 0 && line.endTimeMs < posMs)
          ? posMs + 4000
          : line.endTimeMs;
      list[idx] = line.copyWith(
        startTimeMs: posMs,
        endTimeMs: nextEnd,
        timingStale: false,
      );
      return list;
    }, bumpRevision: true);
    _showSnack(
      context,
      'Stamped line ${idx + 1} at ${DurationUtils.formatTrackDuration(Duration(milliseconds: posMs))}.',
    );
  }

  void _addNewLine() {
    final insertAfter = _workingLines.isEmpty
        ? 0
        : (_selectedLineIndex + 1).clamp(0, _workingLines.length);
    final suggestedStart = insertAfter > 0
        ? (_workingLines[insertAfter - 1].endTimeMs > 0
              ? _workingLines[insertAfter - 1].endTimeMs
              : _workingLines[insertAfter - 1].startTimeMs + 4000)
        : 0;
    _mutateLines((list) {
      list.insert(
        insertAfter,
        LyricsLineModel(
          startTimeMs: suggestedStart,
          endTimeMs: suggestedStart > 0 ? suggestedStart + 4000 : 0,
          text: '',
          timingStale: false,
        ),
      );
      _selectedLineIndex = insertAfter;
      return list;
    }, bumpRevision: true);
  }

  void _duplicateLine(int index) {
    if (index < 0 || index >= _workingLines.length) return;
    final source = _workingLines[index];
    final nextStart = source.endTimeMs > 0
        ? source.endTimeMs
        : source.startTimeMs + 4000;
    _mutateLines((list) {
      list.insert(
        index + 1,
        source.copyWith(
          startTimeMs: nextStart,
          endTimeMs: source.endTimeMs > source.startTimeMs
              ? nextStart + (source.endTimeMs - source.startTimeMs)
              : 0,
          timingStale: true,
        ),
      );
      _selectedLineIndex = index + 1;
      return list;
    }, bumpRevision: true);
  }

  void _removeLine(int index) {
    if (_workingLines.length <= 1) {
      setState(() {
        _validationBanner = 'Lyrics must retain at least one line.';
      });
      return;
    }
    _mutateLines((list) {
      list.removeAt(index);
      return list;
    }, bumpRevision: true);
  }

  Future<void> _openTimestampEditor(int index) async {
    if (index < 0 || index >= _workingLines.length) return;
    final line = _workingLines[index];
    final result = await showDialog<({int startMs, int endMs})?>(
      context: context,
      builder: (_) => _TimestampDialog(
        lineNumber: index + 1,
        initialStartMs: line.startTimeMs,
        initialEndMs: line.endTimeMs,
      ),
    );
    if (!mounted || result == null) return;
    _mutateLines((list) {
      list[index] = list[index].copyWith(
        startTimeMs: result.startMs,
        endTimeMs: result.endMs,
        timingStale: false,
      );
      return list;
    }, bumpRevision: true);
  }

  String? _validateDraft() {
    final cleanedLines = _workingLines
        .where((l) => l.text.trim().isNotEmpty)
        .toList(growable: false);
    if (cleanedLines.isEmpty) {
      return 'Enter at least one non-empty lyric line before saving.';
    }
    for (var i = 0; i < cleanedLines.length; i++) {
      final line = cleanedLines[i];
      if (line.startTimeMs < 0 || line.endTimeMs < 0) {
        return 'Line ${i + 1} has a negative timestamp.';
      }
      if (line.endTimeMs > 0 && line.endTimeMs < line.startTimeMs) {
        return 'Line ${i + 1} end time cannot be earlier than start time.';
      }
    }
    return null;
  }

  Future<void> _saveDraft({
    required LyricsProvider lyricsProvider,
    required LyricsModel source,
  }) async {
    if (!_formKey.currentState!.validate()) return;
    final draftError = _validateDraft();
    if (draftError != null) {
      setState(() => _validationBanner = draftError);
      return;
    }

    final cleanedLines = _workingLines
        .map(
          (l) => l.copyWith(
            text: l.text.trim(),
            romanText: l.romanText?.trim().isEmpty == true
                ? null
                : l.romanText?.trim(),
            clearRomanText: l.romanText?.trim().isEmpty == true,
          ),
        )
        .where((l) => l.text.isNotEmpty)
        .toList(growable: false);

    final hasTiming = cleanedLines.any((l) => l.hasTimestamp);
    final anyStale = cleanedLines.any((l) => l.timingStale);
    final draft = LyricsModel(
      lyricsId: source.lyricsId,
      trackId: source.trackId,
      versionName: _versionNameController.text.trim(),
      parentVersionId: source.hasPersonalVersion
          ? source.parentVersionId
          : (source.lyricsId.isNotEmpty ? source.lyricsId : null),
      timingStatus: !hasTiming ? 'static' : (anyStale ? 'stale' : 'synced'),
      language: source.language,
      outputMode: source.outputMode,
      isSynchronized: hasTiming,
      isAiGenerated: source.isAiGenerated,
      sourceLabel: 'Personal Edit',
      translationLanguage: source.translationLanguage,
      narrativeSummary: source.narrativeSummary,
      hasPersonalVersion: true,
      versionNumber: source.versionNumber,
      lines: cleanedLines,
    );

    final canUpdateInPlace =
        source.hasPersonalVersion &&
        source.lyricsId.isNotEmpty &&
        _saveAction == _SaveAction.updateExisting;

    final saved = canUpdateInPlace
        ? await lyricsProvider.updateExistingPersonalVersion(
            trackId: source.trackId,
            lyricsId: source.lyricsId,
            draft: draft,
          )
        : await lyricsProvider.saveNewPersonalVersion(
            trackId: source.trackId,
            draft: draft,
          );

    if (!mounted) return;
    if (saved != null) {
      setState(() {
        _hasUnsavedChanges = false;
        _undoStack.clear();
        _redoStack.clear();
        _hydratedLyricsKey =
            '${saved.trackId}:${saved.lyricsId}:${saved.versionNumber}';
        _workingLines = List<LyricsLineModel>.from(saved.lines);
        _saveAction = _SaveAction.updateExisting;
        _validationBanner = null;
        _editRevision++;
      });
      _showSnack(
        context,
        canUpdateInPlace
            ? 'Updated "${saved.versionName ?? 'Personal Edit'}".'
            : 'Saved new personal version "${saved.versionName ?? 'v${saved.versionNumber}'}".',
      );
    } else {
      setState(() {
        _validationBanner =
            lyricsProvider.versionErrorMessage ??
            'Unable to save personal lyrics version.';
      });
    }
  }

  Future<bool> _confirmDiscardIfDirty() async {
    if (!_hasUnsavedChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceContainer,
        title: const Text(
          'Discard Unsaved Edits?',
          style: TextStyle(color: _textPrimary),
        ),
        content: const Text(
          'You have unsaved lyric edits. Leaving now will discard your changes.',
          style: TextStyle(color: _textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            key: const Key('lyrics_editor_confirm_discard_button'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF93000A),
              foregroundColor: const Color(0xFFFFDAD6),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard == true;
  }

  @override
  Widget build(BuildContext context) {
    final lyricsProvider = context.watch<LyricsProvider>();
    final playerProvider = _watchOptional<PlayerProvider>(context);
    final authProvider = _watchOptional<AuthProvider>(context);
    final activeTrack = playerProvider?.state.currentTrack;

    final routeArg = ModalRoute.of(context)?.settings.arguments;
    final routeTrackId = routeArg is String && routeArg.trim().isNotEmpty
        ? routeArg.trim()
        : null;

    final resolvedTrackId = widget.trackId?.trim().isNotEmpty == true
        ? widget.trackId!.trim()
        : (routeTrackId ??
              (activeTrack?.id.isNotEmpty == true ? activeTrack!.id : null));

    final isSignedIn =
        (authProvider?.isAuthenticated ?? false) ||
        lyricsProvider.readAccessToken != null;

    if (isSignedIn) {
      _ensureLoadedAndHydrated(
        resolvedTrackId: resolvedTrackId,
        lyricsProvider: lyricsProvider,
      );
    }

    final source = lyricsProvider.lyrics;
    final hasEditableLyrics =
        source != null &&
        resolvedTrackId != null &&
        source.trackId == resolvedTrackId &&
        source.lines.isNotEmpty;
    final matchingTrack =
        (activeTrack != null && activeTrack.id == resolvedTrackId)
        ? activeTrack
        : null;

    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldPop = await _confirmDiscardIfDirty();
        if (shouldPop && context.mounted) {
          setState(() => _hasUnsavedChanges = false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: _surfaceCanvas,
        appBar: AppBar(
          backgroundColor: _bgLowest.withValues(alpha: 0.90),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          toolbarHeight: 60,
          leading: IconButton(
            key: const Key('lyrics_editor_close_button'),
            tooltip: 'Cancel editing',
            onPressed: () async {
              final shouldPop = await _confirmDiscardIfDirty();
              if (shouldPop && context.mounted) {
                setState(() => _hasUnsavedChanges = false);
                Navigator.of(context).maybePop();
              }
            },
            icon: const Icon(Icons.close_rounded, color: _textPrimary),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'LYRICS EDITOR',
                style: TextStyle(
                  color: _primaryViolet,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              Text(
                matchingTrack?.title.isNotEmpty == true
                    ? matchingTrack!.title
                    : 'Personal Lyrics Draft',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _textPrimary,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        body: PlayerBackground(
          child: SafeArea(
            top: false,
            child: _buildBody(
              context,
              isSignedIn: isSignedIn,
              resolvedTrackId: resolvedTrackId,
              lyricsProvider: lyricsProvider,
              playerProvider: playerProvider,
              source: hasEditableLyrics ? source : null,
              matchingTrack: matchingTrack,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required bool isSignedIn,
    required String? resolvedTrackId,
    required LyricsProvider lyricsProvider,
    required PlayerProvider? playerProvider,
    required LyricsModel? source,
    required TrackModel? matchingTrack,
  }) {
    if (!isSignedIn) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: 'Sign In Required',
            subtitle:
                'Sign in to edit lyrics and save private personal versions. Protected catalogue lyrics cannot be modified by guests.',
            icon: Icons.lock_outline_rounded,
            action: FilledButton(
              key: const Key('lyrics_editor_sign_in_button'),
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryViolet,
                foregroundColor: _onPrimary,
              ),
              child: const Text('Sign In'),
            ),
          ),
        ),
      );
    }

    if (resolvedTrackId == null || resolvedTrackId.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: 'No Track Selected',
            subtitle:
                'Open the Lyrics Editor from a track with generated or saved lyrics.',
            icon: Icons.edit_off_rounded,
            action: FilledButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Back'),
            ),
          ),
        ),
      );
    }

    if (lyricsProvider.isLoading && source == null) {
      return const Center(
        key: Key('lyrics_editor_loading'),
        child: CircularProgressIndicator(color: _primaryViolet),
      );
    }

    if (lyricsProvider.errorMessage != null && source == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: 'Unable to Load Lyrics',
            subtitle: lyricsProvider.errorMessage!,
            icon: Icons.cloud_off_rounded,
            action: FilledButton.icon(
              key: const Key('lyrics_editor_retry_button'),
              onPressed: () =>
                  lyricsProvider.loadLyrics(resolvedTrackId, force: true),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ),
        ),
      );
    }

    // SRS §6.3 line 473: Editor opens only after a generation result exists or
    // an existing saved lyric version is selected.
    if (source == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppEmptyState(
            title: 'No Lyrics to Edit',
            subtitle:
                'Generate or load lyrics for this track before opening the personal lyrics editor.',
            icon: Icons.lyrics_outlined,
            action: Wrap(
              spacing: 10,
              children: [
                FilledButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Back'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      lyricsProvider.loadLyrics(resolvedTrackId, force: true),
                  child: const Text('Refresh'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final showRomanFields =
        source.hasRomanTransliteration ||
        source.language == MusicLanguage.urdu ||
        source.language == MusicLanguage.hindi ||
        source.language == MusicLanguage.punjabi;
    final canStamp = playerProvider != null && matchingTrack != null;

    return Column(
      children: [
        LyricsEditToolbar(
          canUndo: _undoStack.isNotEmpty,
          canRedo: _redoStack.isNotEmpty,
          canStamp: canStamp,
          isSaving: lyricsProvider.isMutatingVersion,
          hasUnsavedChanges: _hasUnsavedChanges,
          onUndo: _undo,
          onRedo: _redo,
          onAddLine: _addNewLine,
          onStampTimestamp: canStamp
              ? () => _stampLiveTimestamp(playerProvider)
              : null,
          onSave: () =>
              _saveDraft(lyricsProvider: lyricsProvider, source: source),
        ),
        if (canStamp) _buildLivePlaybackBar(playerProvider),
        Expanded(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
              children: [
                _buildProtectedNoticeCard(source),
                if (_validationBanner != null) ...[
                  const SizedBox(height: 10),
                  _buildErrorBanner(_validationBanner!),
                ],
                const SizedBox(height: 12),
                _buildVersionMetadataCard(source),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'LYRIC LINES (${_workingLines.length})',
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                    const Text(
                      'Tap line to select for timestamping',
                      style: TextStyle(color: _outline, fontSize: 11),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < _workingLines.length; i++)
                  _buildEditableLineCard(
                    index: i,
                    line: _workingLines[i],
                    selected: i == _selectedLineIndex,
                    showRomanField: showRomanFields,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLivePlaybackBar(PlayerProvider playerProvider) {
    final playback = playerProvider.state;
    final isPlaying = playback.status.isActive;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: _bgLowest.withValues(alpha: 0.72),
      child: Row(
        children: [
          IconButton(
            key: const Key('lyrics_editor_play_pause'),
            visualDensity: VisualDensity.compact,
            onPressed: () => playerProvider.togglePlayPause(),
            icon: Icon(
              isPlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded,
              color: _primaryViolet,
              size: 28,
            ),
          ),
          const SizedBox(width: 6),
          ValueListenableBuilder<Duration>(
            valueListenable: playerProvider.positionListenable,
            builder: (context, pos, _) => Text(
              'Live Position: ${DurationUtils.formatTrackDuration(pos)} / ${DurationUtils.formatTrackDuration(playback.duration)}',
              style: const TextStyle(
                color: _textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProtectedNoticeCard(LyricsModel source) {
    return Container(
      key: const Key('lyrics_editor_private_notice'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _primaryViolet.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.shield_outlined,
            size: 18,
            color: _primaryViolet,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              source.hasPersonalVersion
                  ? 'Editing your private personal copy. Original track lyrics remain preserved and recoverable.'
                  : 'Original lyrics are protected. Your edits will be saved privately as a new personal version.',
              style: const TextStyle(
                color: _textSecondary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVersionMetadataCard(LyricsModel source) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('lyrics_editor_version_name_field'),
            controller: _versionNameController,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Personal Version Name',
              hintText: 'e.g. Roman Singalong Fix',
              counterText: '',
            ),
            onChanged: (_) {
              if (!_hasUnsavedChanges) {
                setState(() => _hasUnsavedChanges = true);
              }
            },
            validator: (value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.length < 2) {
                return 'Version name must be at least 2 characters.';
              }
              return null;
            },
          ),
          if (source.hasPersonalVersion) ...[
            const SizedBox(height: 12),
            SegmentedButton<_SaveAction>(
              key: const Key('lyrics_editor_save_mode_selector'),
              segments: const <ButtonSegment<_SaveAction>>[
                ButtonSegment<_SaveAction>(
                  value: _SaveAction.updateExisting,
                  label: Text('Update Current'),
                  icon: Icon(Icons.save_outlined, size: 15),
                ),
                ButtonSegment<_SaveAction>(
                  value: _SaveAction.newVersion,
                  label: Text('Save as New'),
                  icon: Icon(Icons.library_add_outlined, size: 15),
                ),
              ],
              selected: <_SaveAction>{_saveAction},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  setState(() => _saveAction = selection.first);
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEditableLineCard({
    required int index,
    required LyricsLineModel line,
    required bool selected,
    required bool showRomanField,
  }) {
    final startLabel = DurationUtils.formatTrackDuration(line.startDuration);
    final endLabel = line.endTimeMs > 0
        ? DurationUtils.formatTrackDuration(line.endDuration)
        : '--:--';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: () => setState(() => _selectedLineIndex = index),
        child: Container(
          key: Key('lyrics_editor_line_card_$index'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? _surfaceHigh : _surfaceLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? _primaryViolet.withValues(alpha: 0.70)
                  : const Color(0xFF28283F),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    '#${(index + 1).toString().padLeft(2, '0')}',
                    style: TextStyle(
                      color: selected ? _primaryViolet : _outline,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    key: Key('lyrics_editor_timestamp_chip_$index'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _openTimestampEditor(index),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _surfaceVariant,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 12,
                            color: _secondaryBlue,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$startLabel → $endLabel',
                            style: const TextStyle(
                              color: _textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFeatures: <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (line.timingStale) ...[
                    const SizedBox(width: 8),
                    Container(
                      key: Key('lyrics_editor_stale_badge_$index'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _warningAmber.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Timing stale',
                        style: TextStyle(
                          color: _warningAmber,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  IconButton(
                    key: Key('lyrics_editor_duplicate_line_$index'),
                    tooltip: 'Duplicate line',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _duplicateLine(index),
                    icon: const Icon(
                      Icons.copy_all_rounded,
                      size: 18,
                      color: _textSecondary,
                    ),
                  ),
                  IconButton(
                    key: Key('lyrics_editor_delete_line_$index'),
                    tooltip: 'Delete line',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _removeLine(index),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: Color(0xFFFFB4AB),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: ValueKey<String>('line_text_${index}_$_editRevision'),
                initialValue: line.text,
                maxLines: null,
                style: const TextStyle(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Lyric line text',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                ),
                onTap: () => setState(() => _selectedLineIndex = index),
                onChanged: (value) => _updateLineText(index, value),
              ),
              if (showRomanField) ...[
                const SizedBox(height: 8),
                TextFormField(
                  key: ValueKey<String>('line_roman_${index}_$_editRevision'),
                  initialValue: line.romanText ?? '',
                  maxLines: null,
                  style: const TextStyle(color: _secondaryBlue, fontSize: 13),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Roman Transliteration (Optional)',
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  onTap: () => setState(() => _selectedLineIndex = index),
                  onChanged: (value) => _updateLineRoman(index, value),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      key: const Key('lyrics_editor_error_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF331D24),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFFB4AB).withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: Color(0xFFFFB4AB),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: _textPrimary, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  void _showSnack(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  static T? _watchOptional<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: true);
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _TimestampDialog extends StatefulWidget {
  const _TimestampDialog({
    required this.lineNumber,
    required this.initialStartMs,
    required this.initialEndMs,
  });

  final int lineNumber;
  final int initialStartMs;
  final int initialEndMs;

  @override
  State<_TimestampDialog> createState() => _TimestampDialogState();
}

class _TimestampDialogState extends State<_TimestampDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _startController;
  late final TextEditingController _endController;

  @override
  void initState() {
    super.initState();
    _startController = TextEditingController(
      text: (widget.initialStartMs / 1000).toStringAsFixed(1),
    );
    _endController = TextEditingController(
      text: widget.initialEndMs > 0
          ? (widget.initialEndMs / 1000).toStringAsFixed(1)
          : '',
    );
  }

  @override
  void dispose() {
    _startController.dispose();
    _endController.dispose();
    super.dispose();
  }

  int? _parseSecondsToMs(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 0;
    if (trimmed.contains(':')) {
      final parts = trimmed.split(':');
      if (parts.length != 2) return null;
      final mins = int.tryParse(parts[0]);
      final secs = double.tryParse(parts[1]);
      if (mins == null || secs == null || mins < 0 || secs < 0) return null;
      return ((mins * 60 + secs) * 1000).round();
    }
    final secs = double.tryParse(trimmed);
    if (secs == null || secs < 0) return null;
    return (secs * 1000).round();
  }

  void _apply() {
    if (!_formKey.currentState!.validate()) return;
    final startMs = _parseSecondsToMs(_startController.text) ?? 0;
    final endMs = _parseSecondsToMs(_endController.text) ?? 0;
    Navigator.of(context).pop((startMs: startMs, endMs: endMs));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _LyricsEditorScreenState._surfaceContainer,
      title: Text(
        'Line #${widget.lineNumber} Timestamps',
        style: const TextStyle(color: _LyricsEditorScreenState._textPrimary),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('lyrics_timestamp_start_field'),
                controller: _startController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Start time (seconds or MM:SS)',
                  hintText: 'e.g. 12.5 or 00:12',
                ),
                validator: (value) {
                  if (_parseSecondsToMs(value ?? '') == null) {
                    return 'Enter a valid non-negative time.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('lyrics_timestamp_end_field'),
                controller: _endController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'End time (optional, seconds or MM:SS)',
                  hintText: 'Leave blank for auto',
                ),
                validator: (value) {
                  final parsedEnd = _parseSecondsToMs(value ?? '');
                  if (parsedEnd == null) {
                    return 'Enter a valid non-negative time.';
                  }
                  final parsedStart =
                      _parseSecondsToMs(_startController.text) ?? 0;
                  if (parsedEnd > 0 && parsedEnd < parsedStart) {
                    return 'End time must be >= start time.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('lyrics_timestamp_apply_button'),
          onPressed: _apply,
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

