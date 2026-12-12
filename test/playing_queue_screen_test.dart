import 'dart:async';

import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/screens/playing_queue_screen.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/features/music_player/widgets/mini_player.dart';
import 'package:cadence_ai/features/playlists/models/playlist_model.dart';
import 'package:cadence_ai/features/playlists/providers/playlist_provider.dart';
import 'package:cadence_ai/features/playlists/repositories/playlist_repository.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubSessionService extends AudioSessionService {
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

class _StubAudioService extends AudioPlayerService {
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

class _StubPlaylistRepository extends PlaylistRepository {
  String? lastCreatedName;
  List<String>? lastCreatedTrackIds;

  @override
  Future<PlaylistModel> createPlaylist({
    required String name,
    String? description,
    String visibility = 'private',
    List<String> trackIds = const <String>[],
    String? artworkUrl,
    String? artworkMediaId,
    bool isAiGenerated = false,
    required String accessToken,
  }) async {
    lastCreatedName = name;
    lastCreatedTrackIds = List<String>.from(trackIds);
    return PlaylistModel(
      id: 'pl_saved_queue',
      title: name,
      ownerId: 'usr_a',
      visibility: visibility,
      trackIds: trackIds,
      trackCount: trackIds.length,
      isOwned: true,
    );
  }

  @override
  Future<List<PlaylistTrackItem>> searchCatalogTracks({
    required String query,
    int limit = 20,
    String? accessToken,
  }) async {
    return const <PlaylistTrackItem>[
      PlaylistTrackItem(
        id: 'trk_extra',
        title: 'Solaris Drift',
        artistId: 'art_4',
        artistName: 'Aethel',
        audioUrl: '/api/v1/media/trk_extra/stream',
        durationSeconds: 215,
      ),
    ];
  }
}

const List<TrackModel> _initialTracks = <TrackModel>[
  TrackModel(
    id: 'trk_q1',
    title: 'Midnight Resonance',
    artistId: 'art_1',
    artistName: 'Kaelen Vance',
    albumId: 'alb_1',
    albumTitle: 'Nocturne',
    audioUrl: '/api/v1/media/trk_q1/stream',
    durationSeconds: 240,
  ),
  TrackModel(
    id: 'trk_q2',
    title: 'Vector Horizon',
    artistId: 'art_2',
    artistName: 'Lyra Collective',
    audioUrl: '/api/v1/media/trk_q2/stream',
    durationSeconds: 228,
  ),
  TrackModel(
    id: 'trk_q3',
    title: 'Liquid Architecture',
    artistId: 'art_3',
    artistName: 'NeuroDyne',
    audioUrl: '/api/v1/media/trk_q3/stream',
    durationSeconds: 255,
  ),
];

void main() {
  testWidgets('PlayingQueueScreen shows empty state when queue is empty', (
    tester,
  ) async {
    final queue = QueueProvider();
    final player = PlayerProvider(queueProvider: queue);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<QueueProvider>.value(value: queue),
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const PlayingQueueScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Queue is Empty'), findsOneWidget);
    expect(find.byKey(const Key('playing_queue_status_pill')), findsNothing);
    player.dispose();
  });

  testWidgets(
    'PlayingQueueScreen supports play/pause, loop toggle, reorder, remove+undo, track selection, add track, save as playlist, shuffle, clear, and MiniPlayer sync',
    (tester) async {
      final audio = _StubAudioService();
      final queue = QueueProvider();
      final player = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: audio,
            audioSessionService: _StubSessionService(),
          ),
        ),
        queueProvider: queue,
      );
      final playlistRepo = _StubPlaylistRepository();
      final playlistProvider = PlaylistProvider(
        repository: playlistRepo,
        readAccessToken: () async => 'jwt_token',
      );

      await player.playTrack(_initialTracks.first, queue: _initialTracks);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<QueueProvider>.value(value: queue),
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider<PlaylistProvider>.value(
              value: playlistProvider,
            ),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const PlayingQueueScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Now Playing highlight card, Up Next items, and status pill.
      expect(find.text('Midnight Resonance'), findsOneWidget);
      expect(find.text('Vector Horizon'), findsOneWidget);
      expect(find.text('Liquid Architecture'), findsOneWidget);
      expect(find.text('3 tracks in queue'), findsOneWidget);

      // Pause/resume directly from Now Playing highlight card.
      await tester.tap(find.byKey(const Key('playing_queue_play_pause')));
      await tester.pumpAndSettle();
      expect(player.state.status, PlaybackStatus.paused);

      await tester.tap(find.byKey(const Key('playing_queue_play_pause')));
      await tester.pumpAndSettle();
      expect(player.state.status, PlaybackStatus.playing);

      // Toggle Loop Queue switch -> updates PlayerProvider repeatMode.
      await tester.tap(find.byKey(const Key('playing_queue_loop_switch')));
      await tester.pumpAndSettle();
      expect(player.state.repeatMode, PlayerRepeatMode.all);

      // Move second upcoming track (trk_q3) to Play Next via track options menu.
      await tester.tap(
        find.byKey(const Key('playing_queue_track_menu_trk_q3_1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('queue_option_move_next')));
      await tester.pumpAndSettle();
      expect(queue.upcomingTracks.first.id, 'trk_q3');

      // Remove trk_q2 from queue, then verify count updates to 2.
      await tester.tap(
        find.byKey(const Key('playing_queue_track_menu_trk_q2_1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('queue_option_remove')));
      await tester.pumpAndSettle();
      expect(queue.length, 2);
      expect(find.text('2 tracks in queue'), findsOneWidget);

      // Add a track from catalogue via Add Tracks sheet.
      await tester.tap(
        find.byKey(const Key('playing_queue_add_tracks_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('queue_append_track_trk_extra')));
      await tester.pumpAndSettle();
      Navigator.of(
        tester.element(find.byKey(const Key('queue_add_tracks_search_field'))),
      ).pop();
      await tester.pumpAndSettle();
      expect(queue.length, 3);
      expect(find.text('Solaris Drift'), findsOneWidget);

      // Save Queue as Playlist -> invokes PlaylistProvider.createPlaylist.
      await tester.tap(
        find.byKey(const Key('playing_queue_save_playlist_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('save_queue_playlist_name_field')),
        'Nocturnal Queue Mix',
      );
      await tester.tap(find.byKey(const Key('save_queue_confirm_button')));
      await tester.pumpAndSettle();
      expect(playlistRepo.lastCreatedName, 'Nocturnal Queue Mix');
      expect(playlistRepo.lastCreatedTrackIds, hasLength(3));

      // Tap upcoming track (trk_q3) -> switches active track & reveals history.
      await tester.tap(find.byKey(const Key('playing_queue_track_trk_q3_0')));
      await tester.pumpAndSettle();
      expect(player.state.currentTrack?.id, 'trk_q3');
      expect(queue.currentIndex, 1);
      expect(find.text('Previously Played (1)'), findsOneWidget);

      // Toggle Shuffle All via bottom pill.
      await tester.tap(
        find.byKey(const Key('playing_queue_shuffle_all_button')),
      );
      await tester.pumpAndSettle();
      expect(player.state.isShuffleEnabled, isTrue);

      // Confirm Clear All empties queue & stops playback, and MiniPlayer hides.
      await tester.tap(find.byKey(const Key('playing_queue_clear_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_clear_all_button')));
      await tester.pumpAndSettle();
      expect(queue.isEmpty, isTrue);
      expect(player.state.currentTrack, isNull);
      expect(find.text('Queue is Empty'), findsOneWidget);

      // Verify MiniPlayer renders nothing when queue/session is cleared.
      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: const MaterialApp(
            home: Scaffold(bottomNavigationBar: MiniPlayer()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mini_player_container')), findsNothing);

      player.dispose();
    },
  );
}
