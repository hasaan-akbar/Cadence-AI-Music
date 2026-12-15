import 'dart:async';

import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/audio_settings/models/audio_settings_model.dart';
import 'package:cadence_ai/features/audio_settings/providers/audio_settings_provider.dart';
import 'package:cadence_ai/features/audio_settings/repositories/audio_settings_repository.dart';
import 'package:cadence_ai/features/audio_settings/screens/equalizer_screen.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeEqAudioSettingsRepository extends AudioSettingsRepository {
  _FakeEqAudioSettingsRepository({AudioSettingsModel? initial})
    : stored = initial ?? AudioSettingsModel.defaults;

  AudioSettingsModel stored;
  final List<AudioSettingsModel> savedSnapshots = <AudioSettingsModel>[];

  @override
  Future<AudioSettingsModel> getSettings({String? accessToken}) async => stored;

  @override
  Future<AudioSettingsModel> updateSettings(
    AudioSettingsModel settings, {
    String? accessToken,
  }) async {
    stored = settings;
    savedSnapshots.add(settings);
    return settings;
  }
}

class _StubAudioSession extends AudioSessionService {
  final StreamController<void> _noisy = StreamController<void>.broadcast();
  final StreamController<AudioFocusInterruption> _interruptions =
      StreamController<AudioFocusInterruption>.broadcast();

  @override
  Stream<void> get becomingNoisyStream => _noisy.stream;

  @override
  Stream<AudioFocusInterruption> get interruptionStream =>
      _interruptions.stream;

  @override
  Future<bool> configureAudioSession() async => true;

  @override
  Future<void> deactivateAudioSession() async {}

  @override
  Future<void> dispose() async {
    await _noisy.close();
    await _interruptions.close();
  }
}

class _RecordedEqCall {
  const _RecordedEqCall({
    required this.enabled,
    required this.bands,
    required this.preampDb,
  });

  final bool enabled;
  final List<double> bands;
  final double preampDb;
}

class _SpyDspAudioPlayer extends AudioPlayerService {
  _SpyDspAudioPlayer({required this.hardwareEqSupported});

  final bool hardwareEqSupported;
  final List<_RecordedEqCall> appliedCalls = <_RecordedEqCall>[];

  final StreamController<Duration> _pos =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _buf =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _dur =
      StreamController<Duration>.broadcast();
  final StreamController<PlaybackStatus> _status =
      StreamController<PlaybackStatus>.broadcast();
  final StreamController<void> _done = StreamController<void>.broadcast();

  @override
  EqualizerCapabilities get equalizerCapabilities => EqualizerCapabilities(
    isHardwareEqualizerSupported: hardwareEqSupported,
    isActivated: hardwareEqSupported,
    minDecibels: -12.0,
    maxDecibels: 12.0,
    centerFrequenciesHz: EqualizerCapabilities.defaultBandFrequenciesHz,
    engineLabel: hardwareEqSupported
        ? 'Android AudioEffect Equalizer (5-Band)'
        : 'Hardware Equalizer Unavailable on This Platform',
  );

  @override
  Future<void> applyEqualizer({
    required bool enabled,
    required List<double> bandGainsDb,
    double preampDb = 0.0,
  }) async {
    appliedCalls.add(
      _RecordedEqCall(
        enabled: enabled,
        bands: List<double>.from(bandGainsDb),
        preampDb: preampDb,
      ),
    );
  }

  @override
  Stream<Duration> get positionStream => _pos.stream;

  @override
  Stream<Duration> get bufferedPositionStream => _buf.stream;

  @override
  Stream<Duration> get durationStream => _dur.stream;

  @override
  Stream<PlaybackStatus> get statusStream => _status.stream;

  @override
  Stream<void> get completedStream => _done.stream;

  @override
  Future<Duration?> loadTrack(
    TrackModel track, {
    Map<String, String>? headers,
  }) async => track.duration;

  @override
  Future<void> play() async => _status.add(PlaybackStatus.playing);

  @override
  Future<void> pause() async => _status.add(PlaybackStatus.paused);

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setLoopMode(PlayerRepeatMode mode) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _pos.close();
    await _buf.close();
    await _dur.close();
    await _status.close();
    await _done.close();
  }
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  for (var attempt = 0; attempt < 16; attempt++) {
    if (target.evaluate().isNotEmpty) {
      final dy = tester.getCenter(target).dy;
      if (dy >= 76 && dy <= 520) return;
      await tester.dragFrom(
        const Offset(12, 350),
        Offset(0, dy > 520 ? -220 : 220),
      );
      await tester.pumpAndSettle();
    } else {
      await tester.dragFrom(const Offset(12, 420), const Offset(0, -240));
      await tester.pumpAndSettle();
    }
  }
}

void main() {
  testWidgets(
    'applies presets, real-time band slider drags, loudness preamp, A/B bypass, and reset directly to the audio engine and persists profile',
    (tester) async {
      final repo = _FakeEqAudioSettingsRepository();
      final audioProvider = AudioSettingsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );
      final spyDsp = _SpyDspAudioPlayer(hardwareEqSupported: true);
      final playerProvider = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: spyDsp,
            audioSessionService: _StubAudioSession(),
          ),
        ),
        audioSettingsProvider: audioProvider,
      );

      addTearDown(() {
        playerProvider.dispose();
        audioProvider.dispose();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AudioSettingsProvider>.value(
              value: audioProvider,
            ),
            ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: EqualizerScreen(
              provider: audioProvider,
              playerProvider: playerProvider,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('equalizer_unsupported_banner')),
        findsNothing,
      );

      // Select Bass Boost preset -> enables EQ, applies real bands to audio engine, persists to repo
      await tester.tap(find.byKey(const Key('equalizer_preset_bass_boost')));
      await tester.pumpAndSettle();

      expect(audioProvider.settings.equalizerEnabled, isTrue);
      expect(
        audioProvider.settings.resolvedEqualizerPreset,
        EqualizerPreset.bassBoost,
      );
      expect(spyDsp.appliedCalls.last.enabled, isTrue);
      expect(spyDsp.appliedCalls.last.bands, EqualizerPreset.bassBoost.bands);
      expect(repo.stored.equalizerPreset, 'bass_boost');

      // Toggle live A/B bypass -> immediately sends enabled: false to audio engine without losing bands
      await tester.tap(find.byKey(const Key('equalizer_ab_bypass_button')));
      await tester.pumpAndSettle();
      expect(playerProvider.isEqualizerAbBypassed, isTrue);
      expect(spyDsp.appliedCalls.last.enabled, isFalse);
      expect(
        audioProvider.settings.equalizerBands,
        EqualizerPreset.bassBoost.bands,
      );

      // Disengage A/B bypass -> re-engages DSP
      await tester.tap(find.byKey(const Key('equalizer_ab_bypass_button')));
      await tester.pumpAndSettle();
      expect(playerProvider.isEqualizerAbBypassed, isFalse);
      expect(spyDsp.appliedCalls.last.enabled, isTrue);

      // Adjust Band 0 slider -> immediately updates audio engine & switches preset to Custom
      await _scrollTo(tester, find.byKey(const Key('equalizer_band_slider_0')));
      final band0Slider = tester.widget<Slider>(
        find.byKey(const Key('equalizer_band_slider_0')),
      );
      expect(band0Slider.onChanged, isNotNull);
      band0Slider.onChanged!(8.0);
      band0Slider.onChangeEnd!(8.0);
      await tester.pumpAndSettle();

      expect(audioProvider.settings.equalizerBands.first, closeTo(8.0, 0.01));
      expect(
        audioProvider.settings.resolvedEqualizerPreset,
        EqualizerPreset.custom,
      );
      expect(spyDsp.appliedCalls.last.bands.first, closeTo(8.0, 0.01));
      expect(repo.stored.equalizerBands.first, closeTo(8.0, 0.01));

      // Adjust Hardware Loudness Enhancer preamp -> drives engine preampDb & persists
      await _scrollTo(tester, find.byKey(const Key('equalizer_preamp_slider')));
      final preampSlider = tester.widget<Slider>(
        find.byKey(const Key('equalizer_preamp_slider')),
      );
      preampSlider.onChanged!(3.5);
      preampSlider.onChangeEnd!(3.5);
      await tester.pumpAndSettle();

      expect(audioProvider.settings.equalizerPreampDb, closeTo(3.5, 0.01));
      expect(spyDsp.appliedCalls.last.preampDb, closeTo(3.5, 0.01));
      expect(repo.stored.equalizerPreampDb, closeTo(3.5, 0.01));

      // Reset to Flat -> zeroes all bands and preamp in engine & repo
      await _scrollTo(
        tester,
        find.byKey(const Key('equalizer_reset_flat_button')),
      );
      await tester.tap(find.byKey(const Key('equalizer_reset_flat_button')));
      await tester.pumpAndSettle();

      expect(audioProvider.settings.equalizerBands, <double>[0, 0, 0, 0, 0]);
      expect(audioProvider.settings.equalizerPreampDb, 0.0);
      expect(spyDsp.appliedCalls.last.bands, <double>[0, 0, 0, 0, 0]);
      expect(spyDsp.appliedCalls.last.preampDb, 0.0);
    },
  );

  testWidgets(
    'locks sliders and displays honest capability notice when platform hardware EQ is unsupported',
    (tester) async {
      final repo = _FakeEqAudioSettingsRepository();
      final audioProvider = AudioSettingsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );
      final spyDsp = _SpyDspAudioPlayer(hardwareEqSupported: false);
      final playerProvider = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: spyDsp,
            audioSessionService: _StubAudioSession(),
          ),
        ),
        audioSettingsProvider: audioProvider,
      );

      addTearDown(() {
        playerProvider.dispose();
        audioProvider.dispose();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AudioSettingsProvider>.value(
              value: audioProvider,
            ),
            ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: EqualizerScreen(
              provider: audioProvider,
              playerProvider: playerProvider,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('equalizer_unsupported_banner')),
        findsOneWidget,
      );

      final masterSwitch = tester.widget<Switch>(
        find.byKey(const Key('equalizer_master_switch')),
      );
      expect(masterSwitch.onChanged, isNull);

      await _scrollTo(tester, find.byKey(const Key('equalizer_band_slider_0')));
      final band0Slider = tester.widget<Slider>(
        find.byKey(const Key('equalizer_band_slider_0')),
      );
      expect(band0Slider.onChanged, isNull);
    },
  );
}
