import 'dart:async';
import 'dart:io' show FileSystemException;

import 'package:flutter/foundation.dart';

import '../../../core/utils/logger.dart';
import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../../audio_settings/models/audio_settings_model.dart';
import '../../audio_settings/providers/audio_settings_provider.dart';
import '../../lyrics/providers/lyrics_provider.dart';
import '../models/playback_state_model.dart';
import '../models/track_model.dart';
import '../repositories/player_repository.dart';
import '../services/audio_player_service.dart';
import '../services/cadence_audio_handler.dart';
import '../services/media_artwork_cache_service.dart';
import 'queue_provider.dart';

/// Manages active track playback state, real audio engine streams, queue
/// transitions, shuffle/repeat, volume, synchronized audio settings,
/// synchronized lyrics updates, and native Android `MediaSession` notification
/// & lock screen controls (SRS FR-PLAY-01..08, FR-AUDIO-01, US-13).
class PlayerProvider extends ChangeNotifier {
  PlayerProvider({
    PlayerRepository? repository,
    QueueProvider? queueProvider,
    LyricsProvider? lyricsProvider,
    AudioSettingsProvider? audioSettingsProvider,
    BackgroundMediaBridge? mediaBridge,
    MediaArtworkCacheService? artworkCacheService,
    this.readAccessToken,
    this.verifyLocalTrackAccessible,
    this.onLocalDurationDecoded,
    this.ensureNotificationPermission,
  }) : _repository = repository ?? PlayerRepository(),
       _queueProvider = queueProvider,
       _lyricsProvider = lyricsProvider,
       _mediaBridge = mediaBridge,
       _artworkCache = artworkCacheService ?? MediaArtworkCacheService() {
    _bindEngineStreams();
    _bindMediaBridge();
    if (audioSettingsProvider != null) {
      attachAudioSettings(audioSettingsProvider);
    }
  }

  final PlayerRepository _repository;
  QueueProvider? _queueProvider;
  LyricsProvider? _lyricsProvider;
  AudioSettingsProvider? _audioSettingsProvider;
  BackgroundMediaBridge? _mediaBridge;
  final MediaArtworkCacheService _artworkCache;
  final Future<String?> Function()? readAccessToken;
  final Future<bool> Function(String trackId)? verifyLocalTrackAccessible;
  final Future<void> Function(String trackId, Duration duration)?
  onLocalDurationDecoded;
  final Future<void> Function()? ensureNotificationPermission;

  Uri? _activeMediaArtUri;
  String? _activeMediaTrackId;
  bool _notificationPermissionAttempted = false;

  AudioSettingsModel _audioSettings = AudioSettingsModel.defaults;
  PlaybackStateModel _state = const PlaybackStateModel();
  double _volumeBeforeMute = 1.0;
  bool _isDisposed = false;
  bool _isCrossfadeAdvancing = false;
  bool _isEqualizerAbBypassed = false;
  int _loadToken = 0;

  static const double _normalizedGainCeiling = 0.88;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _bufferedSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<PlaybackStatus>? _statusSub;
  StreamSubscription<void>? _completedSub;

  PlaybackStateModel get state => _state;
  QueueProvider? get queueProvider => _queueProvider;
  LyricsProvider? get lyricsProvider => _lyricsProvider;
  AudioSettingsModel get audioSettings => _audioSettings;
  bool get isAudioEngineAvailable =>
      _repository.playbackService.player.isEngineAvailable;
  bool get isAudioSessionConfigured =>
      _repository.playbackService.isAudioSessionConfigured;
  bool get isAudioSessionPlatformSupported =>
      _repository.playbackService.isAudioSessionPlatformSupported;
  EqualizerCapabilities get equalizerCapabilities =>
      _repository.equalizerCapabilities;
  bool get isEqualizerAbBypassed => _isEqualizerAbBypassed;

  /// Re-initializes the platform audio session, re-applies volume and EQ DSP
  /// parameters, and retries the active track if playback was in an error state.
  Future<bool> reinitializeAudioEngine() async {
    AppLogger.info(
      'Re-initializing playback audio session and DSP pipeline',
      tag: 'PlayerProvider',
    );
    final configured = await _repository.playbackService
        .reinitializeAudioSession();
    await _repository.setVolume(effectiveEngineVolume);
    await _syncEqualizerToEngine();

    final currentTrack = _state.currentTrack;
    if (currentTrack != null && _state.status == PlaybackStatus.error) {
      await playTrack(currentTrack);
    }
    _safeNotify();
    return configured;
  }

  /// Effective engine output gain honoring both user volume and loudness
  /// normalization ceiling (`0.88x` when [AudioSettingsProvider] is attached
  /// and volume normalization is enabled).
  double get effectiveEngineVolume {
    final base = _state.effectiveVolume;
    if (_audioSettingsProvider == null || !_audioSettings.normalizeVolume) {
      return base;
    }
    return (base * _normalizedGainCeiling).clamp(0.0, 1.0);
  }

  /// Temporarily bypasses or re-engages the hardware DSP equalizer for live
  /// A/B comparison without modifying persisted user equalizer bands.
  Future<void> setEqualizerAbBypass(bool bypassed) async {
    if (_isEqualizerAbBypassed == bypassed) return;
    _isEqualizerAbBypassed = bypassed;
    _safeNotify();
    await _syncEqualizerToEngine();
  }

  /// Attaches [AudioSettingsProvider] so quality, loudness normalization,
  /// equalizer DSP bands, gapless playback, and crossfade changes immediately
  /// sync to playback.
  void attachAudioSettings(AudioSettingsProvider provider) {
    if (identical(_audioSettingsProvider, provider)) return;
    _audioSettingsProvider?.removeListener(_onAudioSettingsChanged);
    _audioSettingsProvider = provider;
    _audioSettings = provider.settings;
    provider.addListener(_onAudioSettingsChanged);
    unawaited(_syncEqualizerToEngine());
  }

  void _onAudioSettingsChanged() {
    final provider = _audioSettingsProvider;
    if (provider == null || _isDisposed) return;
    final previous = _audioSettings;
    _audioSettings = provider.settings;
    if (previous.normalizeVolume != _audioSettings.normalizeVolume) {
      unawaited(_repository.setVolume(effectiveEngineVolume));
    }
    if (previous.equalizerEnabled != _audioSettings.equalizerEnabled ||
        previous.equalizerPreampDb != _audioSettings.equalizerPreampDb ||
        !listEquals(previous.equalizerBands, _audioSettings.equalizerBands)) {
      unawaited(_syncEqualizerToEngine());
    }
    _safeNotify();
  }

  Future<void> _syncEqualizerToEngine() {
    final effectiveEnabled =
        _audioSettings.equalizerEnabled && !_isEqualizerAbBypassed;
    return _repository.applyEqualizer(
      enabled: effectiveEnabled,
      bandGainsDb: _audioSettings.equalizerBands,
      preampDb: _audioSettings.equalizerPreampDb,
    );
  }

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
        : (track.isLocal
              ? 'Local Music'
              : (queue != null
                    ? (track.albumTitle?.trim().isNotEmpty == true
                          ? track.albumTitle!.trim()
                          : _state.contextLabel)
                    : _state.contextLabel));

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
    _activeMediaTrackId = track.id;
    _activeMediaArtUri = null;
    _syncMediaSessionItem(track, artUri: null);
    _syncMediaSessionState();
    _safeNotify();

    _requestNotificationPermissionOnce();

    _isCrossfadeAdvancing = false;
    try {
      if (track.isLocal && verifyLocalTrackAccessible != null) {
        final readable = await verifyLocalTrackAccessible!(track.id);
        if (!readable) {
          throw const FileSystemException(
            'This local audio file is no longer accessible or was moved from your device.',
          );
        }
      }

      final accessToken = track.isLocal ? null : await _readTokenSafely();
      unawaited(
        _resolveAndPublishArtwork(
          track: track,
          loadToken: token,
          accessToken: accessToken,
        ),
      );
      final decodedDuration = await _repository.startPlayback(
        track,
        accessToken: accessToken,
        audioQuality: track.isLocal
            ? null
            : _audioSettings.streamingTier.apiValue,
        volume: effectiveEngineVolume,
        repeatMode: _state.repeatMode,
      );
      if (token != _loadToken || _isDisposed) return;
      unawaited(_syncEqualizerToEngine());

      final effectiveDuration =
          (decodedDuration != null && decodedDuration > Duration.zero)
          ? decodedDuration
          : track.duration;
      _state = _state.copyWith(
        status: PlaybackStatus.playing,
        duration: effectiveDuration,
        clearError: true,
      );
      _syncLyricsPosition(Duration.zero);
      _syncMediaSessionItem(
        track,
        artUri: _activeMediaArtUri,
        durationOverride: effectiveDuration,
      );
      _syncMediaSessionState();
      AppLogger.info(
        'Playback started (trackId=${track.id}, source=${track.sourceType.code})',
        tag: 'PlayerProvider',
      );
      _safeNotify();

      if (track.isLocal &&
          effectiveDuration > Duration.zero &&
          onLocalDurationDecoded != null) {
        unawaited(onLocalDurationDecoded!(track.id, effectiveDuration));
      }

      if (!track.isLocal && accessToken != null && accessToken.isNotEmpty) {
        unawaited(
          _recordPlayBestEffort(trackId: track.id, accessToken: accessToken),
        );
      }
    } catch (e) {
      if (token != _loadToken || _isDisposed) return;
      final friendly = _friendlyErrorMessage(e, isLocal: track.isLocal);
      AppLogger.error(
        'Playback failed for trackId=${track.id} (source=${track.sourceType.code}): $friendly',
        tag: 'PlayerProvider',
        error: e,
      );
      _state = _state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: friendly,
      );
      _syncMediaSessionState();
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
      _syncMediaSessionState();
      _safeNotify();
    } catch (e) {
      _state = _state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: _friendlyErrorMessage(e),
      );
      _syncMediaSessionState();
      _safeNotify();
    }
  }

  Future<void> pause() async {
    try {
      await _repository.pausePlayback();
      _state = _state.copyWith(status: PlaybackStatus.paused);
      _syncMediaSessionState();
      _safeNotify();
    } catch (e) {
      _state = _state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: _friendlyErrorMessage(e),
      );
      _syncMediaSessionState();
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
    _syncMediaSessionState();
    _safeNotify();

    try {
      await _repository.seekTo(clamped);
    } catch (e) {
      _state = _state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: _friendlyErrorMessage(e),
      );
      _syncMediaSessionState();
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
      _syncMediaSessionState();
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
    setShuffleEnabled(!_state.isShuffleEnabled);
  }

  /// Explicitly sets shuffle mode and synchronizes [QueueProvider] and
  /// Android `MediaSession` shuffle state.
  void setShuffleEnabled(bool enabled) {
    if (_state.isShuffleEnabled == enabled) return;
    _state = _state.copyWith(isShuffleEnabled: enabled);
    _queueProvider?.setShuffle(enabled);
    _syncMediaSessionState();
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
    _syncMediaSessionState();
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
    _activeMediaTrackId = null;
    _activeMediaArtUri = null;
    _mediaBridge?.clearSession();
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
    await _repository.setVolume(effectiveEngineVolume);
  }

  /// Mutes or restores playback volume directly on the audio engine.
  Future<void> toggleMute() async {
    if (_state.isMuted || _state.volume == 0.0) {
      final restored = _volumeBeforeMute > 0.0 ? _volumeBeforeMute : 0.8;
      _state = _state.copyWith(volume: restored, isMuted: false);
      _safeNotify();
      await _repository.setVolume(effectiveEngineVolume);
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
    _mediaBridge?.clearSession();
    _state = _state.copyWith(
      status: PlaybackStatus.idle,
      position: Duration.zero,
      bufferedPosition: Duration.zero,
      clearError: true,
    );
    _safeNotify();
  }

  /// Stops active playback and clears private cached artwork when signing out.
  Future<void> clearForSignOut() async {
    _artworkCache.clearMemoryCache();
    if (_state.currentTrack != null) {
      await clearPlaybackQueue(keepCurrent: false);
    } else {
      _mediaBridge?.clearSession();
    }
  }

  /// Forces an immediate synchronization of the active track and playback
  /// position to Android's `MediaSession` (called on app lifecycle transitions).
  void syncMediaSessionNow() {
    if (_isDisposed) return;
    final track = _state.currentTrack;
    if (track == null) return;
    _syncMediaSessionItem(track, artUri: _activeMediaArtUri);
    _syncMediaSessionState();
  }

  /// Attaches a [BackgroundMediaBridge] after construction if needed.
  void attachMediaBridge(BackgroundMediaBridge bridge) {
    if (identical(_mediaBridge, bridge)) return;
    _mediaBridge?.unbindCallbacks();
    _mediaBridge = bridge;
    _bindMediaBridge();
    syncMediaSessionNow();
  }

  /// Toggles like status for the currently playing online track via the Dart backend.
  Future<bool?> toggleCurrentTrackLike() async {
    final track = _state.currentTrack;
    if (track == null || track.isLocal) return null;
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
      _applyCrossfadeWindowIfNeeded(position);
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
      final track = _state.currentTrack;
      if (track != null) {
        _syncMediaSessionItem(
          track,
          artUri: _activeMediaArtUri,
          durationOverride: duration,
        );
      }
      _syncMediaSessionState();
      _safeNotify();
    });

    _statusSub = _repository.statusStream.listen((status) {
      if (_isDisposed || _state.currentTrack == null) return;
      if (_state.status == status) return;
      _state = _state.copyWith(
        status: status,
        clearError: status != PlaybackStatus.error,
      );
      _syncMediaSessionState();
      _safeNotify();
    });

    _completedSub = _repository.completedStream.listen((_) {
      if (_isDisposed || _state.currentTrack == null) return;
      if (_state.repeatMode == PlayerRepeatMode.one) {
        // LoopMode.one handles repeat-one natively inside `just_audio`.
        return;
      }
      if (hasNext) {
        if (_audioSettings.gaplessPlayback ||
            _audioSettings.crossfadeSeconds > 0) {
          unawaited(skipToNext());
        } else {
          final token = _loadToken;
          unawaited(
            Future<void>.delayed(const Duration(milliseconds: 600), () {
              if (!_isDisposed && token == _loadToken && hasNext) {
                return skipToNext();
              }
            }),
          );
        }
      } else {
        _state = _state.copyWith(
          status: PlaybackStatus.completed,
          position: _state.duration,
        );
        _syncMediaSessionState();
        _safeNotify();
      }
    });
  }

  void _applyCrossfadeWindowIfNeeded(Duration position) {
    final crossfadeSeconds = _audioSettings.crossfadeSeconds;
    if (crossfadeSeconds <= 0 ||
        _isCrossfadeAdvancing ||
        !_state.isPlaying ||
        !hasNext ||
        _state.repeatMode == PlayerRepeatMode.one) {
      return;
    }
    final totalMs = _state.duration.inMilliseconds;
    final fadeWindowMs = crossfadeSeconds * 1000;
    if (totalMs <= fadeWindowMs * 2) return;

    final remainingMs = totalMs - position.inMilliseconds;
    if (remainingMs <= 0 || remainingMs > fadeWindowMs) return;

    if (remainingMs <= 250) {
      _isCrossfadeAdvancing = true;
      unawaited(skipToNext());
      return;
    }

    final ratio = (remainingMs / fadeWindowMs).clamp(0.15, 1.0);
    unawaited(_repository.setVolume(effectiveEngineVolume * ratio));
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

  String _friendlyErrorMessage(Object error, {bool isLocal = false}) {
    if (error is FormatException) {
      return error.message;
    }
    if (error is FileSystemException || isLocal) {
      return 'Unable to play this local audio file. It may have been moved, '
          'deleted, or encoded in an unsupported format.';
    }
    return 'Unable to play this track. Check your connection and try again.';
  }

  void _bindMediaBridge() {
    final bridge = _mediaBridge;
    if (bridge == null) return;
    bridge.bindCallbacks(
      MediaTransportCallbacks(
        onPlay: resume,
        onPause: pause,
        onSkipToNext: skipToNext,
        onSkipToPrevious: skipToPrevious,
        onSeek: seek,
        onStop: stop,
        onSetRepeatMode: setRepeatMode,
        onSetShuffleEnabled: setShuffleEnabled,
        onSkipToQueueIndex: playQueueIndex,
      ),
    );
  }

  void _syncMediaSessionItem(
    TrackModel track, {
    Uri? artUri,
    Duration? durationOverride,
  }) {
    final bridge = _mediaBridge;
    if (bridge == null || _isDisposed) return;
    final queueTracks = _queueProvider?.queue ?? <TrackModel>[track];
    bridge.syncMediaItem(
      track: track,
      queueTracks: queueTracks,
      artUri: artUri,
      durationOverride: durationOverride ??
          (_state.duration > Duration.zero ? _state.duration : null),
    );
  }

  void _syncMediaSessionState() {
    final bridge = _mediaBridge;
    if (bridge == null || _isDisposed) return;
    final queueIndex = _queueProvider?.currentIndex;
    bridge.syncPlaybackState(
      state: _state,
      hasNext: hasNext,
      hasPrevious: hasPrevious,
      queueIndex: (queueIndex != null && queueIndex >= 0) ? queueIndex : null,
    );
  }

  Future<void> _resolveAndPublishArtwork({
    required TrackModel track,
    required int loadToken,
    String? accessToken,
  }) async {
    final artUri = await _artworkCache.resolveArtUri(
      track,
      accessToken: accessToken,
    );
    if (_isDisposed || loadToken != _loadToken || _activeMediaTrackId != track.id) {
      return;
    }
    _activeMediaArtUri = artUri;
    final activeTrack = _state.currentTrack ?? track;
    final effectiveDuration = _state.duration > Duration.zero
        ? _state.duration
        : activeTrack.duration;
    _syncMediaSessionItem(
      activeTrack,
      artUri: artUri,
      durationOverride: effectiveDuration,
    );
  }

  void _requestNotificationPermissionOnce() {
    if (_notificationPermissionAttempted || ensureNotificationPermission == null) {
      return;
    }
    _notificationPermissionAttempted = true;
    unawaited(
      ensureNotificationPermission!().catchError((Object _) {
        // Notification permission is optional; never block audio playback.
      }),
    );
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _mediaBridge?.unbindCallbacks();
    _audioSettingsProvider?.removeListener(_onAudioSettingsChanged);
    unawaited(_positionSub?.cancel());
    unawaited(_bufferedSub?.cancel());
    unawaited(_durationSub?.cancel());
    unawaited(_statusSub?.cancel());
    unawaited(_completedSub?.cancel());
    unawaited(_repository.dispose());
    super.dispose();
  }
}
