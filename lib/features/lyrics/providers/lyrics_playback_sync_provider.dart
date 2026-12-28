import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../shared/enums/playback_status.dart';
import '../models/lyrics_model.dart';
import '../models/user_lyrics_model.dart';
import '../services/lyrics_sync_service.dart';

/// Focused provider managing Phase 6 real-time lyrics synchronization state,
/// `O(log n)` [LyricsTimingIndex] lookups, and audio playback stream bindings.
class LyricsPlaybackSyncProvider extends ChangeNotifier {
  LyricsPlaybackSyncProvider({LyricsSyncService? syncService})
    : _syncService = syncService ?? const LyricsSyncService();

  final LyricsSyncService _syncService;

  LyricsModel? _attachedLyrics;
  bool _syncingUserLyrics = false;
  LyricsTimingIndex _timingIndex = LyricsTimingIndex.empty();
  LyricsSyncSnapshot _syncSnapshot = const LyricsSyncSnapshot();
  PlaybackStatus _playbackStatus = PlaybackStatus.idle;
  int _activeLineIndex = -1;
  double _activeLineProgress = 0.0;

  StreamSubscription<Duration>? _positionStreamSub;
  StreamSubscription<PlaybackStatus>? _statusStreamSub;
  StreamSubscription<void>? _completedStreamSub;

  int get activeLineIndex => _activeLineIndex;
  double get activeLineProgress => _activeLineProgress;
  Duration get currentPlaybackPosition => _syncSnapshot.position;
  int get nextLineIndex => _syncSnapshot.nextLineIndex;
  bool get hasValidTimestamps => _timingIndex.hasValidTimestamps;
  LyricsSyncStatus get syncStatus => _syncSnapshot.status;
  LyricsSyncSnapshot get syncSnapshot => _syncSnapshot;
  PlaybackStatus get playbackStatus => _playbackStatus;
  bool get isPlaybackPaused => _playbackStatus == PlaybackStatus.paused;
  bool get hasPlaybackStreamBinding => _positionStreamSub != null;

  bool get isSynchronized =>
      (_syncingUserLyrics && _timingIndex.hasValidTimestamps) ||
      (_attachedLyrics?.hasReliableTimestamps ?? false);

  /// Binds real audio playback streams directly to this provider, cancelling
  /// any previous subscriptions first so duplicate listeners or leaks never occur.
  void bindPlaybackStreams({
    required Stream<Duration> positionStream,
    Stream<PlaybackStatus>? statusStream,
    Stream<void>? completedStream,
  }) {
    unbindPlaybackStreams();
    _positionStreamSub = positionStream.listen((position) {
      syncToPosition(position);
    });
    if (statusStream != null) {
      _statusStreamSub = statusStream.listen(onPlaybackStatusChanged);
    }
    if (completedStream != null) {
      _completedStreamSub = completedStream.listen((_) {
        onPlaybackStatusChanged(PlaybackStatus.completed);
      });
    }
  }

  /// Cancels any active playback stream subscriptions cleanly.
  void unbindPlaybackStreams() {
    unawaited(_positionStreamSub?.cancel());
    unawaited(_statusStreamSub?.cancel());
    unawaited(_completedStreamSub?.cancel());
    _positionStreamSub = null;
    _statusStreamSub = null;
    _completedStreamSub = null;
  }

  /// Updates the active track [LyricsModel] and rebuilds the `O(log n)` timing
  /// index only when the underlying lyrics payload actually changed, without
  /// emitting a duplicate notification when driven by a parent facade
  /// (`notify: false`).
  void setTrackLyrics(
    LyricsModel? lyrics, {
    Duration? initialPosition,
    bool notify = true,
  }) {
    final canReuseIndex =
        !_syncingUserLyrics &&
        lyrics != null &&
        _attachedLyrics != null &&
        _isSameTimingSource(_attachedLyrics!, lyrics);

    _attachedLyrics = lyrics;
    _syncingUserLyrics = false;

    if (lyrics == null || lyrics.lines.isEmpty) {
      _timingIndex = LyricsTimingIndex.empty();
      _resetSyncState();
    } else if (!canReuseIndex) {
      _timingIndex = _syncService.buildIndex(lyrics.lines);
      _resetSyncState();
    }

    if (initialPosition != null) {
      _applySync(initialPosition);
    }
    if (notify) {
      notifyListeners();
    }
  }

  static bool _isSameTimingSource(LyricsModel a, LyricsModel b) {
    if (identical(a, b)) return true;
    return a.trackId == b.trackId &&
        a.lyricsId.isNotEmpty &&
        a.lyricsId == b.lyricsId &&
        a.isSynchronized == b.isSynchronized &&
        a.isTranslation == b.isTranslation &&
        a.timingStatus == b.timingStatus &&
        a.lines.length == b.lines.length &&
        a.updatedAt == b.updatedAt;
  }

  /// Attaches a Stage 6 [UserLyricsModel] for real-time synchronization
  /// without mutating the source document.
  void attachUserLyricsForSync(
    UserLyricsModel userLyrics, {
    Duration? initialPosition,
    bool notify = true,
  }) {
    _syncingUserLyrics = true;
    _timingIndex = _syncService.buildIndexFromUserLyrics(userLyrics);
    _resetSyncState();
    if (initialPosition != null) {
      _applySync(initialPosition);
    }
    if (notify) {
      notifyListeners();
    }
  }

  /// Resets synchronization state immediately when the active track changes
  /// or lyrics are cleared.
  void resetForTrackChange({bool notify = true}) {
    _attachedLyrics = null;
    _syncingUserLyrics = false;
    _timingIndex = LyricsTimingIndex.empty();
    _playbackStatus = PlaybackStatus.idle;
    _resetSyncState();
    if (notify) {
      notifyListeners();
    }
  }

  /// Handles playback state transitions (`playing`, `paused`, `completed`, etc.)
  /// from [PlayerProvider] or a bound playback stream.
  void onPlaybackStatusChanged(PlaybackStatus status) {
    if (_playbackStatus == status) return;
    _playbackStatus = status;

    final prevSnapshot = _syncSnapshot;
    if (status == PlaybackStatus.paused) {
      if (_timingIndex.hasValidTimestamps && isSynchronized) {
        _syncSnapshot = _syncSnapshot.copyWith(status: LyricsSyncStatus.paused);
      }
    } else if (status == PlaybackStatus.completed) {
      _applySync(_syncSnapshot.position, isCompleted: true);
    } else if (status == PlaybackStatus.playing) {
      _applySync(_syncSnapshot.position);
    }

    if (_syncSnapshot.hasMeaningfulChangeFrom(prevSnapshot)) {
      notifyListeners();
    }
  }

  /// Synchronizes [activeLineIndex], [nextLineIndex], [syncStatus], and
  /// [activeLineProgress] to the real audio playback [position] using
  /// `O(log n)` binary search in [LyricsSyncService].
  ///
  /// When playback is paused and [isSeek] is `false`, keeps the current line
  /// selected and ignores stray position ticks without notifying listeners.
  void syncToPosition(Duration position, {bool isSeek = false}) {
    if (_playbackStatus == PlaybackStatus.paused && !isSeek) {
      return;
    }
    final prevSnapshot = _syncSnapshot;
    _applySync(
      position,
      isPaused: _playbackStatus == PlaybackStatus.paused,
      isCompleted: _playbackStatus == PlaybackStatus.completed && !isSeek,
    );
    if (_syncSnapshot.hasMeaningfulChangeFrom(prevSnapshot)) {
      notifyListeners();
    }
  }

  /// Direct setter kept backward-compatible for callers/tests.
  void updateActiveLine(int index) {
    if (_activeLineIndex != index) {
      _activeLineIndex = index;
      notifyListeners();
    }
  }

  void _resetSyncState() {
    _activeLineIndex = -1;
    _activeLineProgress = 0.0;
    _syncSnapshot = LyricsSyncSnapshot(
      hasValidTimestamps: _timingIndex.hasValidTimestamps,
      isSynchronized: isSynchronized,
      status: _timingIndex.hasValidTimestamps
          ? LyricsSyncStatus.waitingForFirstLine
          : LyricsSyncStatus.idle,
    );
  }

  void _applySync(
    Duration position, {
    bool isPaused = false,
    bool isCompleted = false,
  }) {
    final current = _attachedLyrics;
    if (!_syncingUserLyrics &&
        (current == null || !current.hasReliableTimestamps)) {
      _activeLineIndex = -1;
      _activeLineProgress = 0.0;
      _syncSnapshot = LyricsSyncSnapshot(
        position: position.isNegative ? Duration.zero : position,
        activeLineIndex: -1,
        nextLineIndex: -1,
        lineProgress: 0.0,
        hasValidTimestamps: false,
        isSynchronized: false,
        status: current == null
            ? LyricsSyncStatus.idle
            : LyricsSyncStatus.unsynchronized,
      );
      return;
    }

    if (!_syncingUserLyrics &&
        current != null &&
        _timingIndex.lineCount != current.lines.length) {
      _timingIndex = _syncService.buildIndex(current.lines);
    }

    final snapshot = _syncService.evaluate(
      index: _timingIndex,
      position: position,
      isSynchronized: isSynchronized,
      isPaused: isPaused,
      isCompleted: isCompleted,
    );
    _syncSnapshot = snapshot;
    _activeLineIndex = snapshot.activeLineIndex;
    _activeLineProgress = snapshot.lineProgress;
  }

  @override
  void dispose() {
    unbindPlaybackStreams();
    super.dispose();
  }
}
