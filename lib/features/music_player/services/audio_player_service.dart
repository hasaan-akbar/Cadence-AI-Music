import 'dart:async';
import 'dart:io' show File, FileSystemException, Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' as ja;

import '../../../core/constants/api_constants.dart';
import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../models/track_model.dart';
import 'stream_security_policy.dart';

/// Capability snapshot describing the real platform DSP equalizer attached to
/// [AudioPlayerService] (SRS FR-AUDIO-02, Screen 15, §12.48).
class EqualizerCapabilities {
  const EqualizerCapabilities({
    required this.isHardwareEqualizerSupported,
    required this.isActivated,
    required this.minDecibels,
    required this.maxDecibels,
    required this.centerFrequenciesHz,
    required this.engineLabel,
  });

  static const List<double> defaultBandFrequenciesHz = <double>[
    60,
    230,
    910,
    3600,
    14000,
  ];

  final bool isHardwareEqualizerSupported;
  final bool isActivated;
  final double minDecibels;
  final double maxDecibels;
  final List<double> centerFrequenciesHz;
  final String engineLabel;

  static String formatFrequencyLabel(double hz) {
    if (hz >= 1000) {
      final khz = hz / 1000.0;
      final rounded = (khz * 10).round() / 10.0;
      return rounded == rounded.roundToDouble()
          ? '${rounded.round()}kHz'
          : '${rounded.toStringAsFixed(1)}kHz';
    }
    return '${hz.round()}Hz';
  }
}

/// Low-level service wrapping `just_audio` for real platform audio decoding,
/// transport controls, seeking, looping, volume, live playback streams, and
/// Android `AudioPipeline` hardware DSP equalization (SRS FR-PLAY-01..08,
/// FR-AUDIO-02). Never simulates progress with timers.
class AudioPlayerService {
  AudioPlayerService({ja.AudioPlayer Function()? playerFactory})
    : _playerFactory = playerFactory,
      _hasCustomFactory = playerFactory != null;

  final ja.AudioPlayer Function()? _playerFactory;
  final bool _hasCustomFactory;
  ja.AudioPlayer? _engine;
  ja.AndroidEqualizer? _androidEqualizer;
  ja.AndroidLoudnessEnhancer? _androidLoudnessEnhancer;
  ja.AndroidEqualizerParameters? _androidEqualizerParams;
  bool _engineUnavailable = false;
  bool _isDisposed = false;

  bool _pendingEqEnabled = false;
  List<double> _pendingEqBands = const <double>[0, 0, 0, 0, 0];
  double _pendingEqPreampDb = 0.0;

  static bool get _isNativeJustAudioPlatform {
    if (kIsWeb) return true;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  static bool get _supportsAndroidAudioEffects {
    if (kIsWeb) return false;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    return Platform.isAndroid;
  }

  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _bufferedPositionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();
  final StreamController<PlaybackStatus> _statusController =
      StreamController<PlaybackStatus>.broadcast();
  final StreamController<void> _completedController =
      StreamController<void>.broadcast();
  final StreamController<int?> _audioSessionIdController =
      StreamController<int?>.broadcast();
  int? _currentAudioSessionId;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _bufferedSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<ja.PlayerState>? _playerStateSub;
  StreamSubscription<int?>? _audioSessionIdSub;

  /// Real playback position stream emitted by the audio engine.
  Stream<Duration> get positionStream => _positionController.stream;

  /// Real buffered position stream emitted by the audio engine.
  Stream<Duration> get bufferedPositionStream =>
      _bufferedPositionController.stream;

  /// Real track duration stream emitted when metadata is decoded.
  Stream<Duration> get durationStream => _durationController.stream;

  /// Real playback lifecycle status stream derived from `just_audio`.
  Stream<PlaybackStatus> get statusStream => _statusController.stream;

  /// Emits when the active track finishes playback naturally.
  Stream<void> get completedStream => _completedController.stream;

  /// Emits the Android AudioSession ID managed by `just_audio` whenever it
  /// becomes available or changes across tracks.
  Stream<int?> get androidAudioSessionIdStream =>
      _audioSessionIdController.stream;

  /// Latest known Android AudioSession ID from `just_audio` (null if unavailable).
  int? get currentAudioSessionId => _currentAudioSessionId;

  /// Whether the native audio engine plugin is available on this platform.
  bool get isEngineAvailable => !_engineUnavailable;

  /// Real-time hardware DSP equalizer capability snapshot for the current device.
  EqualizerCapabilities get equalizerCapabilities {
    final supported = _supportsAndroidAudioEffects && !_engineUnavailable;
    final params = _androidEqualizerParams;
    if (!supported) {
      return const EqualizerCapabilities(
        isHardwareEqualizerSupported: false,
        isActivated: false,
        minDecibels: -12.0,
        maxDecibels: 12.0,
        centerFrequenciesHz: EqualizerCapabilities.defaultBandFrequenciesHz,
        engineLabel: 'Hardware Equalizer Unavailable on This Platform',
      );
    }
    if (params != null && params.bands.isNotEmpty) {
      return EqualizerCapabilities(
        isHardwareEqualizerSupported: true,
        isActivated: true,
        minDecibels: params.minDecibels,
        maxDecibels: params.maxDecibels,
        centerFrequenciesHz: params.bands
            .map((b) => b.centerFrequency)
            .toList(growable: false),
        engineLabel:
            'Android AudioEffect Equalizer (${params.bands.length}-Band)',
      );
    }
    return const EqualizerCapabilities(
      isHardwareEqualizerSupported: true,
      isActivated: false,
      minDecibels: -12.0,
      maxDecibels: 12.0,
      centerFrequenciesHz: EqualizerCapabilities.defaultBandFrequenciesHz,
      engineLabel: 'Android AudioEffect Equalizer (Ready on Playback)',
    );
  }

  /// Applies real-time equalizer enable state, per-band dB gains, and loudness
  /// enhancer preamp gain directly to `just_audio`'s `AudioPipeline`.
  Future<void> applyEqualizer({
    required bool enabled,
    required List<double> bandGainsDb,
    double preampDb = 0.0,
  }) async {
    _pendingEqEnabled = enabled;
    _pendingEqBands = List<double>.unmodifiable(bandGainsDb);
    _pendingEqPreampDb = preampDb.clamp(0.0, 6.0);

    if (!_supportsAndroidAudioEffects || _engineUnavailable) return;
    _ensureEngine();

    final eq = _androidEqualizer;
    final loudness = _androidLoudnessEnhancer;
    if (eq == null) return;

    try {
      await eq.setEnabled(enabled);
      final params = _androidEqualizerParams;
      if (params != null && params.bands.isNotEmpty) {
        await _applyBandsToHardware(params, bandGainsDb);
      }
      if (loudness != null) {
        final effectivePreamp = enabled ? _pendingEqPreampDb : 0.0;
        await loudness.setEnabled(effectivePreamp > 0.0);
        await loudness.setTargetGain(effectivePreamp);
      }
    } on MissingPluginException {
      _engineUnavailable = true;
    } on PlatformException {
      // Device AudioEffect driver rejected an update; preserve playback stability.
    }
  }

  Future<void> _applyBandsToHardware(
    ja.AndroidEqualizerParameters params,
    List<double> gainsDb,
  ) async {
    final hardwareBands = params.bands;
    if (hardwareBands.isEmpty || gainsDb.isEmpty) return;

    for (var i = 0; i < hardwareBands.length; i++) {
      // Map normalized 5-band array proportionally when device exposes != 5 bands.
      final sourceIndex = hardwareBands.length == gainsDb.length
          ? i
          : ((i / (hardwareBands.length - 1).clamp(1, 100)) *
                    (gainsDb.length - 1))
                .round()
                .clamp(0, gainsDb.length - 1);
      final targetGain = gainsDb[sourceIndex].clamp(
        params.minDecibels,
        params.maxDecibels,
      );
      await hardwareBands[i].setGain(targetGain);
    }
  }

  Future<void> _hydrateAndApplyAndroidEqualizer() async {
    final eq = _androidEqualizer;
    if (!_supportsAndroidAudioEffects || eq == null || _engineUnavailable) {
      return;
    }
    try {
      final params = await eq.parameters;
      _androidEqualizerParams = params;
      await applyEqualizer(
        enabled: _pendingEqEnabled,
        bandGainsDb: _pendingEqBands,
        preampDb: _pendingEqPreampDb,
      );
    } on MissingPluginException {
      _engineUnavailable = true;
    } on PlatformException {
      // Ignore if AudioEffect session parameters are temporarily unavailable.
    }
  }

  /// Resolves relative backend media paths (e.g. `/api/v1/media/<id>/stream`),
  /// absolute `http(s)://` URLs, Android SAF `content://` URIs, and offline
  /// local `file://` / filesystem paths into URIs for `just_audio`
  /// (SRS FR-PLAY-01, NFR-REL-03).
  static Uri? resolveAudioUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('content://') || trimmed.startsWith('file://')) {
      return Uri.tryParse(trimmed);
    }
    if (trimmed.startsWith('/api/') ||
        trimmed.startsWith('/ai/') ||
        trimmed.startsWith('/health')) {
      var base = ApiConstants.baseUrl.trim();
      while (base.endsWith('/')) {
        base = base.substring(0, base.length - 1);
      }
      if (base.endsWith('/api/v1') && trimmed.startsWith('/api/v1/')) {
        base = base.substring(0, base.length - '/api/v1'.length);
      }
      return Uri.tryParse('$base$trimmed');
    }
    if (trimmed.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(trimmed)) {
      return Uri.file(trimmed);
    }
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || !parsed.hasScheme) return null;
    return parsed;
  }

  ja.AudioPlayer? _ensureEngine() {
    if (_isDisposed || _engineUnavailable) return null;
    if (_engine != null) return _engine;
    if (!_hasCustomFactory && !_isNativeJustAudioPlatform) {
      _engineUnavailable = true;
      return null;
    }
    try {
      late final ja.AudioPlayer engine;
      if (_playerFactory != null) {
        engine = _playerFactory();
      } else if (_supportsAndroidAudioEffects) {
        final equalizer = ja.AndroidEqualizer();
        final loudness = ja.AndroidLoudnessEnhancer();
        _androidEqualizer = equalizer;
        _androidLoudnessEnhancer = loudness;
        engine = ja.AudioPlayer(
          audioPipeline: ja.AudioPipeline(
            androidAudioEffects: <ja.AndroidAudioEffect>[equalizer, loudness],
          ),
        );
      } else {
        engine = ja.AudioPlayer();
      }
      _engine = engine;
      _positionSub = engine.positionStream.listen((pos) {
        if (!_positionController.isClosed) _positionController.add(pos);
      });
      _bufferedSub = engine.bufferedPositionStream.listen((buf) {
        if (!_bufferedPositionController.isClosed) {
          _bufferedPositionController.add(buf);
        }
      });
      _durationSub = engine.durationStream.listen((dur) {
        if (dur != null && !_durationController.isClosed) {
          _durationController.add(dur);
        }
      });
      _audioSessionIdSub = engine.androidAudioSessionIdStream.listen((id) {
        _currentAudioSessionId = id;
        if (!_audioSessionIdController.isClosed) {
          _audioSessionIdController.add(id);
        }
      });
      _playerStateSub = engine.playerStateStream.listen((state) {
        final mapped = _mapPlayerState(state);
        if (!_statusController.isClosed) {
          _statusController.add(mapped);
        }
        if (state.processingState == ja.ProcessingState.completed &&
            !_completedController.isClosed) {
          _completedController.add(null);
        }
      });
      return engine;
    } on MissingPluginException {
      _engineUnavailable = true;
      return null;
    }
  }

  Future<Duration?> loadTrack(
    TrackModel track, {
    Map<String, String>? headers,
  }) async {
    final uri = resolveAudioUri(track.audioUrl);
    if (uri == null) {
      throw FormatException(
        track.isLocal
            ? 'This local audio file reference is invalid.'
            : 'Track does not have a playable audio URL.',
      );
    }

    final isLocalUri = uri.scheme == 'file' || uri.scheme == 'content';
    StreamSecurityPolicy.validateStreamUri(
      uri,
      isLocal: track.isLocal || isLocalUri,
      isJamendo: track.isJamendo,
      isAudius: track.isAudius,
    );

    if (!kIsWeb && uri.scheme == 'file') {
      final file = File.fromUri(uri);
      if (!file.existsSync()) {
        throw FileSystemException(
          'Local audio file not found on device.',
          file.path,
        );
      }
    }

    final engine = _ensureEngine();
    if (engine == null) return track.duration;

    try {
      // Defense-in-depth: strip any private auth headers for local URIs and
      // any external host not strictly matching the trusted Cadence backend.
      final effectiveHeaders = (isLocalUri || track.isLocal)
          ? null
          : StreamSecurityPolicy.filterHeadersForUri(uri, headers);
      final source = ja.AudioSource.uri(uri, headers: effectiveHeaders);
      final duration = await engine.setAudioSource(source);
      if (duration != null && !_durationController.isClosed) {
        _durationController.add(duration);
      }
      unawaited(_hydrateAndApplyAndroidEqualizer());
      return duration ?? track.duration;
    } on MissingPluginException {
      _engineUnavailable = true;
      return track.duration;
    }
  }

  Future<void> play() async {
    final engine = _ensureEngine();
    if (engine == null) return;
    try {
      // `just_audio`'s play() resolves when playback completes/pauses, so we
      // kick off playback and observe real status via playerStateStream.
      unawaited(engine.play());
    } on MissingPluginException {
      _engineUnavailable = true;
    }
  }

  Future<void> pause() async {
    final engine = _engine;
    if (engine == null || _engineUnavailable) return;
    try {
      await engine.pause();
    } on MissingPluginException {
      _engineUnavailable = true;
    }
  }

  Future<void> seek(Duration position) async {
    final clamped = position.isNegative ? Duration.zero : position;
    final engine = _engine;
    if (engine == null || _engineUnavailable) {
      if (!_positionController.isClosed) {
        _positionController.add(clamped);
      }
      return;
    }
    try {
      await engine.seek(clamped);
    } on MissingPluginException {
      _engineUnavailable = true;
    }
  }

  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    final engine = _engine;
    if (engine == null || _engineUnavailable) return;
    try {
      await engine.setVolume(clamped);
    } on MissingPluginException {
      _engineUnavailable = true;
    }
  }

  Future<void> setLoopMode(PlayerRepeatMode mode) async {
    final engine = _engine;
    if (engine == null || _engineUnavailable) return;
    try {
      final loopMode = mode == PlayerRepeatMode.one
          ? ja.LoopMode.one
          : ja.LoopMode.off;
      await engine.setLoopMode(loopMode);
    } on MissingPluginException {
      _engineUnavailable = true;
    }
  }

  Future<void> stop() async {
    final engine = _engine;
    if (engine == null || _engineUnavailable) return;
    try {
      await engine.stop();
    } on MissingPluginException {
      _engineUnavailable = true;
    }
  }

  Future<void> dispose() async {
    _isDisposed = true;
    await _positionSub?.cancel();
    await _bufferedSub?.cancel();
    await _durationSub?.cancel();
    await _playerStateSub?.cancel();
    await _audioSessionIdSub?.cancel();
    try {
      await _engine?.dispose();
    } on MissingPluginException {
      // Ignore during headless test teardown.
    }
    _engine = null;
    await _positionController.close();
    await _bufferedPositionController.close();
    await _durationController.close();
    await _statusController.close();
    await _completedController.close();
    await _audioSessionIdController.close();
  }

  PlaybackStatus _mapPlayerState(ja.PlayerState state) {
    switch (state.processingState) {
      case ja.ProcessingState.idle:
        return PlaybackStatus.idle;
      case ja.ProcessingState.loading:
        return PlaybackStatus.loading;
      case ja.ProcessingState.buffering:
        return PlaybackStatus.buffering;
      case ja.ProcessingState.completed:
        return PlaybackStatus.completed;
      case ja.ProcessingState.ready:
        return state.playing ? PlaybackStatus.playing : PlaybackStatus.paused;
    }
  }
}
