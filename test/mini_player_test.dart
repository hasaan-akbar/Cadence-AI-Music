import 'dart:async';

import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/library/providers/library_provider.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/screens/full_player_screen.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/features/music_player/widgets/mini_player.dart';
import 'package:cadence_ai/features/playlists/providers/playlist_provider.dart';
import 'package:cadence_ai/features/profile/providers/profile_provider.dart';
import 'package:cadence_ai/features/search/providers/search_provider.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:cadence_ai/shared/widgets/main_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubSession extends AudioSessionService {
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

class _StubAudioPlayer extends AudioPlayerService {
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

  int loadCalls = 0;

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
    loadCalls++;
    durationCtrl.add(track.duration);
    return track.duration;
  }

  @override
  Future<void> play() async => statusCtrl.add(PlaybackStatus.playing);

  @override
  Future<void> pause() async => statusCtrl.add(PlaybackStatus.paused);

  @override
  Future<void> seek(Duration position) async => positionCtrl.add(position);

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setLoopMode(PlayerRepeatMode mode) async {}

  @override
  Future<void> stop() async => statusCtrl.add(PlaybackStatus.idle);

  @override
  Future<void> dispose() async {
    await positionCtrl.close();
    await bufferedCtrl.close();
    await durationCtrl.close();
    await statusCtrl.close();
    await completedCtrl.close();
  }
}

const List<TrackModel> _miniQueue = <TrackModel>[
  TrackModel(
    id: 'trk_m1',
    title: 'Midnight Resonance',
    artistId: 'art_1',
    artistName: 'Kaelen Vance',
    albumId: 'alb_1',
    albumTitle: 'AI Synthwave',
    audioUrl: '/api/v1/media/trk_m1/stream',
    durationSeconds: 200,
  ),
  TrackModel(
    id: 'trk_m2',
    title: 'Vector Horizon',
    artistId: 'art_2',
    artistName: 'Lyra Collective',
    albumId: 'alb_2',
    albumTitle: 'Neon Horizon',
    audioUrl: '/api/v1/media/trk_m2/stream',
    durationSeconds: 240,
  ),
];

void main() {
  testWidgets(
    'MiniPlayer binds directly to PlayerProvider, syncs progress & controls, opens Queue & FullPlayer, and opens Compact Session sheet on long-press',
    (tester) async {
      final audio = _StubAudioPlayer();
      final queue = QueueProvider();
      final player = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: audio,
            audioSessionService: _StubSession(),
          ),
        ),
        queueProvider: queue,
      );

      await player.playTrack(_miniQueue.first, queue: _miniQueue);
      audio.positionCtrl.add(const Duration(seconds: 100));

      final routes = <String?>[];

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<QueueProvider>.value(value: queue),
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const Scaffold(
              body: Center(child: Text('Host Screen')),
              bottomNavigationBar: MiniPlayer(),
            ),
            onGenerateRoute: (settings) {
              routes.add(settings.name);
              if (settings.name == RouteNames.fullPlayer) {
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const FullPlayerScreen(),
                );
              }
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => Scaffold(
                  body: Center(child: Text('Page ${settings.name}')),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Displays active track metadata and 50% live progress.
      expect(find.text('Midnight Resonance'), findsOneWidget);
      expect(find.text('Kaelen Vance • AI Synthwave'), findsOneWidget);
      final progressIndicator = tester.widget<LinearProgressIndicator>(
        find.descendant(
          of: find.byKey(const Key('mini_player_progress_bar')),
          matching: find.byType(LinearProgressIndicator),
        ),
      );
      expect(progressIndicator.value, closeTo(0.5, 0.01));

      // Pause & resume via MiniPlayer button.
      await tester.tap(find.byKey(const Key('mini_player_play_pause')));
      await tester.pumpAndSettle();
      expect(player.state.status, PlaybackStatus.paused);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      await tester.tap(find.byKey(const Key('mini_player_play_pause')));
      await tester.pumpAndSettle();
      expect(player.state.status, PlaybackStatus.playing);

      // Queue button navigates to Playing Queue.
      await tester.tap(find.byKey(const Key('mini_player_queue')));
      await tester.pumpAndSettle();
      expect(routes.last, RouteNames.playingQueue);
      Navigator.of(tester.element(find.text('Page ${RouteNames.playingQueue}')))
          .pop();
      await tester.pumpAndSettle();

      // Long-press opens Compact Session Controller sheet with live Up Next item.
      await tester.longPress(find.byKey(const Key('mini_player_container')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('compact_player_sheet')), findsOneWidget);
      expect(find.text('Up Next in Queue'), findsOneWidget);
      expect(find.text('Vector Horizon'), findsOneWidget);

      // Open Full Screen Player from Compact sheet without reloading audio.
      final loadsBeforeExpand = audio.loadCalls;
      await tester.tap(find.byKey(const Key('compact_player_open_full')));
      await tester.pumpAndSettle();
      expect(routes.last, RouteNames.fullPlayer);
      expect(find.byType(FullPlayerScreen), findsOneWidget);
      expect(audio.loadCalls, loadsBeforeExpand);

      // Pop back to MiniPlayer and skip Next.
      await tester.tap(find.byKey(const Key('full_player_dismiss_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('mini_player_next')));
      await tester.pumpAndSettle();
      expect(player.state.currentTrack?.id, 'trk_m2');
      expect(find.text('Vector Horizon'), findsOneWidget);

      // Tap MiniPlayer container directly expands into FullPlayerScreen.
      await tester.tap(find.byKey(const Key('mini_player_container')));
      await tester.pumpAndSettle();
      expect(find.byType(FullPlayerScreen), findsOneWidget);
      expect(find.text('Vector Horizon'), findsOneWidget);

      player.dispose();
    },
  );

  testWidgets(
    'MainShell keeps MiniPlayer visible and synchronized across tab navigation without restarting playback',
    (tester) async {
      final audio = _StubAudioPlayer();
      final queue = QueueProvider();
      final player = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: audio,
            audioSessionService: _StubSession(),
          ),
        ),
        queueProvider: queue,
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
            ChangeNotifierProvider<QueueProvider>.value(value: queue),
            ChangeNotifierProvider<LyricsProvider>(
              create: (_) => LyricsProvider(),
            ),
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider<LibraryProvider>(
              create: (_) => LibraryProvider(),
            ),
            ChangeNotifierProvider<PlaylistProvider>(
              create: (_) => PlaylistProvider(),
            ),
            ChangeNotifierProvider<SearchProvider>(
              create: (_) => SearchProvider(),
            ),
            ChangeNotifierProvider<ProfileProvider>(
              create: (_) => ProfileProvider(),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const MainShell(),
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const FullPlayerScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Hidden when no track is active.
      expect(find.byType(MiniPlayer), findsNothing);

      // Start playback -> MiniPlayer appears.
      await player.playTrack(_miniQueue.first, queue: _miniQueue);
      await tester.pumpAndSettle();
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(find.text('Midnight Resonance'), findsOneWidget);
      final loadsAfterStart = audio.loadCalls;

      // Switch primary tabs -> MiniPlayer persists and playback does not restart.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Search'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(audio.loadCalls, loadsAfterStart);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Profile'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(audio.loadCalls, loadsAfterStart);

      player.dispose();
    },
  );
}
