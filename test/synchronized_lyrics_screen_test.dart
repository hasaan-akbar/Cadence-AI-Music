import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_sync_service.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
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

  final List<Duration> sought = <Duration>[];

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
    durationCtrl.add(track.duration);
    return track.duration;
  }

  @override
  Future<void> play() async => statusCtrl.add(PlaybackStatus.playing);

  @override
  Future<void> pause() async => statusCtrl.add(PlaybackStatus.paused);

  @override
  Future<void> seek(Duration position) async {
    sought.add(position);
    positionCtrl.add(position);
  }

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

class _MapLyricsRepository extends LyricsRepository {
  _MapLyricsRepository(this.byTrackId, {this.failNext = false});

  final Map<String, LyricsModel?> byTrackId;
  bool failNext;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    if (failNext) {
      failNext = false;
      throw const NetworkException('Temporary lyrics network failure.');
    }
    return byTrackId[trackId];
  }
}

const TrackModel _trackA = TrackModel(
  id: 'trk_sync_1',
  title: 'Midnight Resonance',
  artistId: 'art_1',
  artistName: 'Kaelen Vance',
  audioUrl: '/api/v1/media/trk_sync_1/stream',
  durationSeconds: 180,
);

const TrackModel _trackB = TrackModel(
  id: 'trk_sync_2',
  title: 'Silent Echo',
  artistId: 'art_2',
  artistName: 'Sable Synth',
  audioUrl: '/api/v1/media/trk_sync_2/stream',
  durationSeconds: 200,
);

const LyricsModel _lyricsA = LyricsModel(
  lyricsId: 'lyr_a',
  trackId: 'trk_sync_1',
  language: MusicLanguage.urdu,
  outputMode: LyricsOutputMode.source,
  isSynchronized: true,
  isAiGenerated: true,
  sourceLabel: 'Cadence AI Lyrics',
  translationLanguage: 'en',
  narrativeSummary: 'Nocturnal synth reflection.',
  lines: <LyricsLineModel>[
    LyricsLineModel(
      startTimeMs: 0,
      endTimeMs: 10000,
      text: 'Drifting past the neon rain,',
      romanText: 'Neon barish ke paar behte hue,',
      translation: 'Flotando bajo la lluvia de neon,',
    ),
    LyricsLineModel(
      startTimeMs: 10000,
      endTimeMs: 25000,
      text: 'Dancing with shadows through the ultraviolet rain...',
      romanText: 'Ultraviolet barish mein saayon ke sath,',
      translation: 'Bailando con sombras bajo la lluvia ultravioleta...',
    ),
    LyricsLineModel(
      startTimeMs: 25000,
      endTimeMs: 40000,
      text: 'Frequencies folding where the echoes remain.',
      romanText: 'Jahan goonj baqi rehti hai.',
      translation: 'Frecuencias donde quedan los ecos.',
    ),
  ],
);

void main() {
  test('LyricsSyncService resolves timestamps accurately across playback, gaps, seeks, and static mode', () {
    const sync = LyricsSyncService();
    final lines = _lyricsA.lines;

    expect(sync.findActiveLineIndex(lines, const Duration(seconds: 5)), 0);
    expect(sync.findActiveLineIndex(lines, const Duration(seconds: 15)), 1);
    expect(sync.findActiveLineIndex(lines, const Duration(seconds: 30)), 2);
    // Seeking backwards snaps immediately back to line 0.
    expect(sync.findActiveLineIndex(lines, const Duration(seconds: 2)), 0);
    // Static mode disables active line highlighting.
    expect(
      sync.findActiveLineIndex(
        lines,
        const Duration(seconds: 15),
        isSynchronized: false,
      ),
      -1,
    );
    expect(
      sync.computeLineProgress(lines, 1, const Duration(milliseconds: 17500)),
      closeTo(0.5, 0.01),
    );
  });

  testWidgets(
    'SynchronizedLyricsScreen syncs active line on playback/seek, supports tap-to-seek, translation & Roman modes, Share Clip, and reloads on track change',
    (tester) async {
      final audio = _StubAudioPlayer();
      final queue = QueueProvider();
      final repo = _MapLyricsRepository(<String, LyricsModel?>{
        'trk_sync_1': _lyricsA,
        'trk_sync_2': null, // Missing lyrics on next track!
      });
      final lyricsProvider = LyricsProvider(repository: repo);
      final player = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: audio,
            audioSessionService: _StubSession(),
          ),
        ),
        queueProvider: queue,
        lyricsProvider: lyricsProvider,
      );

      await player.playTrack(
        _trackA,
        queue: const <TrackModel>[_trackA, _trackB],
      );
      audio.positionCtrl.add(const Duration(seconds: 15));

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<QueueProvider>.value(value: queue),
            ChangeNotifierProvider<LyricsProvider>.value(value: lyricsProvider),
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const SynchronizedLyricsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default Roman mode activates for Urdu track with Roman transliteration (FR-LYR-05).
      expect(lyricsProvider.outputMode, LyricsOutputMode.roman);
      expect(lyricsProvider.activeLineIndex, 1);
      expect(find.text('NOW SINGING • 00:10'), findsOneWidget);
      expect(
        find.text('Ultraviolet barish mein saayon ke sath,'),
        findsOneWidget,
      );

      // Switch to Source mode + toggle Dual Translation.
      await tester.tap(find.byKey(const Key('lyrics_mode_source')));
      await tester.pumpAndSettle();
      expect(
        find.text('Dancing with shadows through the ultraviolet rain...'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('lyrics_translate_toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('lyrics_translation_badge')), findsOneWidget);
      expect(
        find.text('Bailando con sombras bajo la lluvia ultravioleta...'),
        findsOneWidget,
      );

      // Tap line 2 -> seeks real audio engine to 25000ms and updates active line.
      await tester.ensureVisible(find.byKey(const Key('lyrics_line_2')));
      await tester.tap(find.byKey(const Key('lyrics_line_2')));
      await tester.pumpAndSettle();
      expect(audio.sought.last, const Duration(milliseconds: 25000));
      expect(lyricsProvider.activeLineIndex, 2);

      // Open Share Clip modal sheet.
      await tester.tap(find.byKey(const Key('lyrics_share_clip_button')));
      await tester.pumpAndSettle();
      expect(find.text('Lyric Snippet Card'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('lyrics_copy_snippet_button')),
      );
      await tester.tap(find.byKey(const Key('lyrics_copy_snippet_button')));
      await tester.pumpAndSettle();
      expect(find.text('Copied lyric excerpt to clipboard.'), findsOneWidget);
      ScaffoldMessenger.of(
        tester.element(find.byType(SynchronizedLyricsScreen)),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();

      // Skip to next track (trk_sync_2 which has no lyrics) -> auto-reloads and shows missing state!
      await tester.tap(find.byKey(const Key('lyrics_next_button')));
      await tester.pumpAndSettle();
      expect(player.state.currentTrack?.id, 'trk_sync_2');
      expect(find.text('No Lyrics Available'), findsOneWidget);

      player.dispose();
    },
  );

  testWidgets(
    'SynchronizedLyricsScreen handles network error and retries cleanly',
    (tester) async {
      final repo = _MapLyricsRepository(<String, LyricsModel?>{
        'trk_sync_1': _lyricsA,
      }, failNext: true);
      final lyricsProvider = LyricsProvider(repository: repo);

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: lyricsProvider,
          child: const MaterialApp(
            home: SynchronizedLyricsScreen(trackId: 'trk_sync_1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could Not Load Lyrics'), findsOneWidget);
      await tester.tap(find.byKey(const Key('lyrics_retry_button')));
      await tester.pumpAndSettle();
      expect(find.text('Could Not Load Lyrics'), findsNothing);
      expect(lyricsProvider.hasLyrics, isTrue);
    },
  );
}
