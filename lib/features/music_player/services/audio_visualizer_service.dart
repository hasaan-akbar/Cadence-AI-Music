import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, kIsWeb;
import 'package:flutter/services.dart';

import '../../../shared/enums/playback_status.dart';

/// Explicitly distinguishes real Android native FFT capture from the
/// playback-synchronized fallback animation.
enum VisualizerMode {
  /// Playback is stopped or idle; all bars are at rest.
  idle,

  /// Real frequency-band FFT magnitudes captured from Android's native
  /// `android.media.audiofx.Visualizer` attached to `just_audio`'s session.
  nativeFft,

  /// Playback-synchronized harmonic fallback used when `RECORD_AUDIO`
  /// permission is not granted or native capture is unavailable on the device.
  playbackFallback,
}

/// Platform contract for the native Android `Visualizer` bridge.
abstract interface class AudioVisualizerGateway {
  Future<bool> hasPermission();
  Future<bool> attach(int audioSessionId);
  Future<bool> setEnabled(bool enabled);
  Future<void> detach();
  Stream<List<double>> get fftBandStream;
}

/// Production Android [MethodChannel] + [EventChannel] gateway backed by
/// `AudioVisualizerChannelHandler.kt`.
class MethodChannelAudioVisualizerGateway implements AudioVisualizerGateway {
  const MethodChannelAudioVisualizerGateway({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methodChannel = methodChannel ?? const MethodChannel(methodChannelName),
       _eventChannel = eventChannel ?? const EventChannel(eventChannelName);

  static const String methodChannelName = 'com.cadence_ai/audio_visualizer';
  static const String eventChannelName =
      'com.cadence_ai/audio_visualizer_stream';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  bool get _isSupportedAndroid =>
      !kIsWeb &&
      !Platform.environment.containsKey('FLUTTER_TEST') &&
      Platform.isAndroid;

  @override
  Future<bool> hasPermission() async {
    if (!_isSupportedAndroid) return false;
    try {
      return await _methodChannel.invokeMethod<bool>('hasPermission') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> attach(int audioSessionId) async {
    if (!_isSupportedAndroid || audioSessionId <= 0) return false;
    try {
      final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
        'attach',
        <String, Object?>{'audioSessionId': audioSessionId},
      );
      return (result?['attached'] as bool?) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> setEnabled(bool enabled) async {
    if (!_isSupportedAndroid) return false;
    try {
      return await _methodChannel.invokeMethod<bool>(
            'setEnabled',
            <String, Object?>{'enabled': enabled},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> detach() async {
    if (!_isSupportedAndroid) return;
    try {
      await _methodChannel.invokeMethod<bool>('detach');
    } on MissingPluginException {
      // No-op on unsupported platforms.
    } on PlatformException {
      // Best-effort native release.
    }
  }

  @override
  Stream<List<double>> get fftBandStream {
    if (!_isSupportedAndroid) {
      return const Stream<List<double>>.empty();
    }
    return _eventChannel.receiveBroadcastStream().where((e) => e is List).map((
      event,
    ) {
      final raw = event as List<dynamic>;
      return raw
          .map((v) => v is num ? v.toDouble().clamp(0.0, 1.0) : 0.0)
          .toList(growable: false);
    });
  }
}

/// Centralized service managing real Android FFT capture (when permitted and
/// supported) and playback-synchronized fallback animation, exposing a
/// lightweight [ValueListenable] so visualizer widgets repaint in isolation.
class AudioVisualizerService {
  AudioVisualizerService({
    AudioVisualizerGateway? gateway,
    this.bandCount = 16,
  }) : _gateway = gateway ?? const MethodChannelAudioVisualizerGateway(),
       _bands = ValueNotifier<List<double>>(
         List<double>.filled(bandCount, 0.0, growable: false),
       );

  final AudioVisualizerGateway _gateway;
  final int bandCount;
  final ValueNotifier<List<double>> _bands;

  StreamSubscription<int?>? _sessionIdSub;
  StreamSubscription<List<double>>? _fftSub;
  Timer? _fallbackTimer;

  VisualizerMode _mode = VisualizerMode.idle;
  PlaybackStatus _playbackStatus = PlaybackStatus.idle;
  String? _activeTrackId;
  int? _currentAudioSessionId;
  int? _attachedSessionId;
  bool _inForeground = true;
  bool _isDisposed = false;
  double _fallbackPhase = 0.0;
  int _attachEpoch = 0;

  /// Lightweight listenable emitting normalized `[0.0, 1.0]` frequency bands.
  ValueListenable<List<double>> get bandsListenable => _bands;

  List<double> get currentBands => _bands.value;
  VisualizerMode get mode => _mode;
  bool get isNativeFftActive => _mode == VisualizerMode.nativeFft;
  bool get isPlaying => _playbackStatus == PlaybackStatus.playing;
  int? get attachedSessionId => _attachedSessionId;
  String? get activeTrackId => _activeTrackId;

  /// Normalizes an arbitrary raw FFT band list into [bandCount] values in `[0.0, 1.0]`.
  static List<double> normalizeBands(List<double> raw, int targetCount) {
    if (targetCount <= 0) return const <double>[];
    if (raw.isEmpty) {
      return List<double>.filled(targetCount, 0.0, growable: false);
    }
    return List<double>.generate(targetCount, (i) {
      final srcIdx = ((i * raw.length) / targetCount).floor().clamp(
        0,
        raw.length - 1,
      );
      final value = raw[srcIdx];
      if (value.isNaN || value.isInfinite) return 0.0;
      return value.clamp(0.0, 1.0);
    }, growable: false);
  }

  /// Subscribes to `just_audio`'s `androidAudioSessionIdStream` once.
  void bindAudioSessionStream(
    Stream<int?> sessionIdStream, {
    int? initialSessionId,
  }) {
    if (_isDisposed) return;
    _sessionIdSub?.cancel();
    if (initialSessionId != null && initialSessionId > 0) {
      _currentAudioSessionId = initialSessionId;
    }
    _sessionIdSub = sessionIdStream.listen(
      (sessionId) {
        if (_isDisposed) return;
        final valid = (sessionId != null && sessionId > 0) ? sessionId : null;
        if (valid == _currentAudioSessionId) return;
        _currentAudioSessionId = valid;
        if (_playbackStatus == PlaybackStatus.playing && _inForeground) {
          unawaited(_activateForPlayback());
        }
      },
      onError: (_) {
        // Never allow session stream errors to affect playback.
      },
    );
  }

  /// Synchronizes visualizer state with `PlayerProvider` playback transitions.
  Future<void> updatePlaybackState({
    required PlaybackStatus status,
    String? trackId,
    int? audioSessionId,
  }) async {
    if (_isDisposed) return;
    final trackChanged = trackId != _activeTrackId;
    _activeTrackId = trackId;
    if (audioSessionId != null && audioSessionId > 0) {
      _currentAudioSessionId = audioSessionId;
    }
    _playbackStatus = status;

    if (status == PlaybackStatus.playing && _inForeground) {
      if (trackChanged) {
        _fallbackPhase = 0.0;
      }
      await _activateForPlayback();
      return;
    }

    if (status == PlaybackStatus.paused ||
        status == PlaybackStatus.loading ||
        status == PlaybackStatus.buffering) {
      _stopFallbackTimer();
      if (_attachedSessionId != null) {
        unawaited(_gateway.setEnabled(false));
      }
      // Settle smoothly to a low resting posture while paused/buffering.
      _emitBands(
        List<double>.filled(
          bandCount,
          status == PlaybackStatus.paused ? 0.10 : 0.16,
          growable: false,
        ),
      );
      return;
    }

    // Idle / stopped / completed / error -> reset cleanly and release native capture.
    await _deactivateAndReset();
  }

  /// Suspends capture when app moves to background to conserve battery,
  /// resuming automatically when returning to foreground during active playback.
  Future<void> setForegroundState(bool inForeground) async {
    if (_isDisposed || _inForeground == inForeground) return;
    _inForeground = inForeground;
    if (!inForeground) {
      _stopFallbackTimer();
      if (_attachedSessionId != null) {
        unawaited(_gateway.setEnabled(false));
      }
      return;
    }
    if (_playbackStatus == PlaybackStatus.playing) {
      await _activateForPlayback();
    }
  }

  Future<void> _activateForPlayback() async {
    if (_isDisposed) return;
    final epoch = ++_attachEpoch;
    final sessionId = _currentAudioSessionId;

    if (sessionId != null && sessionId > 0) {
      try {
        final permitted = await _gateway.hasPermission();
        if (_isDisposed || epoch != _attachEpoch) return;
        if (permitted) {
          final attached = await _gateway.attach(sessionId);
          if (_isDisposed || epoch != _attachEpoch) return;
          if (attached) {
            _stopFallbackTimer();
            _attachedSessionId = sessionId;
            _mode = VisualizerMode.nativeFft;
            _ensureFftSubscription();
            return;
          }
        }
      } catch (_) {
        // Fall through cleanly to playback-synchronized fallback.
      }
    }

    // Permission denied, invalid session, or OEM capture unavailable:
    // use explicit playback-synchronized fallback without interrupting audio.
    await _detachNativeOnly();
    if (_isDisposed || epoch != _attachEpoch) return;
    _mode = VisualizerMode.playbackFallback;
    _startFallbackTimer();
  }

  void _ensureFftSubscription() {
    if (_fftSub != null) return;
    _fftSub = _gateway.fftBandStream.listen(
      (rawBands) {
        if (_isDisposed ||
            _playbackStatus != PlaybackStatus.playing ||
            !_inForeground) {
          return;
        }
        final normalized = normalizeBands(rawBands, bandCount);
        final prev = _bands.value;
        // Asymmetric attack/decay smoothing: responsive to beats, graceful falloff.
        final smoothed = List<double>.generate(bandCount, (i) {
          final target = normalized[i];
          final current = i < prev.length ? prev[i] : 0.0;
          final alpha = target >= current ? 0.55 : 0.30;
          return (current + (target - current) * alpha).clamp(0.0, 1.0);
        }, growable: false);
        _emitBands(smoothed);
      },
      onError: (_) {
        if (_isDisposed) return;
        _fftSub?.cancel();
        _fftSub = null;
        if (_playbackStatus == PlaybackStatus.playing && _inForeground) {
          _mode = VisualizerMode.playbackFallback;
          _startFallbackTimer();
        }
      },
    );
  }

  void _startFallbackTimer() {
    if (_fallbackTimer != null || _isDisposed) return;
    final seed = (_activeTrackId ?? 'cadence').codeUnits.fold<int>(
      17,
      (acc, c) => (acc * 31 + c) & 0xFFFF,
    );
    _fallbackTimer = Timer.periodic(const Duration(milliseconds: 45), (_) {
      if (_isDisposed ||
          _playbackStatus != PlaybackStatus.playing ||
          !_inForeground) {
        _stopFallbackTimer();
        return;
      }
      _fallbackPhase += 0.16;
      final generated = List<double>.generate(bandCount, (i) {
        final pos = i / math.max(1, bandCount - 1);
        final bassWeight = 1.0 - (pos * 0.32);
        final w1 = math.sin(_fallbackPhase * 1.25 + i * 0.58 + (seed % 7));
        final w2 = math.cos(_fallbackPhase * 1.95 - i * 0.38 + (seed % 5));
        final raw = (0.46 + 0.30 * w1 + 0.18 * w2) * bassWeight;
        return raw.clamp(0.14, 0.92);
      }, growable: false);
      _emitBands(generated);
    });
  }

  void _stopFallbackTimer() {
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
  }

  Future<void> _detachNativeOnly() async {
    await _fftSub?.cancel();
    _fftSub = null;
    if (_attachedSessionId != null) {
      _attachedSessionId = null;
      await _gateway.detach();
    }
  }

  Future<void> _deactivateAndReset() async {
    _attachEpoch++;
    _stopFallbackTimer();
    await _detachNativeOnly();
    _mode = VisualizerMode.idle;
    _emitBands(List<double>.filled(bandCount, 0.0, growable: false));
  }

  void _emitBands(List<double> values) {
    if (_isDisposed) return;
    _bands.value = values;
  }

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    _attachEpoch++;
    _stopFallbackTimer();
    await _sessionIdSub?.cancel();
    _sessionIdSub = null;
    await _detachNativeOnly();
    _bands.dispose();
  }
}
