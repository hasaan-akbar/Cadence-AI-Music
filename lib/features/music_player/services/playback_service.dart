import 'dart:async';

import '../../../core/utils/logger.dart';
import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../models/track_model.dart';
import 'audio_player_service.dart';
import 'audio_session_service.dart';

/// Coordinates platform audio session focus/interruptions with the real
/// [AudioPlayerService] engine lifecycle (SRS FR-PLAY-01..08).
class PlaybackService {
  PlaybackService({
    AudioPlayerService? audioPlayerService,
    AudioSessionService? audioSessionService,
  }) : _audioPlayerService = audioPlayerService ?? AudioPlayerService(),
       _audioSessionService = audioSessionService ?? AudioSessionService() {
    _bindSessionEvents();
  }

  final AudioPlayerService _audioPlayerService;
  final AudioSessionService _audioSessionService;

  StreamSubscription<void>? _noisySub;
  StreamSubscription<AudioFocusInterruption>? _interruptionSub;
  StreamSubscription<PlaybackStatus>? _statusSub;
  double _lastVolume = 1.0;
  bool _isPlaying = false;
  bool _wasDucked = false;
  bool _pausedByInterruption = false;

  AudioPlayerService get player => _audioPlayerService;
  AudioSessionService get session => _audioSessionService;

  Stream<Duration> get positionStream => _audioPlayerService.positionStream;
  Stream<Duration> get bufferedPositionStream =>
      _audioPlayerService.bufferedPositionStream;
  Stream<Duration> get durationStream => _audioPlayerService.durationStream;
  Stream<PlaybackStatus> get statusStream => _audioPlayerService.statusStream;
  Stream<void> get completedStream => _audioPlayerService.completedStream;
  Stream<int?> get androidAudioSessionIdStream =>
      _audioPlayerService.androidAudioSessionIdStream;
  int? get currentAudioSessionId => _audioPlayerService.currentAudioSessionId;

  Future<Duration?> loadAndPlay(
    TrackModel track, {
    Map<String, String>? headers,
    required double volume,
    required PlayerRepeatMode repeatMode,
  }) async {
    _lastVolume = volume.clamp(0.0, 1.0);
    _wasDucked = false;
    _pausedByInterruption = false;
    await _audioSessionService.configureAudioSession();
    final duration = await _audioPlayerService.loadTrack(
      track,
      headers: headers,
    );
    await _audioPlayerService.setVolume(_lastVolume);
    await _audioPlayerService.setLoopMode(repeatMode);
    _isPlaying = true;
    await _audioPlayerService.play();
    return duration;
  }

  Future<void> resume() async {
    _pausedByInterruption = false;
    _isPlaying = true;
    await _audioSessionService.configureAudioSession();
    await _audioPlayerService.play();
  }

  Future<void> pause() async {
    _pausedByInterruption = false;
    _isPlaying = false;
    await _audioPlayerService.pause();
  }

  Future<void> seek(Duration position) => _audioPlayerService.seek(position);

  Future<void> setVolume(double volume) async {
    _lastVolume = volume.clamp(0.0, 1.0);
    _wasDucked = false;
    await _audioPlayerService.setVolume(_lastVolume);
  }

  Future<void> setLoopMode(PlayerRepeatMode mode) =>
      _audioPlayerService.setLoopMode(mode);

  EqualizerCapabilities get equalizerCapabilities =>
      _audioPlayerService.equalizerCapabilities;

  Future<void> applyEqualizer({
    required bool enabled,
    required List<double> bandGainsDb,
    double preampDb = 0.0,
  }) {
    return _audioPlayerService.applyEqualizer(
      enabled: enabled,
      bandGainsDb: bandGainsDb,
      preampDb: preampDb,
    );
  }

  bool get isAudioSessionConfigured => _audioSessionService.isConfigured;
  bool get isAudioSessionPlatformSupported =>
      _audioSessionService.isPlatformSupported;

  Future<bool> reinitializeAudioSession() async {
    final active = await _audioSessionService.configureAudioSession();
    AppLogger.info(
      'Audio session re-initialization completed (active=$active)',
      tag: 'PlaybackService',
    );
    return active;
  }

  Future<void> stop() async {
    _pausedByInterruption = false;
    _isPlaying = false;
    await _audioPlayerService.stop();
    await _audioSessionService.deactivateAudioSession();
  }

  void _bindSessionEvents() {
    _statusSub = _audioPlayerService.statusStream.listen((status) {
      if (status == PlaybackStatus.playing) {
        _isPlaying = true;
      } else if (status == PlaybackStatus.paused ||
          status == PlaybackStatus.idle ||
          status == PlaybackStatus.completed ||
          status == PlaybackStatus.error) {
        _isPlaying = false;
      }
    });
    _noisySub = _audioSessionService.becomingNoisyStream.listen((_) {
      AppLogger.warning(
        'Audio output became noisy (device disconnected); pausing playback',
        tag: 'AudioSession',
      );
      _pausedByInterruption = false;
      _isPlaying = false;
      unawaited(_audioPlayerService.pause());
    });
    _interruptionSub = _audioSessionService.interruptionStream.listen((event) {
      AppLogger.info(
        'Audio focus interruption transition: ${event.name}',
        tag: 'AudioSession',
      );
      switch (event) {
        case AudioFocusInterruption.pause:
          // Only remember to auto-resume if playback was actually active when
          // the transient interruption (e.g. phone call) began.
          if (_isPlaying) {
            _pausedByInterruption = true;
            _isPlaying = false;
            unawaited(_audioPlayerService.pause());
          }
        case AudioFocusInterruption.permanentPause:
          // Permanent focus loss (e.g. another media app started): pause and
          // never auto-resume on its own.
          _pausedByInterruption = false;
          _isPlaying = false;
          unawaited(_audioPlayerService.pause());
        case AudioFocusInterruption.duck:
          _wasDucked = true;
          unawaited(
            _audioPlayerService.setVolume((_lastVolume * 0.25).clamp(0.0, 1.0)),
          );
        case AudioFocusInterruption.resume:
          if (_wasDucked) {
            _wasDucked = false;
            unawaited(_audioPlayerService.setVolume(_lastVolume));
          }
          if (_pausedByInterruption) {
            _pausedByInterruption = false;
            _isPlaying = true;
            unawaited(_audioPlayerService.play());
          }
      }
    });
  }

  Future<void> dispose() async {
    await _statusSub?.cancel();
    await _noisySub?.cancel();
    await _interruptionSub?.cancel();
    await _audioPlayerService.dispose();
    await _audioSessionService.dispose();
  }
}
