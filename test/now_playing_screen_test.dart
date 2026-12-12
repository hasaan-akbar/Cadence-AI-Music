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
import 'package:cadence_ai/features/music_player/screens/now_playing_screen.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/features/playlists/models/playlist_model.dart';
import 'package:cadence_ai/features/playlists/providers/playlist_provider.dart';
import 'package:cadence_ai/features/playlists/repositories/playlist_repository.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubAudioSessionService extends AudioSessionService {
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

class _StubAudioPlayerService extends AudioPlayerService {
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

  final List<Duration> soughtPositions = <Duration>[];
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
  Future<void> seek(Duration position) async {
    soughtPositions.add(position);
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

class _StubLyricsRepository extends LyricsRepository {
  _StubLyricsRepository(this.lyrics);

  final LyricsModel lyrics;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async => lyrics.trackId == trackId ? lyrics : null;
}

class _StubPlaylistRepository extends PlaylistRepository {
  final List<String> addedPairs = <String>[];

  @override
  Future<PlaylistsHubPayload> fetchPlaylistsHub({
    PlaylistsFilter filter = PlaylistsFilter.all,
    PlaylistsSort sort = PlaylistsSort.recent,
    String query = '',
    int limit = 50,
    String? accessToken,
  }) async {
    return const PlaylistsHubPayload(
      playlists: <PlaylistModel>[
        PlaylistModel(
          id: 'pl_night',
          title: 'Late Night Focus',
          ownerId: 'usr_a',
          trackIds: <String>['trk_existing'],
          trackCount: 1,
          isOwned: true,
        ),
      ],
      counts: PlaylistsHubCounts(all: 1, owned: 1),
      activeFilter: PlaylistsFilter.all,
      activeSort: PlaylistsSort.recent,
      query: '',
      isAuthenticated: true,
    );
  }

  @override
  Future<PlaylistDetailsPayload> addTrackToPlaylist({
    required String playlistId,
    required String trackId,
    required String accessToken,
  }) async {
    addedPairs.add('$playlistId:$trackId');
    return const PlaylistDetailsPayload(
      playlist: PlaylistModel(
        id: 'pl_night',
        title: 'Late Night Focus',
        ownerId: 'usr_a',
        trackIds: <String>['trk_existing', 'trk_np_1'],
        trackCount: 2,
        isOwned: true,
      ),
      tracks: <PlaylistTrackItem>[],
      canEdit: true,
    );
  }
}

const List<TrackModel> _tracks = <TrackModel>[
  TrackModel(
    id: 'trk_np_1',
    title: 'Midnight Resonance',
    artistId: 'art_1',
    artistName: 'Kaelen Vance',
    albumId: 'alb_1',
    albumTitle: 'Neural Synth v4',
    audioUrl: '/api/v1/media/trk_np_1/stream',
    durationSeconds: 240,
  ),
  TrackModel(
    id: 'trk_np_2',
    title: 'Ultraviolet Drift',
    artistId: 'art_1',
    artistName: 'Kaelen Vance',
    albumId: 'alb_1',
    albumTitle: 'Neural Synth v4',
    audioUrl: '/api/v1/media/trk_np_2/stream',
    durationSeconds: 210,
  ),
];

void main() {
  testWidgets(
    'NowPlayingScreen shares the single PlayerProvider session with FullPlayerScreen, supports waveform seek, playlist/queue sheet, and route navigation',
    (tester) async {
      final audioService = _StubAudioPlayerService();
      final sessionService = _StubAudioSessionService();
      final queueProvider = QueueProvider();
      final lyricsProvider = LyricsProvider(
        repository: _StubLyricsRepository(
          const LyricsModel(
            trackId: 'trk_np_1',
            isSynchronized: true,
            lines: <LyricsLineModel>[
              LyricsLineModel(
                startTimeMs: 0,
                endTimeMs: 30000,
                text: 'Dancing with shadows through the ultraviolet rain...',
              ),
              LyricsLineModel(
                startTimeMs: 30000,
                endTimeMs: 60000,
                text: 'Frequencies folding where the echoes remain.',
              ),
            ],
          ),
        ),
      );
      await lyricsProvider.loadLyrics('trk_np_1');

      final playlistRepo = _StubPlaylistRepository();
      final playlistProvider = PlaylistProvider(
        repository: playlistRepo,
        readAccessToken: () async => 'jwt_test_token',
      );

      final playerProvider = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: audioService,
            audioSessionService: sessionService,
          ),
        ),
        queueProvider: queueProvider,
        lyricsProvider: lyricsProvider,
        readAccessToken: () async => 'jwt_test_token',
      );

      await playerProvider.playTrack(
        _tracks.first,
        queue: _tracks,
        contextLabel: 'Late Night Focus',
      );
      audioService.positionCtrl.add(const Duration(seconds: 15));

      final navigated = <String?>[];

      Widget buildHarness(Widget home) {
        return MultiProvider(
          providers: [
            ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
            ChangeNotifierProvider<LyricsProvider>.value(value: lyricsProvider),
            ChangeNotifierProvider<PlaylistProvider>.value(
              value: playlistProvider,
            ),
            ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: home,
            onGenerateRoute: (settings) {
              navigated.add(settings.name);
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => Scaffold(
                  body: Center(child: Text('Dest: ${settings.name}')),
                ),
              );
            },
          ),
        );
      }

      await tester.pumpWidget(buildHarness(const NowPlayingScreen()));
      await tester.pumpAndSettle();

      // Context label, live status pill, editorial title, artist/album, lyrics snippet.
      expect(find.text('Now Playing'), findsOneWidget);
      expect(find.text('PLAYING FROM LATE NIGHT FOCUS'), findsOneWidget);
      expect(find.text('Playing'), findsOneWidget);
      expect(find.text('Midnight Resonance'), findsOneWidget);
      expect(find.text('Kaelen Vance • Neural Synth v4'), findsOneWidget);
      expect(find.text('EQ Studio'), findsOneWidget);
      expect(
        find.text('Dancing with shadows through the ultraviolet rain...'),
        findsOneWidget,
      );

      // Tap waveform scrubber -> invokes real seek on the single audio engine.
      await tester.tap(find.byKey(const Key('full_player_waveform_scrubber')));
      await tester.pumpAndSettle();
      expect(audioService.soughtPositions, isNotEmpty);

      // Pause in NowPlayingScreen, then switch to FullPlayerScreen and verify
      // the exact same session state is reflected without reloading the track.
      final loadsBefore = audioService.loadCalls;
      await tester.ensureVisible(
        find.byKey(const Key('full_player_play_pause_button')),
      );
      await tester.tap(find.byKey(const Key('full_player_play_pause_button')));
      await tester.pumpAndSettle();
      expect(playerProvider.state.status, PlaybackStatus.paused);

      await tester.pumpWidget(buildHarness(const FullPlayerScreen()));
      await tester.pumpAndSettle();
      expect(audioService.loadCalls, loadsBefore);
      expect(find.text('Paused'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      // Resume from FullPlayerScreen -> shared state returns to playing.
      await tester.ensureVisible(
        find.byKey(const Key('full_player_play_pause_button')),
      );
      await tester.tap(find.byKey(const Key('full_player_play_pause_button')));
      await tester.pumpAndSettle();
      expect(playerProvider.state.status, PlaybackStatus.playing);

      // Open Add-to-Playlist / Queue sheet and add track to owned playlist via PlaylistProvider.
      await tester.ensureVisible(
        find.byKey(const Key('full_player_add_queue_button')),
      );
      await tester.tap(find.byKey(const Key('full_player_add_queue_button')));
      await tester.pumpAndSettle();
      expect(find.text('Play Next'), findsOneWidget);
      expect(find.text('Late Night Focus'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('now_playing_add_to_playlist_pl_night')),
      );
      await tester.pumpAndSettle();
      expect(playlistRepo.addedPairs, <String>['pl_night:trk_np_1']);
      expect(playlistProvider.playlists.first.trackCount, 2);

      // Profile button navigates to RouteNames.profile.
      await tester.tap(find.byKey(const Key('full_player_profile_button')));
      await tester.pumpAndSettle();
      expect(navigated.last, RouteNames.profile);

      playerProvider.dispose();
    },
  );
}
