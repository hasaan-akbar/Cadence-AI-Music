import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../../lyrics/providers/lyrics_provider.dart';
import '../models/playback_state_model.dart';
import '../models/track_model.dart';
import '../repositories/player_repository.dart';
import 'queue_provider.dart';

/// Manages active track playback state, real audio engine streams, queue
/// transitions, shuffle/repeat, volume, and synchronized lyrics updates
/// (SRS FR-PLAY-01..08).
class PlayerProvider extends ChangeNotifier {
  PlayerProvider({
    PlayerRepository? repository,
    QueueProvider? queueProvider,
    LyricsProvider? lyricsProvider,
    this.readAccessToken,
  }) : _repository = repository ?? PlayerRepository(),
       _queueProvider = queueProvider,
       _lyricsProvider = lyricsProvider {
    _bindEngineStreams();
  }

  final PlayerRepository _repository;
  QueueProvider? _queueProvider;
  LyricsProvider? _lyricsProvider;
  final Future<String?> Function()? readAccessToken;

  PlaybackStateModel _state = const PlaybackStateModel();
  double _volumeBeforeMute = 1.0;
  bool _isDisposed = false;
  int _loadToken = 0;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _bufferedSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<PlaybackStatus>? _statusSub;
  StreamSubscription<void>? _completedSub;

  PlaybackStateModel get state => _state;
  QueueProvider? get queueProvider => _queueProvider;
  LyricsProvider? get lyricsProvider => _lyricsProvider;

  bool get hasNext => _queueProvider?.hasNext(_state.repeatMode) ?? false;
  bool get hasPrevious {
    if (_state.position.inSeconds >= 3 && _state.currentTrack != null) {
      return true;
    }
    return _queueProvider?.hasPrevious(_state.repeatMode) ?? false;
  }

  /// Attaches shared [QueueProvider] and [LyricsProvider] references when
  /// created via app-level providers.
  void attachCoordinators({
    QueueProvider? queueProvider,
    LyricsProvider? lyricsProvider,
  }) {
    if (queueProvider != null) _queueProvider = queueProvider;
    if (lyricsProvider != null) _lyricsProvider = lyricsProvider;
  }

  /// Loads and starts playing [track] through the real audio engine, optionally
  /// replacing the active queue when [queue] is supplied.
  Future<void> playTrack(
    TrackModel track, {
    List<TrackModel>? queue,
    int? queueIndex,
    String? contextLabel,
  }) async {
    final token = ++_loadToken;
    final trimmedContext = contextLabel?.trim();
    final resolvedContext =
        (trimmedContext != null && trimmedContext.isNotEmpty)
        ? trimmedContext
        : (queue != null
              ? (track.albumTitle?.trim().isNotEmpty == true
                    ? track.albumTitle!.trim()
                    : _state.contextLabel)
              : _state.contextLabel);

    if (queue != null && queue.isNotEmpty) {
      final resolvedIndex =
          queueIndex ?? queue.indexWhere((item) => item.id == track.id);
      _queueProvider?.setQueue(
        queue,
        initialIndex: resolvedIndex >= 0 ? resolvedIndex : 0,
        shuffle: _state.isShuffleEnabled,
      );
    } else {
      _queueProvider?.syncActiveTrack(track);
    }

    _state = _state.copyWith(
      currentTrack: track,
      status: PlaybackStatus.loading,
      position: Duration.zero,
      bufferedPosition: Duration.zero,
      duration: track.duration,
      contextLabel: resolvedContext,
      clearError: true,
    );
    _safeNotify();

    try {
      final accessToken = await _readTokenSafely();
      final decodedDuration = await _repository.startPlayback(
        track,
        accessToken: accessToken,
        volume: _state.effectiveVolume,
        repeatMode: _state.repeatMode,
      );
      if (token != _loadToken || _isDisposed) return;

      _state = _state.copyWith(
        status: PlaybackStatus.playing,
        duration: (decodedDuration != null && decodedDuration > Duration.zero)
            ? decodedDuration
            : track.duration,
        clearError: true,
      );
      _syncLyricsPosition(Duration.zero);
      _safeNotify();

      if (accessToken != null && accessToken.isNotEmpty) {
        unawaited(
          _recordPlayBestEffort(trackId: track.id, accessToken: accessToken),
        );
      }
    } catch (e) {
      if (token != _loadToken || _isDisposed) return;
      _state = _state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: _friendlyErrorMessage(e),
      );
      _safeNotify();
    }
  }

  /// Resumes the paused track (or replays the active track if idle/completed).
  Future<void> resume() async {
    final track = _state.currentTrack;
    if (track == null) return;
    if (_state.status == PlaybackStatus.completed ||
        _state.status == PlaybackStatus.error ||
        _state.status == PlaybackStatus.idle) {
      await playTrack(track);
      return;
    }
    try {
      await _repository.resumePlayback();
      _state = _state.copyWith(
        status: PlaybackStatus.playing,
        clearError: true,
      );
      _safeNotify();
    } catch (e) {
      _state = _state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: _friendlyErrorMessage(e),
      );
      _safeNotify();
    }
  }

  Future<void> pause() async {
    try {
      await _repository.pausePlayback();
      _state = _state.copyWith(status: PlaybackStatus.paused);
      _safeNotify();
    } catch (e) {
      _state = _state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: _friendlyErrorMessage(e),
      );
      _safeNotify();
    }
  }

  Future<void> togglePlayPause() async {
    if (_state.status.isActive) {
      await pause();
    } else {
      await resume();
    }
  }

  Future<void> seek(Duration position) async {
    final maxDuration = _state.duration;
    var clamped = position.isNegative ? Duration.zero : position;
    if (maxDuration > Duration.zero && clamped > maxDuration) {
      clamped = maxDuration;
    }

    _state = _state.copyWith(position: clamped);
    _syncLyricsPosition(clamped);
    _safeNotify();

    try {
      await _repository.seekTo(clamped);
    } catch (e) {
      _state = _state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: _friendlyErrorMessage(e),
      );
      _safeNotify();
    }
  }

  /// Advances to the next track in [QueueProvider], honoring [PlayerRepeatMode].
  Future<void> skipToNext() async {
    final queue = _queueProvider;
    if (queue == null || queue.isEmpty) return;

    final next = queue.advanceNext(_state.repeatMode);
    if (next != null) {
      await playTrack(next);
    } else {
      await pause();
      _state = _state.copyWith(status: PlaybackStatus.completed);
      _safeNotify();
    }
  }

  /// Restarts the active track if more than 3 seconds have elapsed; otherwise
  /// steps back to the previous track in [QueueProvider].
  Future<void> skipToPrevious() async {
    if (_state.currentTrack == null) return;
    if (_state.position.inSeconds >= 3) {
      await seek(Duration.zero);
      return;
    }

    final queue = _queueProvider;
    if (queue != null && !queue.isEmpty) {
      final previous = queue.stepPrevious(_state.repeatMode);
      if (previous != null) {
        await playTrack(previous);
        return;
      }
    }
    await seek(Duration.zero);
  }

  /// Toggles shuffle mode and synchronizes [QueueProvider] order.
  void toggleShuffle() {
    final nextShuffle = !_state.isShuffleEnabled;
    _state = _state.copyWith(isShuffleEnabled: nextShuffle);
    _queueProvider?.setShuffle(nextShuffle);
    _safeNotify();
  }

  /// Cycles repeat mode (`off -> all -> one -> off`) and configures engine loop.
  Future<void> cycleRepeatMode() async {
    await setRepeatMode(_state.repeatMode.next);
  }

  /// Sets an explicit [PlayerRepeatMode] and configures engine loop behavior.
  Future<void> setRepeatMode(PlayerRepeatMode mode) async {
    if (_state.repeatMode == mode) return;
    _state = _state.copyWith(repeatMode: mode);
    _safeNotify();
    await _repository.setRepeatMode(mode);
  }

  /// Selects and plays the track at [index] inside [QueueProvider] without
  /// replacing the queue.
  Future<void> playQueueIndex(int index) async {
    final queue = _queueProvider;
    if (queue == null || index < 0 || index >= queue.length) return;
    queue.moveToIndex(index);
    final selected = queue.currentTrack;
    if (selected != null) {
      await playTrack(selected);
    }
  }

  /// Clears either upcoming tracks only (`keepCurrent: true`) or the entire
  /// queue and active playback session (`keepCurrent: false`).
  Future<void> clearPlaybackQueue({bool keepCurrent = false}) async {
    if (keepCurrent) {
      _queueProvider?.clearUpcoming();
      return;
    }
    _queueProvider?.clearQueue();
    await _repository.stopPlayback();
    _state = _state.copyWith(
      clearTrack: true,
      clearContextLabel: true,
      clearError: true,
      status: PlaybackStatus.idle,
      position: Duration.zero,
      bufferedPosition: Duration.zero,
      duration: Duration.zero,
    );
    _safeNotify();
  }

  /// Sets playback volume (`0.0` to `1.0`) directly on the audio engine.
  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    if (clamped > 0.0) {
      _volumeBeforeMute = clamped;
    }
    _state = _state.copyWith(volume: clamped, isMuted: clamped == 0.0);
    _safeNotify();
    await _repository.setVolume(clamped);
  }

  /// Mutes or restores playback volume directly on the audio engine.
  Future<void> toggleMute() async {
    if (_state.isMuted || _state.volume == 0.0) {
      final restored = _volumeBeforeMute > 0.0 ? _volumeBeforeMute : 0.8;
      _state = _state.copyWith(volume: restored, isMuted: false);
      _safeNotify();
      await _repository.setVolume(restored);
    } else {
      _volumeBeforeMute = _state.volume;
      _state = _state.copyWith(isMuted: true);
      _safeNotify();
      await _repository.setVolume(0.0);
    }
  }

  /// Stops playback and releases audio session focus.
  Future<void> stop() async {
    await _repository.stopPlayback();
    _state = _state.copyWith(
      status: PlaybackStatus.idle,
      position: Duration.zero,
      bufferedPosition: Duration.zero,
      clearError: true,
    );
    _safeNotify();
  }

  /// Toggles like status for the currently playing track via the Dart backend.
  Future<bool?> toggleCurrentTrackLike() async {
    final track = _state.currentTrack;
    if (track == null) return null;
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) return null;
    try {
      return await _repository.toggleTrackLike(
        trackId: track.id,
        accessToken: accessToken,
      );
    } catch (_) {
      return null;
    }
  }

  void _bindEngineStreams() {
    _positionSub = _repository.positionStream.listen((position) {
      if (_isDisposed || _state.currentTrack == null) return;
      _state = _state.copyWith(position: position);
      _syncLyricsPosition(position);
      _safeNotify();
    });

    _bufferedSub = _repository.bufferedPositionStream.listen((buffered) {
      if (_isDisposed || _state.currentTrack == null) return;
      _state = _state.copyWith(bufferedPosition: buffered);
      _safeNotify();
    });

    _durationSub = _repository.durationStream.listen((duration) {
      if (_isDisposed || duration <= Duration.zero) return;
      _state = _state.copyWith(duration: duration);
      _safeNotify();
    });

    _statusSub = _repository.statusStream.listen((status) {
      if (_isDisposed || _state.currentTrack == null) return;
      if (_state.status == status) return;
      _state = _state.copyWith(
        status: status,
        clearError: status != PlaybackStatus.error,
      );
      _safeNotify();
    });

    _completedSub = _repository.completedStream.listen((_) {
      if (_isDisposed || _state.currentTrack == null) return;
      if (_state.repeatMode == PlayerRepeatMode.one) {
        // LoopMode.one handles repeat-one natively inside `just_audio`.
        return;
      }
      if (hasNext) {
        unawaited(skipToNext());
      } else {
        _state = _state.copyWith(
          status: PlaybackStatus.completed,
          position: _state.duration,
        );
        _safeNotify();
      }
    });
  }

  void _syncLyricsPosition(Duration position) {
    final lyricsProv = _lyricsProvider;
    final track = _state.currentTrack;
    if (lyricsProv == null || track == null) return;
    final lyrics = lyricsProv.lyrics;
    if (lyrics == null || lyrics.trackId != track.id || lyrics.lines.isEmpty) {
      return;
    }
    lyricsProv.syncToPosition(position);
  }

  Future<String?> _readTokenSafely() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  Future<void> _recordPlayBestEffort({
    required String trackId,
    required String accessToken,
  }) async {
    try {
      await _repository.recordPlayEvent(
        trackId: trackId,
        accessToken: accessToken,
      );
    } catch (_) {
      // Listening history persistence must never disrupt playback.
    }
  }

  String _friendlyErrorMessage(Object error) {
    if (error is FormatException) {
      return error.message;
    }
    return 'Unable to play this track. Check your connection and try again.';
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(_positionSub?.cancel());
    unawaited(_bufferedSub?.cancel());
    unawaited(_durationSub?.cancel());
    unawaited(_statusSub?.cancel());
    unawaited(_completedSub?.cancel());
    unawaited(_repository.dispose());
    super.dispose();
  }
}
