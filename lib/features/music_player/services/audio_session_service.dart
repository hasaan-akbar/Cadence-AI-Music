import 'dart:async';
import 'dart:io' show Platform;

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// Platform audio focus interruption kinds surfaced to [PlaybackService].
enum AudioFocusInterruption { pause, permanentPause, duck, resume }

/// Configures platform audio session focus and interruption handling via
/// `audio_session` (SRS FR-PLAY-07).
class AudioSessionService {
  AudioSessionService({Future<AudioSession> Function()? sessionFactory})
    : _sessionFactory = sessionFactory ?? (() => AudioSession.instance),
      _hasCustomFactory = sessionFactory != null;

  final Future<AudioSession> Function() _sessionFactory;
  final bool _hasCustomFactory;
  AudioSession? _session;
  StreamSubscription<void>? _becomingNoisySub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  bool _isConfigured = false;
  bool _isPlatformSupported = true;

  static bool get _isNativeAudioSessionPlatform {
    if (kIsWeb) return true;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  final StreamController<void> _becomingNoisyController =
      StreamController<void>.broadcast();
  final StreamController<AudioFocusInterruption> _interruptionController =
      StreamController<AudioFocusInterruption>.broadcast();

  /// Emits when audio output becomes noisy (e.g., headphones unplugged).
  Stream<void> get becomingNoisyStream => _becomingNoisyController.stream;

  /// Emits OS audio focus interruption transitions.
  Stream<AudioFocusInterruption> get interruptionStream =>
      _interruptionController.stream;

  bool get isConfigured => _isConfigured;
  bool get isPlatformSupported => _isPlatformSupported;

  Future<bool> configureAudioSession() async {
    if (!_isPlatformSupported) return false;
    if (!_hasCustomFactory && !_isNativeAudioSessionPlatform) {
      _isPlatformSupported = false;
      return false;
    }
    try {
      final session = _session ?? await _sessionFactory();
      _session = session;
      if (!_isConfigured) {
        await session.configure(const AudioSessionConfiguration.music());
        _becomingNoisySub = session.becomingNoisyEventStream.listen((_) {
          if (!_becomingNoisyController.isClosed) {
            _becomingNoisyController.add(null);
          }
        });
        _interruptionSub = session.interruptionEventStream.listen((event) {
          if (_interruptionController.isClosed) return;
          if (event.begin) {
            switch (event.type) {
              case AudioInterruptionType.duck:
                _interruptionController.add(AudioFocusInterruption.duck);
              case AudioInterruptionType.pause:
                _interruptionController.add(AudioFocusInterruption.pause);
              case AudioInterruptionType.unknown:
                _interruptionController.add(
                  AudioFocusInterruption.permanentPause,
                );
            }
          } else {
            _interruptionController.add(AudioFocusInterruption.resume);
          }
        });
        _isConfigured = true;
      }
      return await session.setActive(true);
    } on MissingPluginException {
      _isPlatformSupported = false;
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> deactivateAudioSession() async {
    final session = _session;
    if (session == null || !_isPlatformSupported) return;
    try {
      await session.setActive(false);
    } on MissingPluginException {
      _isPlatformSupported = false;
    } on PlatformException {
      // Ignore deactivation failures when platform session is already inactive.
    }
  }

  Future<void> dispose() async {
    await _becomingNoisySub?.cancel();
    await _interruptionSub?.cancel();
    await _becomingNoisyController.close();
    await _interruptionController.close();
  }
}
