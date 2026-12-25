import 'dart:async';

import 'package:cadence_ai/features/music_player/services/audio_spectrum_processor.dart';
import 'package:cadence_ai/features/music_player/services/audio_visualizer_service.dart';
import 'package:cadence_ai/features/music_player/widgets/player_progress_bar.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestVisualizerGateway implements AudioVisualizerGateway {
  _TestVisualizerGateway({this.permitted = true, this.attachSucceeds = true});

  bool permitted;
  bool attachSucceeds;
  final List<int> attachedSessions = <int>[];
  final List<bool> enabledCalls = <bool>[];
  int detachCalls = 0;
  final StreamController<List<double>> fftCtrl =
      StreamController<List<double>>.broadcast();

  @override
  Future<bool> hasPermission() async => permitted;

  @override
  Future<bool> attach(int audioSessionId) async {
    attachedSessions.add(audioSessionId);
    return attachSucceeds;
  }

  @override
  Future<bool> setEnabled(bool enabled) async {
    enabledCalls.add(enabled);
    return true;
  }

  @override
  Future<void> detach() async {
    detachCalls++;
  }

  @override
  Stream<List<double>> get fftBandStream => fftCtrl.stream;

  Future<void> dispose() => fftCtrl.close();
}

void main() {
  group('Phase 9 Stage 3 — AudioSpectrumProcessor DSP', () {
    test('normalizes, resamples, and sanitizes invalid/NaN/Infinity FFT data', () {
      final resampled = AudioSpectrumProcessor.resampleAndNormalize(
        <double>[-2.0, double.nan, 0.5, double.infinity, 2.5],
        5,
      );
      expect(resampled, <double>[0.0, 0.0, 0.5, 0.0, 1.0]);

      final empty = AudioSpectrumProcessor.resampleAndNormalize(
        const <double>[],
        32,
      );
      expect(empty.length, 32);
      expect(empty.every((v) => v == 0.0), isTrue);
    });

    test('applies noise-floor gate so low-level noise and silence settle to 0.0', () {
      final processor = AudioSpectrumProcessor(
        bandCount: 32,
        noiseFloor: 0.05,
      );
      final quiet = processor.process(List<double>.filled(32, 0.03));
      expect(quiet.bars.every((v) => v == 0.0), isTrue);
      expect(quiet.peaks.every((v) => v == 0.0), isTrue);
      expect(quiet.isBeat, isFalse);
      expect(quiet.beatIntensity, 0.0);
    });

    test('separates bass, midrange, and treble regions accurately', () {
      final processor = AudioSpectrumProcessor(bandCount: 32);

      // Pure bass signal (lower 25% active)
      final bassInput = List<double>.generate(32, (i) => i < 8 ? 0.9 : 0.0);
      final bassFrame = processor.process(bassInput);
      expect(bassFrame.bassEnergy, greaterThan(0.8));
      expect(bassFrame.midEnergy, 0.0);
      expect(bassFrame.trebleEnergy, 0.0);

      // Pure treble signal (upper 35% active)
      processor.reset();
      final trebleInput = List<double>.generate(32, (i) => i >= 22 ? 0.85 : 0.0);
      final trebleFrame = processor.process(trebleInput);
      expect(trebleFrame.trebleEnergy, greaterThan(0.6));
      expect(trebleFrame.bassEnergy, 0.0);
    });

    test('implements asymmetric attack/decay smoothing and peak-hold gravity', () {
      final processor = AudioSpectrumProcessor(
        bandCount: 16,
        attackAlpha: 0.60,
        decayAlpha: 0.15,
        peakHoldTicks: 2,
        peakFallRate: 0.05,
      );

      // Fast attack on strong transient
      final spike = processor.process(List<double>.filled(16, 1.0));
      expect(spike.bars.first, greaterThan(0.55));
      expect(spike.peaks.first, closeTo(spike.bars.first, 1e-6));

      // On silence, bar decays smoothly while peak holds for peakHoldTicks
      final decay1 = processor.stepDecay();
      expect(decay1.bars.first, lessThan(spike.bars.first));
      expect(decay1.bars.first, greaterThan(0.40));
      expect(decay1.peaks.first, closeTo(spike.peaks.first, 1e-6));

      // After hold expires, peak falls smoothly toward bar
      processor.stepDecay();
      final decay3 = processor.stepDecay();
      expect(decay3.peaks.first, lessThan(spike.peaks.first));
    });

    test('detects real low-frequency beat onsets and never fires on silence', () {
      final processor = AudioSpectrumProcessor(bandCount: 32);

      // Establish quiet baseline
      for (var i = 0; i < 6; i++) {
        final f = processor.process(List<double>.filled(32, 0.08));
        expect(f.isBeat, isFalse);
      }

      // Sudden kick drum energy in bass bands
      final kick = List<double>.generate(32, (i) => i < 8 ? 0.92 : 0.10);
      final kickFrame = processor.process(kick);
      expect(kickFrame.isBeat, isTrue);
      expect(kickFrame.beatIntensity, greaterThan(0.25));

      // Silence never triggers random beats
      processor.reset();
      for (var i = 0; i < 15; i++) {
        final silent = processor.process(const <double>[]);
        expect(silent.isBeat, isFalse);
        expect(silent.beatIntensity, 0.0);
      }
    });
  });

  group('Phase 9 Stage 3 — AudioVisualizerService Zero-Fake-Fallback & Visibility Gating', () {
    test('permission denied produces flat 0.0 state with NO fake sine-wave animation', () async {
      final gateway = _TestVisualizerGateway(permitted: false);
      final service = AudioVisualizerService(gateway: gateway, bandCount: 32);
      addTearDown(() async {
        await service.dispose();
        await gateway.dispose();
      });

      await service.updatePlaybackState(
        status: PlaybackStatus.playing,
        trackId: 'trk_1',
        audioSessionId: 101,
      );

      expect(service.mode, VisualizerMode.playbackFallback);
      expect(
        service.unavailableReason,
        VisualizerUnavailableReason.permissionDenied,
      );
      expect(service.currentBands.every((v) => v == 0.0), isTrue);

      // Wait 180ms (previously 4 fake 45ms sine ticks) — must remain 0.0!
      await Future<void>.delayed(const Duration(milliseconds: 180));
      expect(service.currentBands.every((v) => v == 0.0), isTrue);
      expect(gateway.attachedSessions, isEmpty);

      // Granting permission later attaches immediately via refreshPermissionAndAttach.
      gateway.permitted = true;
      final attached = await service.refreshPermissionAndAttach();
      expect(attached, isTrue);
      expect(service.mode, VisualizerMode.nativeFft);
      expect(service.unavailableReason, VisualizerUnavailableReason.none);
      expect(gateway.attachedSessions, <int>[101]);
    });

    test('visibility consumer gating suspends native capture when hidden and resumes when visible', () async {
      final gateway = _TestVisualizerGateway(permitted: true);
      final service = AudioVisualizerService(gateway: gateway, bandCount: 32);
      addTearDown(() async {
        await service.dispose();
        await gateway.dispose();
      });

      service.acquireConsumer();
      await service.updatePlaybackState(
        status: PlaybackStatus.playing,
        trackId: 'trk_vis',
        audioSessionId: 202,
      );
      expect(service.mode, VisualizerMode.nativeFft);
      expect(gateway.attachedSessions, <int>[202]);

      // Navigating away releases last consumer -> native capture disabled immediately.
      service.releaseConsumer();
      expect(service.activeConsumerCount, 0);
      expect(gateway.enabledCalls, contains(false));
      expect(service.currentBands.every((v) => v == 0.0), isTrue);

      // Returning to visualizer re-attaches cleanly.
      service.acquireConsumer();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(service.activeConsumerCount, 1);
      expect(service.mode, VisualizerMode.nativeFft);
    });

    test('audio session change detaches old session and attaches new session without duplicates', () async {
      final gateway = _TestVisualizerGateway(permitted: true);
      final sessionCtrl = StreamController<int?>.broadcast();
      final service = AudioVisualizerService(gateway: gateway, bandCount: 32);
      addTearDown(() async {
        await service.dispose();
        await sessionCtrl.close();
        await gateway.dispose();
      });

      service.bindAudioSessionStream(sessionCtrl.stream, initialSessionId: 50);
      await service.updatePlaybackState(
        status: PlaybackStatus.playing,
        trackId: 'trk_a',
      );
      expect(gateway.attachedSessions, <int>[50]);

      // Duplicate identical session emission is ignored.
      sessionCtrl.add(50);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(gateway.attachedSessions, <int>[50]);

      // New session ID attaches cleanly.
      sessionCtrl.add(51);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(gateway.attachedSessions, <int>[50, 51]);
      expect(service.attachedSessionId, 51);
    });

    testWidgets('PlayerProgressBar shows Enable Live Spectrum opt-in when permissionDenied and hides when nativeFft active', (tester) async {
      final gateway = _TestVisualizerGateway(permitted: false);
      final service = AudioVisualizerService(gateway: gateway, bandCount: 32);
      addTearDown(() async {
        await service.dispose();
        await gateway.dispose();
      });

      var promptTapped = false;
      await service.updatePlaybackState(
        status: PlaybackStatus.playing,
        trackId: 'trk_ui',
        audioSessionId: 77,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlayerProgressBar(
              position: const Duration(seconds: 30),
              duration: const Duration(minutes: 3),
              isPlaying: true,
              visualizerService: service,
              onRequestLiveSpectrum: () => promptTapped = true,
            ),
          ),
        ),
      );
      await tester.pump();

      final enableBtn = find.byKey(const Key('enable_live_spectrum_button'));
      expect(enableBtn, findsOneWidget);
      await tester.tap(enableBtn);
      expect(promptTapped, isTrue);

      // Once permission is granted and native FFT attaches, opt-in pill hides.
      gateway.permitted = true;
      await service.refreshPermissionAndAttach();
      await tester.pump();
      expect(enableBtn, findsNothing);
    });
  });
}
