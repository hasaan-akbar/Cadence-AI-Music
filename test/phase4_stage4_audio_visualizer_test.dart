import 'dart:async';

import 'package:cadence_ai/features/local_music/models/local_track_model.dart';
import 'package:cadence_ai/features/local_music/widgets/local_track_tile.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/screens/full_player_screen.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_visualizer_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/features/music_player/widgets/mini_audio_visualizer.dart';
import 'package:cadence_ai/features/music_player/widgets/player_progress_bar.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeVisualizerGateway implements AudioVisualizerGateway {
  _FakeVisualizerGateway({
    this.permitted = true,
    this.attachSucceeds = true,
  });

  bool permitted;
  bool attachSucceeds;
  final List<int> attachedSessions = <int>[];
  final List<bool> enabledCalls = <bool>[];
  int detachCalls = 0;
  final StreamController<List<double>> fftController =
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
  Stream<List<double>> get fftBandStream => fftController.stream;

  Future<void> dispose() => fftController.close();
}

class _MockPlaybackService extends PlaybackService {
  _MockPlaybackService({this.sessionId = 42})
    : super(
        audioPlayerService: AudioPlayerService(),
        audioSessionService: AudioSessionService(),
      );

  final int sessionId;
  final StreamController<int?> _sessionController =
      StreamController<int?>.broadcast();

  @override
  Stream<int?> get androidAudioSessionIdStream => _sessionController.stream;

  @override
  int? get currentAudioSessionId => sessionId;

  @override
  Future<Duration?> loadAndPlay(
    TrackModel track, {
    Map<String, String>? headers,
    required double volume,
    required PlayerRepeatMode repeatMode,
  }) async {
    _sessionController.add(sessionId);
    return track.duration;
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _sessionController.close();
    await super.dispose();
  }
}

void main() {
  group('Phase 4 / Stage 4 — AudioVisualizerService FFT, Lifecycle & Fallbacks', () {
    test('1, 2, 4, 5, 6, 7, 8, 9, 10. initializes, attaches valid session, normalizes FFT, pauses, resumes, stops & disposes', () async {
      final gateway = _FakeVisualizerGateway(permitted: true, attachSucceeds: true);
      final service = AudioVisualizerService(gateway: gateway, bandCount: 16);
      addTearDown(() async {
        await service.dispose();
        await gateway.dispose();
      });

      // 1. Initial idle state
      expect(service.mode, VisualizerMode.idle);
      expect(service.currentBands.length, 16);
      expect(service.currentBands.every((v) => v == 0.0), isTrue);

      // 4. Normalization clamps out-of-range and NaN values safely
      final norm = AudioVisualizerService.normalizeBands(
        <double>[-0.5, 0.5, 2.0, double.nan],
        4,
      );
      expect(norm, <double>[0.0, 0.5, 1.0, 0.0]);

      // 2, 5, 7. Playing with valid session attaches native FFT
      await service.updatePlaybackState(
        status: PlaybackStatus.playing,
        trackId: 'local_1',
        audioSessionId: 99,
      );
      expect(service.mode, VisualizerMode.nativeFft);
      expect(service.attachedSessionId, 99);
      expect(gateway.attachedSessions, <int>[99]);

      gateway.fftController.add(List<double>.filled(16, 0.8));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(service.currentBands.first, greaterThan(0.4));

      // 8. Pause disables capture and settles bars
      await service.updatePlaybackState(
        status: PlaybackStatus.paused,
        trackId: 'local_1',
      );
      expect(gateway.enabledCalls, contains(false));
      expect(service.currentBands.every((v) => v <= 0.15), isTrue);

      // 9. Resume re-activates native FFT
      await service.updatePlaybackState(
        status: PlaybackStatus.playing,
        trackId: 'local_1',
      );
      expect(service.mode, VisualizerMode.nativeFft);

      // 10. Stop resets bars to 0.0 and detaches native Visualizer
      await service.updatePlaybackState(
        status: PlaybackStatus.idle,
        trackId: null,
      );
      expect(service.mode, VisualizerMode.idle);
      expect(service.currentBands.every((v) => v == 0.0), isTrue);
      expect(gateway.detachCalls, greaterThanOrEqualTo(1));
    });

    test('3, 14, 15. falls back cleanly on invalid session, permission denied, or native capture failure', () async {
      // 3. Invalid session ID (<= 0) -> playbackFallback
      final gInvalid = _FakeVisualizerGateway(permitted: true, attachSucceeds: true);
      final sInvalid = AudioVisualizerService(gateway: gInvalid);
      addTearDown(() async {
        await sInvalid.dispose();
        await gInvalid.dispose();
      });
      await sInvalid.updatePlaybackState(
        status: PlaybackStatus.playing,
        trackId: 't1',
        audioSessionId: 0,
      );
      expect(sInvalid.mode, VisualizerMode.playbackFallback);
      expect(sInvalid.isNativeFftActive, isFalse);

      // 14. Permission denied -> playbackFallback (never interrupts playback)
      final gDenied = _FakeVisualizerGateway(permitted: false, attachSucceeds: true);
      final sDenied = AudioVisualizerService(gateway: gDenied);
      addTearDown(() async {
        await sDenied.dispose();
        await gDenied.dispose();
      });
      await sDenied.updatePlaybackState(
        status: PlaybackStatus.playing,
        trackId: 't2',
        audioSessionId: 55,
      );
      expect(sDenied.mode, VisualizerMode.playbackFallback);
      expect(gDenied.attachedSessions, isEmpty);

      // 15. Native capture unavailable -> playbackFallback
      final gUnavailable = _FakeVisualizerGateway(permitted: true, attachSucceeds: false);
      final sUnavailable = AudioVisualizerService(gateway: gUnavailable);
      addTearDown(() async {
        await sUnavailable.dispose();
        await gUnavailable.dispose();
      });
      await sUnavailable.updatePlaybackState(
        status: PlaybackStatus.playing,
        trackId: 't3',
        audioSessionId: 56,
      );
      expect(sUnavailable.mode, VisualizerMode.playbackFallback);
    });

    test('11, 12, 13. synchronizes across local and Jamendo track switches via PlayerProvider', () async {
      final gateway = _FakeVisualizerGateway(permitted: true, attachSucceeds: true);
      final visualizer = AudioVisualizerService(gateway: gateway);
      final playback = _MockPlaybackService(sessionId: 77);
      final queue = QueueProvider();
      final player = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
        visualizerService: visualizer,
      );
      addTearDown(() async {
        player.dispose();
        queue.dispose();
        await gateway.dispose();
      });

      const localTrack = TrackModel(
        id: 'local_1',
        title: 'Local Groove',
        artistId: '',
        artistName: 'Local Artist',
        audioUrl: 'content://media/external/audio/media/1',
        durationSeconds: 180,
        sourceType: AudioSourceType.local,
      );
      const jamendoTrack = TrackModel(
        id: 'jamendo_101',
        title: 'Online Stream',
        artistId: '9',
        artistName: 'Luna Park',
        audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=101&format=mp32',
        durationSeconds: 200,
        sourceType: AudioSourceType.jamendo,
      );

      await player.playTrack(localTrack, queue: <TrackModel>[localTrack, jamendoTrack]);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(visualizer.activeTrackId, 'local_1');
      expect(visualizer.mode, VisualizerMode.nativeFft);

      await player.playTrack(jamendoTrack, queue: <TrackModel>[localTrack, jamendoTrack]);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(visualizer.activeTrackId, 'jamendo_101');
      expect(visualizer.mode, VisualizerMode.nativeFft);
    });
  });

  group('Phase 4 / Stage 4 — NowPlayingVisualizer & MiniAudioVisualizer Widgets', () {
    testWidgets('16, 17, 18. only active local track shows MiniAudioVisualizer, static graphic_eq removed, disposes cleanly', (tester) async {
      final bands = ValueNotifier<List<double>>(List<double>.filled(16, 0.6));
      addTearDown(bands.dispose);

      final t1 = LocalTrackModel(
        id: 'loc_1',
        title: 'Active Song',
        artist: 'Artist A',
        uri: 'content://audio/1',
        fileName: 'a.mp3',
        importedAt: DateTime.utc(2026, 1, 1),
      );
      final t2 = LocalTrackModel(
        id: 'loc_2',
        title: 'Inactive Song',
        artist: 'Artist B',
        uri: 'content://audio/2',
        fileName: 'b.mp3',
        importedAt: DateTime.utc(2026, 1, 1),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                LocalTrackTile(
                  track: t1,
                  isPlaying: true,
                  isActivelyPlaying: true,
                  visualizerBands: bands,
                  isFavorite: true,
                  onFavoriteTap: () {},
                  onTap: () {},
                  onMoreTap: () {},
                ),
                LocalTrackTile(
                  track: t2,
                  isPlaying: false,
                  isActivelyPlaying: true,
                  visualizerBands: bands,
                  onFavoriteTap: () {},
                  onTap: () {},
                  onMoreTap: () {},
                ),
              ],
            ),
          ),
        ),
      );

      // Only the single active track displays MiniAudioVisualizer
      expect(find.byType(MiniAudioVisualizer), findsOneWidget);
      // Old static graphic_eq overlay is gone
      expect(find.byIcon(Icons.graphic_eq_rounded), findsNothing);
      // Favorite and options controls remain preserved
      expect(find.byKey(const Key('local_track_fav_loc_1')), findsOneWidget);
      expect(find.byKey(const Key('local_track_menu_loc_1')), findsOneWidget);

      // Updating bands repaints smoothly without error
      bands.value = List<double>.filled(16, 0.9);
      await tester.pump();
    });

    testWidgets(
      '19 & 20. FullPlayerScreen displays only ONE visualizer directly above the seek bar, animates smoothly on FFT/pause/resume/switch, and disposes cleanly',
      (tester) async {
        final gateway = _FakeVisualizerGateway(
          permitted: true,
          attachSucceeds: true,
        );
        final visualizer = AudioVisualizerService(gateway: gateway);
        final playback = _MockPlaybackService(sessionId: 88);
        final queue = QueueProvider();
        final player = PlayerProvider(
          repository: PlayerRepository(playbackService: playback),
          queueProvider: queue,
          visualizerService: visualizer,
        );
        addTearDown(() async {
          player.dispose();
          queue.dispose();
          await gateway.dispose();
        });

        const track1 = TrackModel(
          id: 'local_9',
          title: 'Visualizer Track',
          artistId: '',
          artistName: 'Sound Artist',
          audioUrl: 'content://media/external/audio/media/9',
          durationSeconds: 210,
          sourceType: AudioSourceType.local,
        );
        const track2 = TrackModel(
          id: 'local_10',
          title: 'Second Visualizer Track',
          artistId: '',
          artistName: 'Second Artist',
          audioUrl: 'content://media/external/audio/media/10',
          durationSeconds: 195,
          sourceType: AudioSourceType.local,
        );
        await player.playTrack(track1, queue: <TrackModel>[track1, track2]);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<PlayerProvider>.value(value: player),
              ChangeNotifierProvider<QueueProvider>.value(value: queue),
            ],
            child: const MaterialApp(home: FullPlayerScreen()),
          ),
        );
        await tester.pump();

        // Only ONE visualizer exists on FullPlayerScreen, inside PlayerProgressBar.
        final visualizerFinder = find.byKey(const Key('now_playing_visualizer'));
        final seekSliderFinder = find.byKey(const Key('full_player_seek_slider'));
        expect(visualizerFinder, findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(PlayerProgressBar),
            matching: visualizerFinder,
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: visualizerFinder,
            matching: find.byType(RepaintBoundary),
          ),
          findsOneWidget,
        );

        // Remaining visualizer is positioned directly above the seek bar.
        final vizRect = tester.getRect(visualizerFinder);
        final sliderRect = tester.getRect(seekSliderFinder);
        expect(vizRect.bottom, lessThanOrEqualTo(sliderRect.top + 8));

        // Incoming FFT frames animate smoothly without errors.
        gateway.fftController.add(
          List<double>.generate(16, (i) => i < 5 ? 0.9 : 0.35),
        );
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));

        // Pause settles animation cleanly.
        await player.pause();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(milliseconds: 250));
        expect(player.state.status, PlaybackStatus.paused);

        // Resume restarts animation cleanly.
        await player.resume();
        gateway.fftController.add(List<double>.filled(16, 0.75));
        await tester.pump(const Duration(milliseconds: 50));
        expect(player.state.status, PlaybackStatus.playing);

        // Switching tracks updates visualizer track identity smoothly.
        await player.skipToNext();
        await tester.pump(const Duration(milliseconds: 50));
        expect(visualizer.activeTrackId, 'local_10');

        // Unmounting FullPlayerScreen disposes ticker and listeners without leaks.
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pump();
      },
    );
  });
}
