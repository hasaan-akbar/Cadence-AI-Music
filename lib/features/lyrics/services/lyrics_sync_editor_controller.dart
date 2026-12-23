import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../shared/enums/music_language.dart';
import '../models/lyrics_line_model.dart';
import '../models/lyrics_model.dart';
import '../models/user_lyrics_model.dart';
import '../providers/lyrics_provider.dart';
import 'lyrics_sync_draft_service.dart';
import 'lyrics_sync_service.dart';

/// Autosave and recovery lifecycle state for Phase 6 Stage 4.
enum LyricsSyncDraftStatus {
  idle,
  unsavedChanges,
  savingDraft,
  draftSaved,
  recoveryAvailable,
  saveFailed,
}

/// Immutable editing controller for Phase 6 Stage 3 manual lyrics timing
/// adjustment & synchronization preview.
///
/// Keeps all timing-edit logic separate from UI widgets, never mutates source
/// [LyricsModel] or [UserLyricsModel] instances in place, delegates active-line
/// preview calculations directly to Stage 1 [LyricsSyncService], and enforces
/// Phase 5 Stage 6 ownership & copyright persistence rules.
class LyricsSyncEditorController extends ChangeNotifier {
  LyricsSyncEditorController({
    required this.title,
    this.artist = '',
    this.sourceTrackId,
    UserLyricsModel? userLyrics,
    LyricsModel? trackLyrics,
    LyricsSyncService? syncService,
    LyricsSyncDraftService? draftService,
    Duration autosaveDebounce = const Duration(milliseconds: 800),
    int initialStepMs = 100,
  }) : _syncService = syncService ?? const LyricsSyncService(),
       _draftService = draftService ?? LyricsSyncDraftService(),
       _autosaveDebounce = autosaveDebounce,
       _userLyrics = userLyrics,
       _trackLyrics = trackLyrics,
       _stepMs = initialStepMs > 0 ? initialStepMs : 100 {
    _originalLines = List<LyricsLineModel>.unmodifiable(
      _extractInitialLines(userLyrics: userLyrics, trackLyrics: trackLyrics),
    );
    _editedLines = List<LyricsLineModel>.from(_originalLines);
    _rebuildIndexAndWarnings();
    if (_editedLines.isNotEmpty) {
      _selectedIndex = 0;
    }
  }

  static const int maxUndoHistory = 30;
  static const Set<String> _persistableSources = <String>{
    'user_created',
    'ai_generated',
    'user_edited',
  };

  final String title;
  final String artist;
  final String? sourceTrackId;
  final LyricsSyncService _syncService;
  final LyricsSyncDraftService _draftService;
  final Duration _autosaveDebounce;

  UserLyricsModel? _userLyrics;
  final LyricsModel? _trackLyrics;

  late List<LyricsLineModel> _originalLines;
  late List<LyricsLineModel> _editedLines;
  LyricsTimingIndex _timingIndex = LyricsTimingIndex.empty();
  final List<List<LyricsLineModel>> _undoStack = <List<LyricsLineModel>>[];
  Timer? _autosaveTimer;
  LyricsSyncDraft? _pendingRecoveryDraft;
  LyricsSyncDraftStatus _draftStatus = LyricsSyncDraftStatus.idle;
  DateTime? _lastDraftSavedAt;

  int? _selectedIndex;
  final Set<int> _batchSelectedIndices = <int>{};
  int _stepMs;
  bool _isBatchMode = false;
  bool _isSaving = false;
  bool _versionConflict = false;
  String? _statusMessage;
  String? _errorMessage;
  String? _orderingWarning;
  bool _isDisposed = false;

  UserLyricsModel? get userLyrics => _userLyrics;
  LyricsModel? get trackLyrics => _trackLyrics;
  List<LyricsLineModel> get originalLines => _originalLines;
  List<LyricsLineModel> get editedLines => List.unmodifiable(_editedLines);
  LyricsTimingIndex get timingIndex => _timingIndex;
  int? get selectedIndex => _selectedIndex;
  Set<int> get batchSelectedIndices => Set.unmodifiable(_batchSelectedIndices);
  int get stepMs => _stepMs;
  bool get isBatchMode => _isBatchMode;
  bool get isSaving => _isSaving;
  bool get versionConflict => _versionConflict;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  String? get orderingWarning => _orderingWarning;
  bool get canUndo => _undoStack.isNotEmpty;
  LyricsSyncDraftStatus get draftStatus => _draftStatus;
  LyricsSyncDraft? get pendingRecoveryDraft => _pendingRecoveryDraft;
  bool get hasRecoverableDraft => _pendingRecoveryDraft != null;
  DateTime? get lastDraftSavedAt => _lastDraftSavedAt;

  String get draftKey => LyricsSyncDraftService.buildDraftKey(
    lyricsId: _userLyrics?.id,
    trackId: sourceTrackId ?? _trackLyrics?.trackId,
  );

  MusicLanguage get language {
    if (_userLyrics != null) {
      return MusicLanguage.fromCode(_userLyrics!.languageCode);
    }
    return _trackLyrics?.language ?? MusicLanguage.english;
  }

  bool get isRtl {
    if (_userLyrics != null) return _userLyrics!.isRtl;
    final code = _trackLyrics?.language.code;
    return code == 'ur' || code == 'ar';
  }

  /// True ONLY for eligible user-owned personal or AI-generated lyrics stored
  /// through Phase 5 Stage 6. Strictly false for third-party provider lyrics
  /// (LRCLIB, Musixmatch, etc.) to uphold copyright and licensing rules.
  bool get canPersist {
    final doc = _userLyrics;
    if (doc == null || doc.id.trim().isEmpty) return false;
    return _persistableSources.contains(doc.lyricsSource.trim().toLowerCase());
  }

  String? get persistenceRestrictionReason {
    if (canPersist) return null;
    if (_userLyrics == null) {
      return 'Preview-only mode: third-party or track catalog lyrics cannot be saved to your personal library due to provider copyright and licensing restrictions.';
    }
    return 'Saving is disabled for lyrics source "${_userLyrics!.lyricsSource}" due to licensing restrictions.';
  }

  bool get hasUnsavedChanges {
    if (_editedLines.length != _originalLines.length) return true;
    for (var i = 0; i < _editedLines.length; i++) {
      if (_editedLines[i].startTimeMs != _originalLines[i].startTimeMs ||
          _editedLines[i].endTimeMs != _originalLines[i].endTimeMs) {
        return true;
      }
    }
    return false;
  }

  bool isLineModified(int index) {
    if (index < 0 ||
        index >= _editedLines.length ||
        index >= _originalLines.length) {
      return false;
    }
    return _editedLines[index].startTimeMs !=
            _originalLines[index].startTimeMs ||
        _editedLines[index].endTimeMs != _originalLines[index].endTimeMs;
  }

  /// Evaluates live synchronization preview at [position] using Stage 1's
  /// `O(log n)` binary-search engine against the edited timing index.
  LyricsSyncSnapshot evaluatePreview(
    Duration position, {
    bool isPaused = false,
    bool isCompleted = false,
  }) {
    return _syncService.evaluate(
      index: _timingIndex,
      position: position,
      isSynchronized: _timingIndex.hasValidTimestamps,
      isPaused: isPaused,
      isCompleted: isCompleted,
    );
  }

  /// Guards against applying edits when the player switches to a different track.
  bool matchesActiveTrack(String? activeTrackId) {
    if (sourceTrackId == null || sourceTrackId!.trim().isEmpty) return true;
    if (activeTrackId == null || activeTrackId.trim().isEmpty) return true;
    return sourceTrackId!.trim() == activeTrackId.trim();
  }

  void selectLine(int index) {
    if (index < 0 || index >= _editedLines.length) return;
    _selectedIndex = index;
    _errorMessage = null;
    _safeNotify();
  }

  void setStepMs(int nextStepMs) {
    if (nextStepMs <= 0 || nextStepMs == _stepMs) return;
    _stepMs = nextStepMs;
    _safeNotify();
  }

  void setBatchMode(bool enabled) {
    if (_isBatchMode == enabled) return;
    _isBatchMode = enabled;
    if (!enabled) {
      _batchSelectedIndices.clear();
    }
    _safeNotify();
  }

  void toggleBatchLine(int index) {
    if (index < 0 || index >= _editedLines.length) return;
    if (_batchSelectedIndices.contains(index)) {
      _batchSelectedIndices.remove(index);
    } else {
      _batchSelectedIndices.add(index);
    }
    _safeNotify();
  }

  void selectAllTimedLines() {
    _batchSelectedIndices.clear();
    for (var i = 0; i < _editedLines.length; i++) {
      if (_editedLines[i].hasTimestamp) {
        _batchSelectedIndices.add(i);
      }
    }
    _isBatchMode = true;
    _safeNotify();
  }

  void clearBatchSelection() {
    _batchSelectedIndices.clear();
    _safeNotify();
  }

  /// Adjusts the currently selected line's start time by [deltaMs] (clamped at
  /// `>= 0` to prevent negative timestamps). Preserves original text & order.
  void adjustSelectedLine(int deltaMs) {
    final idx = _selectedIndex;
    if (idx == null || idx < 0 || idx >= _editedLines.length) return;
    if (deltaMs == 0) return;

    final current = _editedLines[idx];
    final nextStart = (current.startTimeMs + deltaMs).clamp(0, 86400000);
    if (nextStart == current.startTimeMs && current.startTimeMs == 0) {
      _errorMessage = 'Timestamp cannot be negative (clamped at 00:00).';
      _safeNotify();
      return;
    }

    _pushUndoSnapshot();
    final actualDelta = nextStart - current.startTimeMs;
    final nextEnd = current.endTimeMs > current.startTimeMs
        ? (current.endTimeMs + actualDelta).clamp(nextStart, 86400000)
        : 0;

    _editedLines[idx] = current.copyWith(
      startTimeMs: nextStart,
      endTimeMs: nextEnd,
      timingStale: false,
    );
    _errorMessage = null;
    _statusMessage = null;
    _rebuildIndexAndWarnings();
    _scheduleDraftAutosave();
    _safeNotify();
  }

  /// Assigns the actual current audio playback [position] to the selected line.
  void syncSelectedToPosition(
    Duration position, {
    String? activePlaybackTrackId,
  }) {
    if (!matchesActiveTrack(activePlaybackTrackId)) {
      _errorMessage =
          'Playback switched to a different track. Return to this song before syncing timing.';
      _safeNotify();
      return;
    }
    final idx = _selectedIndex;
    if (idx == null || idx < 0 || idx >= _editedLines.length) return;

    final targetMs = position.isNegative ? 0 : position.inMilliseconds;
    final current = _editedLines[idx];
    _pushUndoSnapshot();

    final span = current.endTimeMs > current.startTimeMs
        ? (current.endTimeMs - current.startTimeMs)
        : 0;
    _editedLines[idx] = current.copyWith(
      startTimeMs: targetMs,
      endTimeMs: span > 0 ? targetMs + span : 0,
      timingStale: false,
    );
    _errorMessage = null;
    _statusMessage = null;
    _rebuildIndexAndWarnings();
    _scheduleDraftAutosave();
    _safeNotify();
  }

  /// Applies [deltaMs] to all batch-selected lines (or all eligible timed lines
  /// when [allTimedLines] is `true`), preserving relative timing, clamping at
  /// `>= 0`, and leaving unselected lines untouched.
  void applyBatchOffset(int deltaMs, {bool allTimedLines = false}) {
    if (deltaMs == 0) return;

    final targets = allTimedLines
        ? <int>{
            for (var i = 0; i < _editedLines.length; i++)
              if (_editedLines[i].hasTimestamp) i,
          }
        : Set<int>.from(_batchSelectedIndices);

    if (targets.isEmpty) {
      _errorMessage = 'Select at least one lyric line to apply a batch offset.';
      _safeNotify();
      return;
    }

    // Preserve relative spacing when shifting negative: clamp the effective
    // negative shift so the earliest selected line never drops below 0ms.
    var effectiveDelta = deltaMs;
    if (deltaMs < 0) {
      var minStart = 86400000;
      for (final idx in targets) {
        if (idx >= 0 && idx < _editedLines.length) {
          final s = _editedLines[idx].startTimeMs;
          if (s < minStart) minStart = s;
        }
      }
      if (minStart + deltaMs < 0) {
        effectiveDelta = -minStart;
      }
    }

    if (effectiveDelta == 0) {
      _errorMessage =
          'Batch shift clamped at 00:00 to prevent negative timestamps.';
      _safeNotify();
      return;
    }

    _pushUndoSnapshot();
    for (final idx in targets) {
      if (idx < 0 || idx >= _editedLines.length) continue;
      final line = _editedLines[idx];
      final nextStart = (line.startTimeMs + effectiveDelta).clamp(0, 86400000);
      final nextEnd = line.endTimeMs > line.startTimeMs
          ? (line.endTimeMs + effectiveDelta).clamp(nextStart, 86400000)
          : 0;
      _editedLines[idx] = line.copyWith(
        startTimeMs: nextStart,
        endTimeMs: nextEnd,
        timingStale: false,
      );
    }

    _errorMessage = null;
    _statusMessage = null;
    _rebuildIndexAndWarnings();
    _scheduleDraftAutosave();
    _safeNotify();
  }

  /// Undoes the most recent individual or batch adjustment.
  void undo() {
    if (_undoStack.isEmpty) return;
    _editedLines = _undoStack.removeLast();
    _errorMessage = null;
    _statusMessage = null;
    _rebuildIndexAndWarnings();
    _scheduleDraftAutosave();
    _safeNotify();
  }

  /// Resets the currently selected line back to its original timestamp.
  void resetSelectedLine() {
    final idx = _selectedIndex;
    if (idx == null ||
        idx < 0 ||
        idx >= _editedLines.length ||
        idx >= _originalLines.length) {
      return;
    }
    if (!isLineModified(idx)) return;
    _pushUndoSnapshot();
    _editedLines[idx] = _originalLines[idx];
    _errorMessage = null;
    _statusMessage = null;
    _rebuildIndexAndWarnings();
    _scheduleDraftAutosave();
    _safeNotify();
  }

  /// Resets all edited lines back to the initial original timestamps.
  void resetAll() {
    if (!hasUnsavedChanges) return;
    _pushUndoSnapshot();
    _editedLines = List<LyricsLineModel>.from(_originalLines);
    _errorMessage = null;
    _statusMessage = null;
    _rebuildIndexAndWarnings();
    _scheduleDraftAutosave();
    _safeNotify();
  }

  // ---------------------------------------------------------------------------
  // Stage 4: Local Draft Autosave & Recovery
  // ---------------------------------------------------------------------------

  /// Checks local storage for a valid unsaved draft belonging to this exact
  /// lyrics document/track/user. Never silently overwrites existing lyrics.
  Future<bool> checkForRecoverableDraft() async {
    final key = draftKey;
    if (key.isEmpty || _originalLines.isEmpty) return false;
    final recovered = await _draftService.recoverDraft(
      draftKey: key,
      expectedTrackId: sourceTrackId ?? _trackLyrics?.trackId,
      expectedLyricsId: _userLyrics?.id,
      expectedUserId: _userLyrics?.userId,
      expectedLineCount: _originalLines.length,
    );
    if (_isDisposed) return false;
    if (recovered == null) {
      _pendingRecoveryDraft = null;
      return false;
    }
    _pendingRecoveryDraft = recovered;
    _draftStatus = LyricsSyncDraftStatus.recoveryAvailable;
    _safeNotify();
    return true;
  }

  /// Restores the pending recovered draft into the editor, preserving original
  /// text, line ordering, Urdu/Roman Urdu fields, and valid start/end timestamps.
  void restoreRecoveredDraft() {
    final draft = _pendingRecoveryDraft;
    if (draft == null) return;
    if (draft.lines.length != _originalLines.length) {
      _pendingRecoveryDraft = null;
      _draftStatus = LyricsSyncDraftStatus.idle;
      _safeNotify();
      return;
    }

    _pushUndoSnapshot();
    final restored = <LyricsLineModel>[];
    for (var i = 0; i < _originalLines.length; i++) {
      final orig = _originalLines[i];
      final dLine = draft.lines[i];
      final safeStart = dLine.modifiedStartTimeMs < 0
          ? orig.startTimeMs
          : dLine.modifiedStartTimeMs;
      final rawEnd = dLine.modifiedEndTimeMs ?? 0;
      final safeEnd = rawEnd > safeStart ? rawEnd : 0;
      restored.add(
        orig.copyWith(
          startTimeMs: safeStart,
          endTimeMs: safeEnd,
          romanText: dLine.transliteratedText ?? orig.romanText,
          timingStale: false,
        ),
      );
    }

    _editedLines = restored;
    _pendingRecoveryDraft = null;
    _draftStatus = LyricsSyncDraftStatus.draftSaved;
    _lastDraftSavedAt = draft.modifiedAt;
    _statusMessage = 'Recovered unsaved timing draft.';
    _errorMessage = null;
    _rebuildIndexAndWarnings();
    _safeNotify();
  }

  /// Discards the pending recovered draft and deletes it from local storage.
  Future<void> discardRecoveredDraft() async {
    _pendingRecoveryDraft = null;
    _draftStatus = hasUnsavedChanges
        ? LyricsSyncDraftStatus.unsavedChanges
        : LyricsSyncDraftStatus.idle;
    if (draftKey.isNotEmpty) {
      await _draftService.deleteDraft(draftKey);
    }
    _safeNotify();
  }

  /// Immediately persists the current unsaved timing modifications as a local
  /// draft (called after debounce or via explicit Retry).
  Future<bool> persistDraftNow() async {
    _autosaveTimer?.cancel();
    _autosaveTimer = null;

    final key = draftKey;
    if (key.isEmpty || !hasUnsavedChanges) {
      if (key.isNotEmpty && !hasUnsavedChanges) {
        await _draftService.deleteDraft(key);
      }
      if (!_isDisposed && !hasUnsavedChanges) {
        _draftStatus = LyricsSyncDraftStatus.idle;
        _safeNotify();
      }
      return false;
    }

    _draftStatus = LyricsSyncDraftStatus.savingDraft;
    _safeNotify();

    final draftLines = List<LyricsSyncDraftLine>.generate(
      _editedLines.length,
      (i) {
        final orig = _originalLines[i];
        final mod = _editedLines[i];
        return LyricsSyncDraftLine(
          lineIndex: i,
          originalStartTimeMs: orig.startTimeMs,
          originalEndTimeMs:
              orig.endTimeMs > orig.startTimeMs ? orig.endTimeMs : null,
          modifiedStartTimeMs: mod.startTimeMs,
          modifiedEndTimeMs:
              mod.endTimeMs > mod.startTimeMs ? mod.endTimeMs : null,
          text: orig.text,
          transliteratedText: mod.romanText ?? orig.romanText,
        );
      },
      growable: false,
    );

    final draft = LyricsSyncDraft(
      draftKey: key,
      trackId: sourceTrackId ?? _trackLyrics?.trackId,
      lyricsId: _userLyrics?.id,
      userId: _userLyrics?.userId,
      lyricsSource: _userLyrics?.lyricsSource ?? 'external_provider',
      originalVersion: _userLyrics?.version ?? 1,
      languageCode: _userLyrics?.languageCode ?? language.code,
      script: _userLyrics?.script ?? (isRtl ? 'Urdu' : 'Latin'),
      textDirection: isRtl ? 'rtl' : 'ltr',
      romanization: _userLyrics?.romanization,
      lines: draftLines,
      modifiedAt: DateTime.now().toUtc(),
    );

    final ok = await _draftService.saveDraft(draft);
    if (_isDisposed) return ok;

    if (ok) {
      _lastDraftSavedAt = draft.modifiedAt;
      _draftStatus = LyricsSyncDraftStatus.draftSaved;
    } else {
      _draftStatus = LyricsSyncDraftStatus.saveFailed;
    }
    _safeNotify();
    return ok;
  }

  void _scheduleDraftAutosave() {
    _autosaveTimer?.cancel();
    _autosaveTimer = null;

    if (!hasUnsavedChanges) {
      _draftStatus = LyricsSyncDraftStatus.idle;
      if (draftKey.isNotEmpty) {
        unawaited(_draftService.deleteDraft(draftKey));
      }
      return;
    }

    _draftStatus = LyricsSyncDraftStatus.unsavedChanges;
    if (draftKey.isEmpty) return;
    _autosaveTimer = Timer(_autosaveDebounce, () {
      if (!_isDisposed) {
        unawaited(persistDraftNow());
      }
    });
  }

  /// Builds a validated Stage 6 [UserLyricsDraft] preserving original lyrics
  /// text, Urdu/Roman Urdu separation, metadata, and optimistic version.
  UserLyricsDraft? buildUpdatedUserLyricsDraft() {
    final doc = _userLyrics;
    if (doc == null || !canPersist) return null;

    final updatedSynced = <UserLyricsSyncedLineModel>[];
    for (var i = 0; i < _editedLines.length; i++) {
      final line = _editedLines[i];
      if (!line.hasTimestamp && i > 0) continue;
      final existingRoman = i < doc.syncedLines.length
          ? doc.syncedLines[i].transliteratedText
          : line.romanText;
      updatedSynced.add(
        UserLyricsSyncedLineModel(
          lineIndex: i,
          text: line.text,
          startTimeMs: line.startTimeMs,
          endTimeMs: line.endTimeMs > line.startTimeMs ? line.endTimeMs : null,
          transliteratedText: existingRoman,
        ),
      );
    }

    return UserLyricsDraft(
      title: doc.title,
      artist: doc.artist,
      album: doc.album,
      lyricsText: doc.lyricsText,
      originalLyricsText: doc.originalLyricsText,
      transliteratedLyricsText: doc.transliteratedLyricsText,
      languageCode: doc.languageCode,
      nativeLanguageName: doc.nativeLanguageName,
      script: doc.script,
      textDirection: doc.textDirection,
      romanization: doc.romanization,
      lyricsSource: doc.lyricsSource,
      isFavorite: doc.isFavorite,
      tags: doc.tags,
      syncedLines: updatedSynced,
      version: doc.version,
    );
  }

  /// Saves timing edits through the existing Phase 5 Stage 6 authenticated API
  /// (`LyricsProvider.updateUserLyrics`) with optimistic concurrency handling.
  Future<UserLyricsModel?> saveChanges(LyricsProvider lyricsProvider) async {
    if (_isSaving) return null;
    if (!canPersist) {
      _errorMessage = persistenceRestrictionReason;
      _safeNotify();
      return null;
    }

    final draft = buildUpdatedUserLyricsDraft();
    if (draft == null) return null;

    _isSaving = true;
    _errorMessage = null;
    _statusMessage = null;
    _versionConflict = false;
    _safeNotify();

    try {
      final updated = await lyricsProvider.updateUserLyrics(
        lyricsId: _userLyrics!.id,
        draft: draft,
      );
      if (updated != null) {
        _autosaveTimer?.cancel();
        _autosaveTimer = null;
        _userLyrics = updated;
        _originalLines = List<LyricsLineModel>.unmodifiable(
          List<LyricsLineModel>.from(_editedLines),
        );
        _undoStack.clear();
        _pendingRecoveryDraft = null;
        _draftStatus = LyricsSyncDraftStatus.idle;
        if (draftKey.isNotEmpty) {
          await _draftService.deleteDraft(draftKey);
        }
        _statusMessage = 'Timing adjustments saved (v${updated.version}).';
        lyricsProvider.attachUserLyricsForSync(updated);
        return updated;
      }

      // Preserve local draft on backend failure or HTTP 409 conflict so user
      // changes are never lost.
      if (hasUnsavedChanges && draftKey.isNotEmpty) {
        await persistDraftNow();
      }
      _draftStatus = LyricsSyncDraftStatus.saveFailed;

      if (lyricsProvider.versionConflictDetected) {
        _versionConflict = true;
        _errorMessage =
            'A newer version of these lyrics exists on the server. Reload the latest version — your local unsaved timing changes will need to be discarded or reapplied.';
      } else {
        _errorMessage =
            lyricsProvider.userLyricsActionError ??
            'Could not save timing changes right now. Your draft is preserved locally — tap Retry to save again.';
      }
      return null;
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  /// Reloads the latest persisted document after an optimistic concurrency
  /// conflict (`HTTP 409`).
  Future<bool> reloadLatestFromServer(LyricsProvider lyricsProvider) async {
    final doc = _userLyrics;
    if (doc == null) return false;
    final latest = await lyricsProvider.fetchSavedLyricsById(doc.id);
    if (latest == null) {
      _errorMessage =
          lyricsProvider.userLyricsActionError ??
          'Unable to reload the latest version.';
      _safeNotify();
      return false;
    }
    _autosaveTimer?.cancel();
    _autosaveTimer = null;
    _userLyrics = latest;
    _originalLines = List<LyricsLineModel>.unmodifiable(
      _extractInitialLines(userLyrics: latest, trackLyrics: null),
    );
    _editedLines = List<LyricsLineModel>.from(_originalLines);
    _undoStack.clear();
    _pendingRecoveryDraft = null;
    _versionConflict = false;
    _draftStatus = LyricsSyncDraftStatus.idle;
    if (draftKey.isNotEmpty) {
      await _draftService.deleteDraft(draftKey);
    }
    _errorMessage = null;
    _statusMessage = 'Reloaded latest version (v${latest.version}).';
    _rebuildIndexAndWarnings();
    _safeNotify();
    return true;
  }

  void _pushUndoSnapshot() {
    _undoStack.add(List<LyricsLineModel>.from(_editedLines));
    if (_undoStack.length > maxUndoHistory) {
      _undoStack.removeAt(0);
    }
  }

  void _rebuildIndexAndWarnings() {
    _timingIndex = _syncService.buildIndex(_editedLines);
    _orderingWarning = _detectUnusualOrdering(_editedLines);
  }

  String? _detectUnusualOrdering(List<LyricsLineModel> lines) {
    int? prevTimedMs;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (!line.hasTimestamp && i > 0) continue;
      if (prevTimedMs != null && line.startTimeMs < prevTimedMs) {
        return 'Line ${i + 1} has an earlier timestamp than a preceding line. '
            'Original line order is preserved; synchronization uses chronological timestamps.';
      }
      prevTimedMs = line.startTimeMs;
    }
    return null;
  }

  List<LyricsLineModel> _extractInitialLines({
    required UserLyricsModel? userLyrics,
    required LyricsModel? trackLyrics,
  }) {
    if (userLyrics != null) {
      if (userLyrics.syncedLines.isNotEmpty) {
        return userLyrics.syncedLines
            .map(
              (line) => LyricsLineModel(
                startTimeMs: line.startTimeMs,
                endTimeMs: line.endTimeMs ?? 0,
                text: line.text,
                romanText: line.transliteratedText,
              ),
            )
            .toList(growable: false);
      }
      final parsed = _syncService.parseLrc(userLyrics.lyricsText);
      if (parsed.lines.isNotEmpty) {
        return parsed.lines;
      }
      return userLyrics.lyricsText
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .map((text) => LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: text))
          .toList(growable: false);
    }
    if (trackLyrics != null) {
      return List<LyricsLineModel>.from(trackLyrics.lines);
    }
    return const <LyricsLineModel>[];
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _autosaveTimer?.cancel();
    _autosaveTimer = null;
    super.dispose();
  }
}
