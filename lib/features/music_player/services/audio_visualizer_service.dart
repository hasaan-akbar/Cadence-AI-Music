import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, kIsWeb;
import 'package:flutter/services.dart';

import '../../../shared/enums/playback_status.dart';
import 'audio_spectrum_processor.dart';

/// Explicitly distinguishes real Android native FFT capture from the
/// resting/unavailable state when live audio analysis cannot be attached.
enum VisualizerMode {
  /// Playback is stopped or idle; all bars are at rest (`0.0`).
  idle,

  /// Real frequency-band FFT magnitudes captured from Android's native
  /// `android.media.audiofx.Visualizer` attached to `just_audio`'s session.
  nativeFft,

  /// Real-time native FFT capture is currently unavailable (permission denied,
  /// invalid audio session, unsupported platform, or OEM capture restriction).
  /// Remains at rest (`0.0`) with zero fake/random animation.
  playbackFallback,
}

/// Specific reason why live FFT capture is currently unavailable.
enum VisualizerUnavailableReason {
  none,
  permissionDenied,
  invalidSession,
  captureUnavailable,
  unsupportedPlatform,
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

/// Centralized service managing real Android FFT capture attached to
/// `just_audio`'s `audioSessionId`, visibility-gated native capture suspension,
/// and zero-fake-animation unavailable states.
class AudioVisualizerService {
  AudioVisualizerService({
    AudioVisualizerGateway? gateway,
    this.bandCount = 32,
  }) : _gateway = gateway ?? const MethodChannelAudioVisualizerGateway(),
       _processor = AudioSpectrumProcessor(bandCount: bandCount),
       _bands = ValueNotifier<List<double>>(
         List<double>.filled(bandCount, 0.0, growable: false),
       ),
       _spectrumFrame = ValueNotifier<SpectrumFrame>(
         SpectrumFrame.zero(bandCount),
       ),
       _modeNotifier = ValueNotifier<VisualizerMode>(VisualizerMode.idle),
       _unavailableReasonNotifier =
           ValueNotifier<VisualizerUnavailableReason>(
             VisualizerUnavailableReason.none,
           );

  final AudioVisualizerGateway _gateway;
  final int bandCount;
  final AudioSpectrumProcessor _processor;
  final ValueNotifier<List<double>> _bands;
  final ValueNotifier<SpectrumFrame> _spectrumFrame;
  final ValueNotifier<VisualizerMode> _modeNotifier;
  final ValueNotifier<VisualizerUnavailableReason> _unavailableReasonNotifier;

  StreamSubscription<int?>? _sessionIdSub;
  StreamSubscription<List<double>>? _fftSub;

  VisualizerMode _mode = VisualizerMode.idle;
  VisualizerUnavailableReason _unavailableReason =
      VisualizerUnavailableReason.none;
  PlaybackStatus _playbackStatus = PlaybackStatus.idle;
  String? _activeTrackId;
  int? _currentAudioSessionId;
  int? _attachedSessionId;
  bool _inForeground = true;
  bool _isDisposed = false;
  bool _hasSyncedPlaybackState = false;
  bool _visibilityGatingEnabled = false;
  int _activeConsumers = 0;
  int _attachEpoch = 0;

  /// Lightweight listenable emitting normalized `[0.0, 1.0]` frequency bands.
  ValueListenable<List<double>> get bandsListenable => _bands;

  /// Rich smoothed spectrum frame (bars, peak caps, bass/mid/treble, beat).
  ValueListenable<SpectrumFrame> get spectrumFrameListenable => _spectrumFrame;

  /// Current visualizer mode listenable (`idle`, `nativeFft`, `playbackFallback`).
  ValueListenable<VisualizerMode> get modeListenable => _modeNotifier;

  /// Reason why live FFT capture is unavailable (if any).
  ValueListenable<VisualizerUnavailableReason> get unavailableReasonListenable =>
      _unavailableReasonNotifier;

  List<double> get currentBands => _bands.value;
  SpectrumFrame get currentFrame => _spectrumFrame.value;
  VisualizerMode get mode => _mode;
  VisualizerUnavailableReason get unavailableReason => _unavailableReason;
  bool get isNativeFftActive => _mode == VisualizerMode.nativeFft;
  bool get isPlaying => _playbackStatus == PlaybackStatus.playing;
  int? get attachedSessionId => _attachedSessionId;
  String? get activeTrackId => _activeTrackId;
  int get activeConsumerCount => _activeConsumers;

  bool get _isVisiblyConsumed =>
      !_visibilityGatingEnabled || _activeConsumers > 0;

  /// Normalizes an arbitrary raw FFT band list into [targetCount] values in `[0.0, 1.0]`.
  static List<double> normalizeBands(List<double> raw, int targetCount) {
    return AudioSpectrumProcessor.resampleAndNormalize(raw, targetCount);
  }

  /// Registers a visible visualizer widget consumer. Native capture is only
  /// kept active while at least one consumer is visible on screen.
  void acquireConsumer() {
    if (_isDisposed) return;
    _visibilityGatingEnabled = true;
    _activeConsumers++;
    if (_activeConsumers == 1 &&
        _playbackStatus == PlaybackStatus.playing &&
        _inForeground) {
      unawaited(_activateForPlayback());
    }
  }

  /// Releases a visible visualizer widget consumer. When the last consumer
  /// unmounts or becomes hidden, native capture is suspended immediately.
  void releaseConsumer() {
    if (_isDisposed) return;
    if (_activeConsumers > 0) {
      _activeConsumers--;
    }
    if (_visibilityGatingEnabled && _activeConsumers == 0) {
      if (_attachedSessionId != null) {
        unawaited(_gateway.setEnabled(false));
      }
      _emitZeroFrame();
    }
  }

  /// Re-checks `RECORD_AUDIO` permission (e.g. after point-of-use grant) and
  /// immediately attaches native FFT capture if playback is active.
  Future<bool> refreshPermissionAndAttach() async {
    if (_isDisposed) return false;
    if (_playbackStatus == PlaybackStatus.playing &&
        _inForeground &&
        _isVisiblyConsumed) {
      await _activateForPlayback();
      return _mode == VisualizerMode.nativeFft;
    }
    final permitted = await _gateway.hasPermission();
    if (permitted &&
        _unavailableReason == VisualizerUnavailableReason.permissionDenied) {
      _setUnavailableReason(VisualizerUnavailableReason.none);
    }
    return permitted;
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
        if (_playbackStatus == PlaybackStatus.playing &&
            _inForeground &&
            _isVisiblyConsumed) {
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
    final normalizedSessionId =
        (audioSessionId != null && audioSessionId > 0)
            ? audioSessionId
            : _currentAudioSessionId;
    if (_hasSyncedPlaybackState &&
        status == _playbackStatus &&
        trackId == _activeTrackId &&
        normalizedSessionId == _currentAudioSessionId) {
      return;
    }
    _hasSyncedPlaybackState = true;
    final trackChanged = trackId != _activeTrackId;
    _activeTrackId = trackId;
    if (audioSessionId != null && audioSessionId > 0) {
      _currentAudioSessionId = audioSessionId;
    }
    _playbackStatus = status;

    if (status == PlaybackStatus.playing && _inForeground) {
      if (trackChanged) {
        _processor.reset();
      }
      if (_isVisiblyConsumed) {
        await _activateForPlayback();
      }
      return;
    }

    if (status == PlaybackStatus.paused ||
        status == PlaybackStatus.loading ||
        status == PlaybackStatus.buffering) {
      if (_attachedSessionId != null) {
        unawaited(_gateway.setEnabled(false));
      }
      _emitZeroFrame();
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
      if (_attachedSessionId != null) {
        unawaited(_gateway.setEnabled(false));
      }
      _emitZeroFrame();
      return;
    }
    if (_playbackStatus == PlaybackStatus.playing && _isVisiblyConsumed) {
      await _activateForPlayback();
    }
  }

  Future<void> _activateForPlayback() async {
    if (_isDisposed) return;
    final epoch = ++_attachEpoch;
    final sessionId = _currentAudioSessionId;

    if (sessionId == null || sessionId <= 0) {
      await _enterUnavailableState(
        epoch: epoch,
        reason: VisualizerUnavailableReason.invalidSession,
      );
      return;
    }

    try {
      final permitted = await _gateway.hasPermission();
      if (_isDisposed || epoch != _attachEpoch) return;
      if (!permitted) {
        await _enterUnavailableState(
          epoch: epoch,
          reason: VisualizerUnavailableReason.permissionDenied,
        );
        return;
      }

      final attached = await _gateway.attach(sessionId);
      if (_isDisposed || epoch != _attachEpoch) return;
      if (attached) {
        _attachedSessionId = sessionId;
        _setMode(VisualizerMode.nativeFft);
        _setUnavailableReason(VisualizerUnavailableReason.none);
        _ensureFftSubscription();
        return;
      }

      await _enterUnavailableState(
        epoch: epoch,
        reason: VisualizerUnavailableReason.captureUnavailable,
      );
    } catch (_) {
      await _enterUnavailableState(
        epoch: epoch,
        reason: VisualizerUnavailableReason.captureUnavailable,
      );
    }
  }

  Future<void> _enterUnavailableState({
    required int epoch,
    required VisualizerUnavailableReason reason,
  }) async {
    await _detachNativeOnly();
    if (_isDisposed || epoch != _attachEpoch) return;
    _setMode(VisualizerMode.playbackFallback);
    _setUnavailableReason(reason);
    _emitZeroFrame();
  }

  void _ensureFftSubscription() {
    if (_fftSub != null) return;
    _fftSub = _gateway.fftBandStream.listen(
      (rawBands) {
        if (_isDisposed ||
            _playbackStatus != PlaybackStatus.playing ||
            !_inForeground ||
            !_isVisiblyConsumed) {
          return;
        }
        final frame = _processor.process(rawBands);
        _emitFrame(frame);
      },
      onError: (_) {
        if (_isDisposed) return;
        _fftSub?.cancel();
        _fftSub = null;
        if (_playbackStatus == PlaybackStatus.playing && _inForeground) {
          _setMode(VisualizerMode.playbackFallback);
          _setUnavailableReason(VisualizerUnavailableReason.captureUnavailable);
          _emitZeroFrame();
        }
      },
    );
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
    await _detachNativeOnly();
    _setMode(VisualizerMode.idle);
    _setUnavailableReason(VisualizerUnavailableReason.none);
    _emitZeroFrame();
  }

  void _setMode(VisualizerMode next) {
    _mode = next;
    if (!_isDisposed && _modeNotifier.value != next) {
      _modeNotifier.value = next;
    }
  }

  void _setUnavailableReason(VisualizerUnavailableReason next) {
    _unavailableReason = next;
    if (!_isDisposed && _unavailableReasonNotifier.value != next) {
      _unavailableReasonNotifier.value = next;
    }
  }

  void _emitZeroFrame() {
    if (_isDisposed) return;
    final zero = _processor.reset();
    _spectrumFrame.value = zero;
    _bands.value = zero.bars;
  }

  void _emitFrame(SpectrumFrame frame) {
    if (_isDisposed) return;
    _spectrumFrame.value = frame;
    _bands.value = frame.bars;
  }

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    _attachEpoch++;
    _activeConsumers = 0;
    await _sessionIdSub?.cancel();
    _sessionIdSub = null;
    await _detachNativeOnly();
    _bands.dispose();
    _spectrumFrame.dispose();
    _modeNotifier.dispose();
    _unavailableReasonNotifier.dispose();
  }
}
