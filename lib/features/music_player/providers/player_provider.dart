import 'dart:async';
import 'dart:io' show File, FileSystemException, HttpException, SocketException;

import 'package:flutter/foundation.dart';

import '../../../core/services/connectivity_service.dart';
import '../../../core/utils/logger.dart';
import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../../audio_settings/models/audio_settings_model.dart';
import '../../audio_settings/providers/audio_settings_provider.dart';
import '../../lyrics/providers/lyrics_provider.dart';
import '../../online_music/services/online_music_service.dart';
import '../models/playback_state_model.dart';
import '../models/track_model.dart';
import '../repositories/player_repository.dart';
import '../services/audio_player_service.dart';
import '../services/audio_visualizer_service.dart';
import '../services/cadence_audio_handler.dart';
import '../services/media_artwork_cache_service.dart';
import '../services/playback_session_storage_service.dart';
import '../services/stream_security_policy.dart';
import 'queue_provider.dart';

/// Manages active track playback state, real audio engine streams, queue
/// transitions, shuffle/repeat, volume, synchronized audio settings,
/// synchronized lyrics updates, and native Android `MediaSession` notification
/// & lock screen controls (SRS FR-PLAY-01..08, FR-AUDIO-01, US-13).
class PlayerProvider extends ChangeNotifier {
  PlayerProvider({
    PlayerRepository? repository,
    this._queueProvider,
    this._lyricsProvider,
    AudioSettingsProvider? audioSettingsProvider,
    this._mediaBridge,
    MediaArtworkCacheService? artworkCacheService,
    OnlineMusicService? onlineMusicService,
    ConnectivityService? connectivityService,
    PlaybackSessionStorageService? sessionStorage,
    AudioVisualizerService? visualizerService,
    this.readAccessToken,
    this.verifyLocalTrackAccessible,
    this.onLocalDurationDecoded,
    this.onLocalTrackStarted,
    this.ensureNotificationPermission,
  }) : _repository = repository ?? PlayerRepository(),
       _artworkCache = artworkCacheService ?? MediaArtworkCacheService(),
       _onlineMusicService = onlineMusicService ?? OnlineMusicService(),
       _ownsConnectivityService = connectivityService == null,
       _connectivityService = connectivityService ?? ConnectivityService(),
       _sessionStorage = sessionStorage ?? PlaybackSessionStorageService(),
       _visualizerService = visualizerService ?? AudioVisualizerService() {
    _bindEngineStreams();
    _bindMediaBridge();
    _bindConnectivityEvents();
    _bindQueueListener();
    _visualizerService.bindAudioSessionStream(
      _repository.androidAudioSessionIdStream,
      initialSessionId: _repository.currentAudioSessionId,
    );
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
  final OnlineMusicService _onlineMusicService;
  final bool _ownsConnectivityService;
  final ConnectivityService _connectivityService;
  final PlaybackSessionStorageService _sessionStorage;
  final AudioVisualizerService _visualizerService;
  final Future<String?> Function()? readAccessToken;
  final Future<bool> Function(String trackId)? verifyLocalTrackAccessible;
  final Future<void> Function(String trackId, Duration duration)?
  onLocalDurationDecoded;
  final Future<void> Function(String trackId)? onLocalTrackStarted;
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
  bool _manuallyPaused = false;
  bool _isRecoveringNetwork = false;
  bool _isRestoringSession = false;
  bool _hasRestoredSession = false;
  bool _restoredAwaitingEngineLoad = false;
  bool _wasPlayingBeforeRestore = false;
  bool _suppressQueuePersist = false;
  TrackModel? _pendingNetworkRecoveryTrack;
  Duration _pendingRecoveryPosition = Duration.zero;
  int _loadToken = 0;
  int _lastRecordedLocalPlayToken = -1;
  Timer? _persistDebounce;
  DateTime? _lastPositionPersistedAt;

  static const double _normalizedGainCeiling = 0.88;
  static const Duration _persistDebounceDelay = Duration(milliseconds: 400);
  static const Duration _positionPersistInterval = Duration(seconds: 15);

  /// Whether the restored session was actively playing when last saved.
  bool get wasPlayingBeforeRestore => _wasPlayingBeforeRestore;

  /// Whether cold-start session restoration has already run.
  bool get hasRestoredSession => _hasRestoredSession;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _bufferedSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<PlaybackStatus>? _statusSub;
  StreamSubscription<void>? _completedSub;
  StreamSubscription<bool>? _connectivitySub;

  final ValueNotifier<Duration> _positionNotifier = ValueNotifier<Duration>(
    Duration.zero,
  );
  final ValueNotifier<Duration> _bufferedPositionNotifier =
      ValueNotifier<Duration>(Duration.zero);
  PlaybackStatus? _lastVisualizerStatus;
  String? _lastVisualizerTrackId;
  int? _lastVisualizerSessionId;

  /// High-frequency playback position updates isolated from
  /// `ChangeNotifier.notifyListeners()` so unrelated screens do not rebuild.
  ValueListenable<Duration> get positionListenable => _positionNotifier;

  /// High-frequency buffered position updates isolated from
  /// `ChangeNotifier.notifyListeners()`.
  ValueListenable<Duration> get bufferedPositionListenable =>
      _bufferedPositionNotifier;

  PlaybackStateModel get state => _state;
  QueueProvider? get queueProvider => _queueProvider;
  LyricsProvider? get lyricsProvider => _lyricsProvider;
  AudioSettingsModel get audioSettings => _audioSettings;
  AudioVisualizerService get visualizerService => _visualizerService;

  /// Suspends or resumes visualizer capture when the app enters background/foreground.
  void setVisualizerForeground(bool inForeground) {
    unawaited(_visualizerService.setForegroundState(inForeground));
  }

  void _syncVisualizerState() {
    if (_isDisposed) return;
    final status = _state.status;
    final trackId = _state.currentTrack?.id;
    final sessionId = _repository.currentAudioSessionId;
    if (_lastVisualizerStatus == status &&
        _lastVisualizerTrackId == trackId &&
        _lastVisualizerSessionId == sessionId) {
      return;
    }
    _lastVisualizerStatus = status;
    _lastVisualizerTrackId = trackId;
    _lastVisualizerSessionId = sessionId;
    unawaited(
      _visualizerService.updatePlaybackState(
        status: status,
        trackId: trackId,
        audioSessionId: sessionId,
      ),
    );
  }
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
    if (queueProvider != null && !identical(_queueProvider, queueProvider)) {
      _queueProvider?.removeListener(_onQueueChanged);
      _queueProvider = queueProvider;
      _bindQueueListener();
    }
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

    // Flush current position before switching to a new track.
    if (_state.currentTrack != null && _state.currentTrack!.id != track.id) {
      unawaited(persistSessionNow());
    }
    _restoredAwaitingEngineLoad = false;
    _manuallyPaused = false;
    _clearPendingNetworkRecovery();
    _isCrossfadeAdvancing = false;
    _schedulePersistSession();
    await _startTrackWithRecovery(
      track: track,
      loadToken: token,
      resumePosition: Duration.zero,
      allowUrlRefresh: track.isJamendo || track.isAudius,
    );
  }

  void _bindQueueListener() {
    _queueProvider?.removeListener(_onQueueChanged);
    _queueProvider?.addListener(_onQueueChanged);
  }

  void _onQueueChanged() {
    if (_isDisposed || _suppressQueuePersist || _isRestoringSession) return;
    _schedulePersistSession();
  }

  /// Schedules a debounced local persistence write so rapid queue or settings
  /// edits batch cleanly without excessive disk I/O.
  void _schedulePersistSession() {
    if (_isDisposed) return;
    _persistDebounce?.cancel();
    _persistDebounce = Timer(_persistDebounceDelay, () {
      unawaited(persistSessionNow());
    });
  }

  /// Immediately persists the authoritative queue and playback snapshot on
  /// device (called on pause, track switch, stop, and app backgrounding).
  Future<void> persistSessionNow() async {
    _persistDebounce?.cancel();
    if (_isDisposed) return;
    final active = _state.currentTrack;
    final queueTracks = _queueProvider?.queue ??
        (active != null ? <TrackModel>[active] : const <TrackModel>[]);

    if (queueTracks.isEmpty || active == null) {
      await _sessionStorage.clearSession();
      return;
    }

    final originalTracks = _queueProvider?.originalQueue ?? queueTracks;
    final rawIndex = _queueProvider?.currentIndex ?? 0;
    final clampedIndex = rawIndex.clamp(0, queueTracks.length - 1);
    final posMs = _state.position.inMilliseconds < 0
        ? 0
        : _state.position.inMilliseconds;

    final snapshot = PersistedPlaybackSession(
      queue: queueTracks,
      originalQueue: originalTracks.isNotEmpty ? originalTracks : queueTracks,
      currentIndex: clampedIndex,
      currentTrackId: active.id,
      positionMs: posMs,
      isShuffleEnabled: _state.isShuffleEnabled,
      repeatMode: _state.repeatMode,
      wasPlaying: _state.status == PlaybackStatus.playing && !_manuallyPaused,
      contextLabel: _state.contextLabel,
      savedAt: DateTime.now().toUtc(),
    );
    _lastPositionPersistedAt = DateTime.now().toUtc();
    await _sessionStorage.saveSession(snapshot);
  }

  /// Restores the last persisted queue, track, position, shuffle, and repeat
  /// state on cold start.
  ///
  /// By default (`autoResumeIfWasPlaying: false`), restores the session cleanly
  /// in a paused state so audio never blasts unexpectedly during app startup.
  /// When the user taps Play/Resume (or when `autoResumeIfWasPlaying: true` and
  /// `session.wasPlaying == true`), loads the audio source (refreshing Jamendo
  /// URLs if needed) and seeks to the saved playback position.
  Future<bool> restorePersistedSession({
    bool autoResumeIfWasPlaying = false,
  }) async {
    if (_isDisposed || _isRestoringSession || _hasRestoredSession) return false;
    // Never overwrite an active track the user already started before restore.
    if (_state.currentTrack != null) {
      _hasRestoredSession = true;
      return false;
    }

    _isRestoringSession = true;
    final restoreToken = ++_loadToken;
    try {
      final session = await _sessionStorage.loadSession();
      if (_isDisposed || restoreToken != _loadToken || session == null || session.isEmpty) {
        _hasRestoredSession = true;
        return false;
      }

      // Validate local files gracefully: if the saved current local track was
      // deleted/moved, advance to the next accessible track without losing the
      // rest of the queue.
      var targetIndex = session.currentIndex.clamp(0, session.queue.length - 1);
      var targetTrack = session.queue[targetIndex];
      var restoredPosition = session.position;

      if (targetTrack.isLocal && !(await _isLocalTrackAccessible(targetTrack))) {
        final fallbackIdx = await _findNextAccessibleIndex(
          session.queue,
          startIndex: targetIndex,
        );
        if (_isDisposed || restoreToken != _loadToken) return false;
        if (fallbackIdx == null) {
          await _sessionStorage.clearSession();
          _hasRestoredSession = true;
          return false;
        }
        targetIndex = fallbackIdx;
        targetTrack = session.queue[fallbackIdx];
        restoredPosition = Duration.zero;
      }

      if (_isDisposed || restoreToken != _loadToken) return false;

      _suppressQueuePersist = true;
      try {
        _queueProvider?.restoreQueueState(
          queue: session.queue,
          originalQueue: session.originalQueue,
          currentIndex: targetIndex,
          isShuffleEnabled: session.isShuffleEnabled,
        );
      } finally {
        _suppressQueuePersist = false;
      }

      final clampedPos =
          (targetTrack.duration > Duration.zero &&
              restoredPosition > targetTrack.duration)
          ? targetTrack.duration
          : restoredPosition;

      _wasPlayingBeforeRestore = session.wasPlaying;
      _manuallyPaused = !session.wasPlaying;
      _restoredAwaitingEngineLoad = true;
      _activeMediaTrackId = targetTrack.id;
      _activeMediaArtUri = null;

      _state = _state.copyWith(
        currentTrack: targetTrack,
        status: PlaybackStatus.paused,
        position: clampedPos,
        bufferedPosition: Duration.zero,
        duration: targetTrack.duration,
        isShuffleEnabled: session.isShuffleEnabled,
        repeatMode: session.repeatMode,
        contextLabel: session.contextLabel,
        clearError: true,
      );
      unawaited(_repository.setRepeatMode(session.repeatMode));
      _syncLyricsPosition(clampedPos);
      _syncMediaSessionItem(targetTrack, artUri: null);
      _syncMediaSessionState();
      _safeNotify();
      _hasRestoredSession = true;

      if (autoResumeIfWasPlaying && session.wasPlaying && !_manuallyPaused) {
        _restoredAwaitingEngineLoad = false;
        _state = _state.copyWith(
          status: PlaybackStatus.loading,
          clearError: true,
        );
        _syncMediaSessionState();
        _safeNotify();
        await _startTrackWithRecovery(
          track: targetTrack,
          loadToken: restoreToken,
          resumePosition: clampedPos,
          allowUrlRefresh: targetTrack.isJamendo || targetTrack.isAudius,
        );
      }
      return true;
    } catch (e) {
      AppLogger.warning(
        'Playback session restoration failed safely: ${e.runtimeType}',
        tag: 'PlayerProvider',
      );
      _hasRestoredSession = true;
      return false;
    } finally {
      _isRestoringSession = false;
    }
  }

  Future<bool> _isLocalTrackAccessible(TrackModel track) async {
    if (!track.isLocal) return true;
    if (verifyLocalTrackAccessible != null) {
      try {
        return await verifyLocalTrackAccessible!(track.id);
      } catch (_) {
        return false;
      }
    }
    final uri = AudioPlayerService.resolveAudioUri(track.audioUrl);
    if (uri == null) return false;
    if (uri.scheme == 'file') {
      return File.fromUri(uri).existsSync();
    }
    return uri.scheme == 'content';
  }

  Future<int?> _findNextAccessibleIndex(
    List<TrackModel> queue, {
    required int startIndex,
  }) async {
    for (var offset = 1; offset < queue.length; offset++) {
      final idx = (startIndex + offset) % queue.length;
      if (await _isLocalTrackAccessible(queue[idx])) {
        return idx;
      }
    }
    return null;
  }

  /// Starts playback of [track] with controlled single-retry recovery for
  /// expired Jamendo stream URLs (`GET /api/v1/music/online/track/<id>`) and
  /// network-interruption state preservation.
  Future<void> _startTrackWithRecovery({
    required TrackModel track,
    required int loadToken,
    required Duration resumePosition,
    required bool allowUrlRefresh,
  }) async {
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
      if (loadToken != _loadToken || _isDisposed) return;

      unawaited(
        _resolveAndPublishArtwork(
          track: track,
          loadToken: loadToken,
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
      if (loadToken != _loadToken || _isDisposed) return;

      // Respect manual pause if the user paused while loading/recovering.
      if (_manuallyPaused) {
        await _repository.pausePlayback();
        return;
      }

      unawaited(_syncEqualizerToEngine());

      final effectiveDuration =
          (decodedDuration != null && decodedDuration > Duration.zero)
          ? decodedDuration
          : track.duration;
      var effectivePosition = Duration.zero;
      if (resumePosition > Duration.zero) {
        final clampedSeek =
            (effectiveDuration > Duration.zero &&
                resumePosition > effectiveDuration)
            ? effectiveDuration
            : resumePosition;
        try {
          await _repository.seekTo(clampedSeek);
          effectivePosition = clampedSeek;
        } catch (_) {
          // Best-effort position restore; keep playback alive.
        }
        if (loadToken != _loadToken || _isDisposed) return;
      }

      _clearPendingNetworkRecovery();
      _state = _state.copyWith(
        currentTrack: track,
        status: PlaybackStatus.playing,
        position: effectivePosition,
        duration: effectiveDuration,
        clearError: true,
      );
      _syncLyricsPosition(effectivePosition);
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
      _schedulePersistSession();

      if (track.isLocal &&
          effectiveDuration > Duration.zero &&
          onLocalDurationDecoded != null) {
        unawaited(onLocalDurationDecoded!(track.id, effectiveDuration));
      }

      if (track.isLocal &&
          onLocalTrackStarted != null &&
          _lastRecordedLocalPlayToken != loadToken) {
        _lastRecordedLocalPlayToken = loadToken;
        unawaited(onLocalTrackStarted!(track.id));
      }

      if (!track.isLocal && accessToken != null && accessToken.isNotEmpty) {
        unawaited(
          _recordPlayBestEffort(trackId: track.id, accessToken: accessToken),
        );
      }
    } catch (e) {
      if (loadToken != _loadToken || _isDisposed) return;

      // 1. Controlled single-retry recovery for expired/invalid Jamendo or Audius URLs.
      if (allowUrlRefresh &&
          (track.isJamendo || track.isAudius) &&
          !_manuallyPaused &&
          _isRecoverableExpiredUrlError(e)) {
        final refreshedTrack = track.isAudius
            ? await _refreshAudiusTrack(track: track, loadToken: loadToken)
            : await _refreshJamendoTrack(track: track, loadToken: loadToken);
        if (loadToken != _loadToken || _isDisposed || _manuallyPaused) return;
        if (refreshedTrack != null) {
          _state = _state.copyWith(
            currentTrack: refreshedTrack,
            status: PlaybackStatus.loading,
            clearError: true,
          );
          _syncMediaSessionState();
          _safeNotify();
          await _startTrackWithRecovery(
            track: refreshedTrack,
            loadToken: loadToken,
            resumePosition: resumePosition,
            allowUrlRefresh: false,
          );
          return;
        }
      }

      // 2. Network disconnect preservation for online tracks only (never local).
      if (!track.isLocal && !_manuallyPaused && _isNetworkInterruptionError(e)) {
        _pendingNetworkRecoveryTrack = track;
        _pendingRecoveryPosition = resumePosition > Duration.zero
            ? resumePosition
            : _state.position;
        const offlineMsg =
            'Connection lost. Playback will resume when internet returns, or tap Retry.';
        AppLogger.warning(
          'Online playback interrupted by network loss (trackId=${track.id}, '
          'savedPos=${_pendingRecoveryPosition.inSeconds}s)',
          tag: 'PlayerProvider',
        );
        _state = _state.copyWith(
          status: PlaybackStatus.error,
          errorMessage: offlineMsg,
        );
        _syncMediaSessionState();
        _safeNotify();
        return;
      }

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

  /// Resolves a fresh, ephemeral Audius stream URL on demand via the backend
  /// (`GET /api/v1/music/online/audius/tracks/<id>/stream?format=json`) when
  /// playback encounters a recoverable stream error. Never persists temporary
  /// CDN URLs to storage.
  Future<TrackModel?> _refreshAudiusTrack({
    required TrackModel track,
    required int loadToken,
  }) async {
    try {
      final rawId =
          (track.sourceTrackId != null && track.sourceTrackId!.trim().isNotEmpty)
          ? track.sourceTrackId!.trim()
          : track.id.replaceFirst('audius_', '').trim();
      if (rawId.isEmpty) return null;
      final resolvedUrl = await _onlineMusicService.resolveAudiusStreamUrl(
        rawId,
      );
      if (loadToken != _loadToken || _isDisposed || resolvedUrl == null) {
        return null;
      }
      final uri = Uri.tryParse(resolvedUrl.trim());
      if (uri == null || !StreamSecurityPolicy.isValidAudiusStreamUri(uri)) {
        return null;
      }
      return TrackModel(
        id: track.id,
        title: track.title,
        artistId: track.artistId,
        artistName: track.artistName,
        albumId: track.albumId,
        albumTitle: track.albumTitle,
        audioUrl: resolvedUrl.trim(),
        artworkUrl: track.artworkUrl,
        durationSeconds: track.durationSeconds,
        language: track.language,
        sourceType: track.sourceType,
        sourceTrackId: rawId,
        genre: track.genre,
        releaseDate: track.releaseDate,
        licenseName: track.licenseName,
        licenseUrl: track.licenseUrl,
        shareUrl: track.shareUrl,
        attributionText: track.attributionText,
        trackNumber: track.trackNumber,
        importedAt: track.importedAt,
      );
    } catch (e) {
      AppLogger.warning(
        'Audius stream URL resolution failed for trackId=${track.id}: ${e.runtimeType}',
        tag: 'PlayerProvider',
      );
      return null;
    }
  }

  /// Fetches fresh track metadata via `GET /api/v1/music/online/track/<id>` and
  /// validates track ID, source, and HTTPS Jamendo stream URL before returning
  /// an updated [TrackModel].
  Future<TrackModel?> _refreshJamendoTrack({
    required TrackModel track,
    required int loadToken,
  }) async {
    try {
      final rawId = track.id.replaceFirst('jamendo_', '').trim();
      if (rawId.isEmpty) return null;
      final fresh = await _onlineMusicService.getTrackDetails(rawId);
      if (loadToken != _loadToken || _isDisposed || fresh == null) return null;
      if (fresh.id != rawId || fresh.source.toLowerCase() != 'jamendo') {
        return null;
      }
      final uri = Uri.tryParse(fresh.audioUrl.trim());
      if (uri == null || !StreamSecurityPolicy.isValidJamendoStreamUri(uri)) {
        return null;
      }
      return TrackModel(
        id: track.id,
        title: track.title,
        artistId: track.artistId,
        artistName: track.artistName,
        albumId: track.albumId,
        albumTitle: track.albumTitle,
        audioUrl: fresh.audioUrl.trim(),
        artworkUrl: (fresh.albumImage != null && fresh.albumImage!.isNotEmpty)
            ? fresh.albumImage
            : track.artworkUrl,
        durationSeconds: track.durationSeconds > 0
            ? track.durationSeconds
            : fresh.durationSeconds,
        language: track.language,
        sourceType: track.sourceType,
        sourceTrackId: track.sourceTrackId ?? fresh.effectiveSourceTrackId,
        genre: track.genre ?? fresh.genre,
        releaseDate: track.releaseDate ?? fresh.releaseDate,
        licenseName: track.licenseName ?? fresh.licenseName,
        licenseUrl: track.licenseUrl ?? fresh.licenseUrl,
        shareUrl: track.shareUrl ?? fresh.shareUrl,
        attributionText: track.attributionText ?? fresh.attributionText,
        trackNumber: track.trackNumber,
        importedAt: track.importedAt,
      );
    } catch (e) {
      AppLogger.warning(
        'Expired Jamendo URL refresh failed for trackId=${track.id}: ${e.runtimeType}',
        tag: 'PlayerProvider',
      );
      return null;
    }
  }

  static bool _isRecoverableExpiredUrlError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('403') ||
        text.contains('404') ||
        text.contains('410') ||
        text.contains('expired') ||
        text.contains('source error') ||
        text.contains('invalid response code');
  }

  static bool _isNetworkInterruptionError(Object error) {
    if (error is SocketException ||
        error is TimeoutException ||
        error is HttpException) {
      return true;
    }
    final text = error.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('network is unreachable') ||
        text.contains('connection closed') ||
        text.contains('connection reset') ||
        text.contains('connection aborted') ||
        text.contains('timed out') ||
        text.contains('no internet') ||
        text.contains('offline');
  }

  void _clearPendingNetworkRecovery() {
    _pendingNetworkRecoveryTrack = null;
    _pendingRecoveryPosition = Duration.zero;
  }

  void _bindConnectivityEvents() {
    _connectivitySub = _connectivityService.onConnectivityChanged.listen((
      isOnline,
    ) {
      if (isOnline) {
        unawaited(_recoverPendingOnlineTrack());
      }
    });
  }

  /// Called on app resume (or explicit connectivity signal) to check whether
  /// connectivity has returned and recover an interrupted online stream.
  Future<void> onNetworkPossiblyRestored() async {
    if (_isDisposed ||
        _manuallyPaused ||
        _pendingNetworkRecoveryTrack == null) {
      return;
    }
    final online = await _connectivityService.checkAndNotify();
    if (online) {
      await _recoverPendingOnlineTrack();
    }
  }

  Future<void> _recoverPendingOnlineTrack() async {
    if (_isDisposed || _manuallyPaused || _isRecoveringNetwork) return;
    final pending = _pendingNetworkRecoveryTrack;
    final active = _state.currentTrack;
    if (pending == null ||
        pending.isLocal ||
        active == null ||
        active.id != pending.id) {
      _clearPendingNetworkRecovery();
      return;
    }

    _isRecoveringNetwork = true;
    final resumePos = _pendingRecoveryPosition;
    final token = ++_loadToken;
    _state = _state.copyWith(
      status: PlaybackStatus.loading,
      clearError: true,
    );
    _syncMediaSessionState();
    _safeNotify();

    try {
      await _startTrackWithRecovery(
        track: pending,
        loadToken: token,
        resumePosition: resumePos,
        allowUrlRefresh: pending.isJamendo || pending.isAudius,
      );
    } finally {
      _isRecoveringNetwork = false;
    }
  }

  /// Resumes the paused track (or replays the active track if idle/completed).
  Future<void> resume() async {
    final track = _state.currentTrack;
    if (track == null) return;
    _manuallyPaused = false;
    if (_restoredAwaitingEngineLoad ||
        _state.status == PlaybackStatus.completed ||
        _state.status == PlaybackStatus.error ||
        _state.status == PlaybackStatus.idle) {
      final wasRestored = _restoredAwaitingEngineLoad;
      _restoredAwaitingEngineLoad = false;
      final resumePos = (wasRestored || _state.status == PlaybackStatus.error)
          ? (_pendingRecoveryPosition > Duration.zero
                ? _pendingRecoveryPosition
                : _state.position)
          : Duration.zero;
      final token = ++_loadToken;
      _clearPendingNetworkRecovery();
      _state = _state.copyWith(
        status: PlaybackStatus.loading,
        clearError: true,
      );
      _syncMediaSessionState();
      _safeNotify();
      await _startTrackWithRecovery(
        track: track,
        loadToken: token,
        resumePosition: resumePos,
        allowUrlRefresh: track.isJamendo || track.isAudius,
      );
      return;
    }
    try {
      await _repository.resumePlayback();
      _state = _state.copyWith(
        status: PlaybackStatus.playing,
        clearError: true,
      );
      _lyricsProvider?.onPlaybackStatusChanged(PlaybackStatus.playing);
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
    _manuallyPaused = true;
    _clearPendingNetworkRecovery();
    try {
      await _repository.pausePlayback();
      _state = _state.copyWith(status: PlaybackStatus.paused);
      _lyricsProvider?.onPlaybackStatusChanged(PlaybackStatus.paused);
      _syncMediaSessionState();
      _safeNotify();
      unawaited(persistSessionNow());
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
    _syncLyricsPosition(clamped, isSeek: true);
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
    _schedulePersistSession();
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
    _schedulePersistSession();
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
    _loadToken++;
    _manuallyPaused = false;
    _restoredAwaitingEngineLoad = false;
    _clearPendingNetworkRecovery();
    _queueProvider?.clearQueue();
    await _repository.stopPlayback();
    await _sessionStorage.clearSession();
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
  /// position to Android's `MediaSession` (called on app lifecycle transitions
  /// and after returning from Android notification settings).
  ///
  /// Never restarts playback, mutates the queue, or creates a new player.
  void syncMediaSessionNow({bool refreshArtworkIfMissing = false}) {
    if (_isDisposed) return;
    final track = _state.currentTrack;
    if (track == null) return;
    _activeMediaTrackId = track.id;
    _syncMediaSessionItem(track, artUri: _activeMediaArtUri);
    _syncMediaSessionState();
    if (refreshArtworkIfMissing && _activeMediaArtUri == null) {
      final token = _loadToken;
      unawaited(
        _readTokenSafely().then((accessToken) {
          if (_isDisposed || token != _loadToken) return null;
          return _resolveAndPublishArtwork(
            track: track,
            loadToken: token,
            accessToken: track.isLocal ? null : accessToken,
          );
        }),
      );
    }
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
      _persistPositionThrottled();
      if (_positionNotifier.value != position) {
        _positionNotifier.value = position;
      }
    });

    _bufferedSub = _repository.bufferedPositionStream.listen((buffered) {
      if (_isDisposed || _state.currentTrack == null) return;
      _state = _state.copyWith(bufferedPosition: buffered);
      if (_bufferedPositionNotifier.value != buffered) {
        _bufferedPositionNotifier.value = buffered;
      }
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
      _lyricsProvider?.onPlaybackStatusChanged(status);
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
        _lyricsProvider?.onPlaybackStatusChanged(PlaybackStatus.completed);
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

  void _syncLyricsPosition(Duration position, {bool isSeek = false}) {
    final lyricsProv = _lyricsProvider;
    final track = _state.currentTrack;
    if (lyricsProv == null || track == null) return;
    final lyrics = lyricsProv.lyrics;
    if (lyrics == null || lyrics.trackId != track.id || lyrics.lines.isEmpty) {
      return;
    }
    lyricsProv.syncToPosition(position, isSeek: isSeek);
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
    try {
      final queueTracks = _queueProvider?.queue ?? <TrackModel>[track];
      bridge.syncMediaItem(
        track: track,
        queueTracks: queueTracks,
        artUri: artUri,
        durationOverride: durationOverride ??
            (_state.duration > Duration.zero ? _state.duration : null),
      );
    } catch (e) {
      AppLogger.warning(
        'Non-fatal MediaSession item sync failure: $e',
        tag: 'PlayerProvider',
      );
    }
  }

  void _syncMediaSessionState() {
    final bridge = _mediaBridge;
    if (bridge == null || _isDisposed) return;
    try {
      final queueIndex = _queueProvider?.currentIndex;
      bridge.syncPlaybackState(
        state: _state,
        hasNext: hasNext,
        hasPrevious: hasPrevious,
        queueIndex: (queueIndex != null && queueIndex >= 0) ? queueIndex : null,
      );
    } catch (e) {
      AppLogger.warning(
        'Non-fatal MediaSession state sync failure: $e',
        tag: 'PlayerProvider',
      );
    }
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
      if (_positionNotifier.value != _state.position) {
        _positionNotifier.value = _state.position;
      }
      if (_bufferedPositionNotifier.value != _state.bufferedPosition) {
        _bufferedPositionNotifier.value = _state.bufferedPosition;
      }
      _syncVisualizerState();
      notifyListeners();
    }
  }

  void _persistPositionThrottled() {
    if (_isDisposed || _state.status != PlaybackStatus.playing) return;
    final now = DateTime.now().toUtc();
    final last = _lastPositionPersistedAt;
    if (last == null || now.difference(last) >= _positionPersistInterval) {
      _lastPositionPersistedAt = now;
      unawaited(persistSessionNow());
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _persistDebounce?.cancel();
    _persistDebounce = null;
    _queueProvider?.removeListener(_onQueueChanged);
    unawaited(_visualizerService.dispose());
    _mediaBridge?.unbindCallbacks();
    _audioSettingsProvider?.removeListener(_onAudioSettingsChanged);
    unawaited(_positionSub?.cancel());
    unawaited(_bufferedSub?.cancel());
    unawaited(_durationSub?.cancel());
    unawaited(_statusSub?.cancel());
    unawaited(_completedSub?.cancel());
    unawaited(_connectivitySub?.cancel());
    if (_ownsConnectivityService) {
      unawaited(_connectivityService.dispose());
    }
    _positionNotifier.dispose();
    _bufferedPositionNotifier.dispose();
    unawaited(_repository.dispose());
    super.dispose();
  }
}
