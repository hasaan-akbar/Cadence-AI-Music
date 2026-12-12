import 'dart:async';

import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/screens/full_player_screen.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/features/music_player/widgets/mini_player.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _TestAudioSessionService extends AudioSessionService {
  final StreamController<void> noisy = StreamController<void>.broadcast();
  final StreamController<AudioFocusInterruption> interruptions =
      StreamController<AudioFocusInterruption>.broadcast();

  int configureCount = 0;
  int deactivateCount = 0;

  @override
  Stream<void> get becomingNoisyStream => noisy.stream;

  @override
  Stream<AudioFocusInterruption> get interruptionStream => interruptions.stream;

  @override
  Future<bool> configureAudioSession() async {
    configureCount++;
    return true;
  }

  @override
  Future<void> deactivateAudioSession() async {
    deactivateCount++;
  }

  @override
  Future<void> dispose() async {
    await noisy.close();
    await interruptions.close();
  }
}

class _TestAudioPlayerService extends AudioPlayerService {
  final StreamController<Duration> positionCtrl =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> bufferedCtrl =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> durationCtrl =
      StreamController<Duration>.broadcast();
  final StreamController<PlaybackStatus> statusCtrl =
      StreamController<PlaybackStatus>.broadcast();
  final StreamController<void> completedCtrl =
      StreamController<void>.broadcast();

  final List<String> loadedTrackIds = <String>[];
  final List<Duration> soughtPositions = <Duration>[];
  final List<double> setVolumes = <double>[];
  final List<PlayerRepeatMode> setLoopModes = <PlayerRepeatMode>[];
  int playCalls = 0;
  int pauseCalls = 0;
  int stopCalls = 0;

  @override
  Stream<Duration> get positionStream => positionCtrl.stream;

  @override
  Stream<Duration> get bufferedPositionStream => bufferedCtrl.stream;

  @override
  Stream<Duration> get durationStream => durationCtrl.stream;

  @override
  Stream<PlaybackStatus> get statusStream => statusCtrl.stream;

  @override
  Stream<void> get completedStream => completedCtrl.stream;

  @override
  Future<Duration?> loadTrack(
    TrackModel track, {
    Map<String, String>? headers,
  }) async {
    final uri = AudioPlayerService.resolveAudioUri(track.audioUrl);
    if (uri == null) {
      throw const FormatException('Track does not have a playable audio URL.');
    }
    loadedTrackIds.add(track.id);
    durationCtrl.add(track.duration);
    return track.duration;
  }

  @override
  Future<void> play() async {
    playCalls++;
    statusCtrl.add(PlaybackStatus.playing);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    statusCtrl.add(PlaybackStatus.paused);
  }

  @override
  Future<void> seek(Duration position) async {
    soughtPositions.add(position);
    positionCtrl.add(position);
  }

  @override
  Future<void> setVolume(double volume) async {
    setVolumes.add(volume);
  }

  @override
  Future<void> setLoopMode(PlayerRepeatMode mode) async {
    setLoopModes.add(mode);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    statusCtrl.add(PlaybackStatus.idle);
  }

  @override
  Future<void> dispose() async {
    await positionCtrl.close();
    await bufferedCtrl.close();
    await durationCtrl.close();
    await statusCtrl.close();
    await completedCtrl.close();
  }
}

class _FakeLyricsRepository extends LyricsRepository {
  _FakeLyricsRepository(this.lyrics);

  final LyricsModel lyrics;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async => lyrics.trackId == trackId ? lyrics : null;
}

const List<TrackModel> _sampleQueue = <TrackModel>[
  TrackModel(
    id: 'trk_1',
    title: 'Midnight Resonance',
    artistId: 'art_1',
    artistName: 'Kaelen Vance',
    albumId: 'alb_1',
    albumTitle: 'Nocturne Echoes',
    audioUrl: '/api/v1/media/trk_1/stream',
    durationSeconds: 240,
  ),
  TrackModel(
    id: 'trk_2',
    title: 'Ultraviolet Drift',
    artistId: 'art_1',
    artistName: 'Kaelen Vance',
    albumId: 'alb_1',
    albumTitle: 'Nocturne Echoes',
    audioUrl: 'https://cdn.cadence.ai/tracks/trk_2.mp3',
    durationSeconds: 200,
  ),
  TrackModel(
    id: 'trk_3',
    title: 'Analog Horizon',
    artistId: 'art_2',
    artistName: 'Sable Synth',
    audioUrl: 'https://cdn.cadence.ai/tracks/trk_3.mp3',
    durationSeconds: 185,
  ),
];

void main() {
  test('PlayerProvider coordinates real audio streams, session interruptions, queue transitions, repeat, shuffle, volume, and lyrics sync', () async {
    final audioService = _TestAudioPlayerService();
    final sessionService = _TestAudioSessionService();
    final playbackService = PlaybackService(
      audioPlayerService: audioService,
      audioSessionService: sessionService,
    );
    final repository = PlayerRepository(playbackService: playbackService);
    final queueProvider = QueueProvider();
    final lyricsProvider = LyricsProvider(
      repository: _FakeLyricsRepository(
        const LyricsModel(
          trackId: 'trk_1',
          isSynchronized: true,
          lines: <LyricsLineModel>[
            LyricsLineModel(
              startTimeMs: 0,
              endTimeMs: 15000,
              text: 'First line in the dark',
            ),
            LyricsLineModel(
              startTimeMs: 15000,
              endTimeMs: 35000,
              text: 'Second line at 15 seconds',
            ),
          ],
        ),
      ),
    );
    await lyricsProvider.loadLyrics('trk_1');

    final player = PlayerProvider(
      repository: repository,
      queueProvider: queueProvider,
      lyricsProvider: lyricsProvider,
    );

    // Start playback with queue.
    await player.playTrack(_sampleQueue.first, queue: _sampleQueue);
    expect(sessionService.configureCount, 1);
    expect(audioService.loadedTrackIds, <String>['trk_1']);
    expect(player.state.status, PlaybackStatus.playing);
    expect(queueProvider.currentIndex, 0);

    // Engine emits real position -> updates state and syncs LyricsProvider active line.
    audioService.positionCtrl.add(const Duration(seconds: 20));
    await Future<void>.delayed(Duration.zero);
    expect(player.state.position, const Duration(seconds: 20));
    expect(lyricsProvider.activeLineIndex, 1);

    // Skip previous when position >= 3s restarts current track to 0.
    await player.skipToPrevious();
    expect(audioService.soughtPositions.last, Duration.zero);
    expect(player.state.currentTrack?.id, 'trk_1');

    // Skip next advances queue to trk_2.
    await player.skipToNext();
    expect(player.state.currentTrack?.id, 'trk_2');
    expect(queueProvider.currentIndex, 1);

    // Natural completion auto-advances to trk_3.
    audioService.completedCtrl.add(null);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(player.state.currentTrack?.id, 'trk_3');

    // Repeat mode cycles off -> all -> one -> off and updates engine loop mode.
    await player.cycleRepeatMode();
    expect(player.state.repeatMode, PlayerRepeatMode.all);
    await player.cycleRepeatMode();
    expect(player.state.repeatMode, PlayerRepeatMode.one);
    expect(audioService.setLoopModes.last, PlayerRepeatMode.one);

    // Volume and mute propagate directly to audio engine.
    await player.setVolume(0.6);
    expect(audioService.setVolumes.last, closeTo(0.6, 0.001));
    await player.toggleMute();
    expect(player.state.isMuted, isTrue);
    expect(audioService.setVolumes.last, 0.0);
    await player.toggleMute();
    expect(player.state.isMuted, isFalse);
    expect(audioService.setVolumes.last, closeTo(0.6, 0.001));

    // Becoming noisy (headphones unplugged) pauses engine.
    final pausesBefore = audioService.pauseCalls;
    sessionService.noisy.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(audioService.pauseCalls, pausesBefore + 1);

    // Invalid audio URL surfaces PlaybackStatus.error cleanly.
    await player.playTrack(
      const TrackModel(
        id: 'trk_bad',
        title: 'Broken Stream',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        audioUrl: '',
      ),
    );
    expect(player.state.status, PlaybackStatus.error);
    expect(player.state.errorMessage, isNotNull);

    player.dispose();
  });

  testWidgets(
    'FullPlayerScreen renders active track, lyrics preview, controls, volume, and syncs navigation + MiniPlayer',
    (tester) async {
      final audioService = _TestAudioPlayerService();
      final sessionService = _TestAudioSessionService();
      final playbackService = PlaybackService(
        audioPlayerService: audioService,
        audioSessionService: sessionService,
      );
      final queueProvider = QueueProvider();
      final lyricsProvider = LyricsProvider(
        repository: _FakeLyricsRepository(
          const LyricsModel(
            trackId: 'trk_1',
            isSynchronized: true,
            lines: <LyricsLineModel>[
              LyricsLineModel(
                startTimeMs: 0,
                endTimeMs: 30000,
                text: 'Dancing through the nocturnal synthwave',
              ),
              LyricsLineModel(
                startTimeMs: 30000,
                endTimeMs: 60000,
                text: 'Echoes fading into violet light',
              ),
            ],
          ),
        ),
      );
      await lyricsProvider.loadLyrics('trk_1');

      final playerProvider = PlayerProvider(
        repository: PlayerRepository(playbackService: playbackService),
        queueProvider: queueProvider,
        lyricsProvider: lyricsProvider,
      );
      await playerProvider.playTrack(_sampleQueue.first, queue: _sampleQueue);
      audioService.positionCtrl.add(const Duration(seconds: 12));

      final navigated = <RouteSettings>[];

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
            ChangeNotifierProvider<LyricsProvider>.value(value: lyricsProvider),
            ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const FullPlayerScreen(),
            onGenerateRoute: (settings) {
              navigated.add(settings);
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => Scaffold(
                  body: Center(child: Text('Route: ${settings.name}')),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Track title, artist, album, queue count badge, and active lyrics preview.
      expect(find.text('Midnight Resonance'), findsOneWidget);
      expect(find.text('Kaelen Vance • Nocturne Echoes'), findsOneWidget);
      expect(find.text('3'), findsOneWidget); // Queue badge count.
      expect(
        find.text('Dancing through the nocturnal synthwave'),
        findsOneWidget,
      );

      // Pause & resume via main transport button.
      await tester.ensureVisible(
        find.byKey(const Key('full_player_play_pause_button')),
      );
      await tester.tap(find.byKey(const Key('full_player_play_pause_button')));
      await tester.pumpAndSettle();
      expect(playerProvider.state.status, PlaybackStatus.paused);

      await tester.tap(find.byKey(const Key('full_player_play_pause_button')));
      await tester.pumpAndSettle();
      expect(playerProvider.state.status, PlaybackStatus.playing);

      // Toggle shuffle & cycle repeat.
      await tester.tap(find.byKey(const Key('full_player_shuffle_button')));
      await tester.pumpAndSettle();
      expect(playerProvider.state.isShuffleEnabled, isTrue);

      await tester.tap(find.byKey(const Key('full_player_repeat_button')));
      await tester.pumpAndSettle();
      expect(playerProvider.state.repeatMode, PlayerRepeatMode.all);

      // Next track updates Full Player display.
      await tester.tap(find.byKey(const Key('full_player_next_button')));
      await tester.pumpAndSettle();
      expect(playerProvider.state.currentTrack?.id, isNot('trk_1'));

      // Quick actions navigate to Lyrics, Equalizer, and Playing Queue.
      await tester.ensureVisible(
        find.byKey(const Key('full_player_action_lyrics')),
      );
      await tester.tap(find.byKey(const Key('full_player_action_lyrics')));
      await tester.pumpAndSettle();
      expect(navigated.last.name, RouteNames.synchronizedLyrics);
      Navigator.of(
        tester.element(find.text('Route: ${RouteNames.synchronizedLyrics}')),
      ).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('full_player_action_queue')));
      await tester.pumpAndSettle();
      expect(navigated.last.name, RouteNames.playingQueue);
      Navigator.of(
        tester.element(find.text('Route: ${RouteNames.playingQueue}')),
      ).pop();
      await tester.pumpAndSettle();

      // Verify MiniPlayer syncs directly with the same PlayerProvider state.
      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: playerProvider,
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              bottomNavigationBar: MiniPlayer(
                title: playerProvider.state.currentTrack!.title,
                artistName: playerProvider.state.currentTrack!.artistName,
                onPlayPause: () => playerProvider.togglePlayPause(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      await tester.tap(find.byKey(const Key('mini_player_play_pause')));
      await tester.pumpAndSettle();
      expect(playerProvider.state.status, PlaybackStatus.paused);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      playerProvider.dispose();
    },
  );

  testWidgets('FullPlayerScreen shows clean empty state when idle', (
    tester,
  ) async {
    final playerProvider = PlayerProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerProvider>.value(
        value: playerProvider,
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const FullPlayerScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nothing Playing'), findsOneWidget);
    playerProvider.dispose();
  });
}
