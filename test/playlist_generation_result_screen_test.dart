import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_playlist/models/playlist_generation_model.dart';
import 'package:cadence_ai/features/ai_playlist/providers/ai_playlist_provider.dart';
import 'package:cadence_ai/features/ai_playlist/repositories/ai_playlist_repository.dart';
import 'package:cadence_ai/features/ai_playlist/screens/playlist_generation_result_screen.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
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

class _StubAudioPlayer extends AudioPlayerService {
  final StreamController<Duration> _pos =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _buf =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _dur =
      StreamController<Duration>.broadcast();
  final StreamController<PlaybackStatus> _status =
      StreamController<PlaybackStatus>.broadcast();
  final StreamController<void> _done = StreamController<void>.broadcast();

  final List<String> playedTrackIds = <String>[];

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
  }) async {
    playedTrackIds.add(track.id);
    _dur.add(track.duration);
    return track.duration;
  }

  @override
  Future<void> play() async => _status.add(PlaybackStatus.playing);

  @override
  Future<void> pause() async => _status.add(PlaybackStatus.paused);

  @override
  Future<void> seek(Duration position) async => _pos.add(position);

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setLoopMode(PlayerRepeatMode mode) async {}

  @override
  Future<void> stop() async => _status.add(PlaybackStatus.idle);

  @override
  Future<void> dispose() async {
    await _pos.close();
    await _buf.close();
    await _dur.close();
    await _status.close();
    await _done.close();
  }
}

class _FakeAiPlaylistRepository extends AiPlaylistRepository {
  _FakeAiPlaylistRepository();

  bool failNext = false;
  int callCount = 0;

  @override
  Future<PlaylistGenerationModel> generate(
    PlaylistGenerationModel request, {
    String? accessToken,
  }) async {
    callCount++;
    if (failNext) {
      failNext = false;
      throw const NetworkException('Regeneration failed temporarily.');
    }

    final refreshed = callCount > 1;
    return request.copyWith(
      proposalId: refreshed ? 'prop_refreshed' : 'prop_initial',
      title: refreshed
          ? 'Nocturnal Focus — Take 2'
          : 'Nocturnal Focus — Curated',
      description: 'Curated from real Cadence catalogue tracks.',
      tracks: refreshed
          ? const <GeneratedTrackItem>[
              GeneratedTrackItem(
                id: 'trk_3',
                title: 'Analog Drift',
                artistId: 'art_3',
                artistName: 'Sora Kael',
                audioUrl: 'https://cdn.cadence.local/analog.mp3',
                durationSeconds: 260,
                bpm: 108,
                isLossless: true,
                matchReason: 'Refreshed catalogue match',
              ),
            ]
          : const <GeneratedTrackItem>[
              GeneratedTrackItem(
                id: 'trk_1',
                title: 'Midnight Focus',
                artistId: 'art_1',
                artistName: 'Kaelen Vance',
                audioUrl: 'https://cdn.cadence.local/midnight.mp3',
                durationSeconds: 240,
                bpm: 112,
                isLossless: true,
                matchReason: 'Matches Focus mood',
              ),
              GeneratedTrackItem(
                id: 'trk_2',
                title: 'Vector Horizon',
                artistId: 'art_2',
                artistName: 'Lyra Collective',
                audioUrl: 'https://cdn.cadence.local/vector.mp3',
                durationSeconds: 210,
                bpm: 118,
                isInstrumental: true,
                matchReason: 'Matches prompt keywords',
              ),
            ],
      generatedTrackIds: refreshed
          ? const <String>['trk_3']
          : const <String>['trk_1', 'trk_2'],
      totalDurationSeconds: refreshed ? 260 : 450,
    );
  }
}

class _FakePlaylistRepository extends PlaylistRepository {
  final List<Map<String, dynamic>> createdPayloads = <Map<String, dynamic>>[];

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
    createdPayloads.add(<String, dynamic>{
      'name': name,
      'description': description,
      'visibility': visibility,
      'trackIds': trackIds,
      'isAiGenerated': isAiGenerated,
    });
    return PlaylistModel(
      id: 'pl_saved_1',
      title: name,
      ownerId: 'usr_a',
      description: description,
      trackIds: trackIds,
      trackCount: trackIds.length,
      totalDurationSeconds: 450,
      isPublic: visibility == 'public',
      visibility: visibility,
      isAiGenerated: isAiGenerated,
      isOwned: true,
    );
  }
}

Widget _wrapResultScreen({
  required AiPlaylistProvider aiPlaylistProvider,
  PlaylistProvider? playlistProvider,
  PlayerProvider? playerProvider,
  QueueProvider? queueProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AiPlaylistProvider>.value(
        value: aiPlaylistProvider,
      ),
      if (playlistProvider != null)
        ChangeNotifierProvider<PlaylistProvider>.value(value: playlistProvider),
      if (queueProvider != null)
        ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
      if (playerProvider != null)
        ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
    ],
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: PlaylistGenerationResultScreen(provider: aiPlaylistProvider),
    ),
  );
}

void main() {
  testWidgets('shows honest empty state when no proposal has been generated', (
    tester,
  ) async {
    final provider = AiPlaylistProvider(
      repository: _FakeAiPlaylistRepository(),
      readAccessToken: () async => 'jwt',
    );

    await tester.pumpWidget(_wrapResultScreen(aiPlaylistProvider: provider));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('result_empty_state')), findsOneWidget);
    expect(find.text('No Generated Playlist Yet'), findsOneWidget);
  });

  testWidgets(
    'displays real generated tracks, plays all and individual tracks, removes track, and persists via PlaylistProvider while syncing shared state',
    (tester) async {
      final aiRepo = _FakeAiPlaylistRepository();
      final aiProvider = AiPlaylistProvider(
        repository: aiRepo,
        readAccessToken: () async => 'jwt',
      );
      aiProvider.setPrompt('Deep focus ambient coding session');
      await aiProvider.generateFromCurrentOptions();

      final playlistRepo = _FakePlaylistRepository();
      final playlistProvider = PlaylistProvider(
        repository: playlistRepo,
        readAccessToken: () async => 'jwt',
      );

      final stubAudio = _StubAudioPlayer();
      final stubSession = _StubAudioSession();
      final queueProvider = QueueProvider();
      final playerProvider = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: stubAudio,
            audioSessionService: stubSession,
          ),
        ),
        queueProvider: queueProvider,
      );

      addTearDown(() async {
        playerProvider.dispose();
        await stubAudio.dispose();
        await stubSession.dispose();
      });

      await tester.pumpWidget(
        _wrapResultScreen(
          aiPlaylistProvider: aiProvider,
          playlistProvider: playlistProvider,
          playerProvider: playerProvider,
          queueProvider: queueProvider,
        ),
      );
      await tester.pumpAndSettle();

      // Displays generated playlist header & tracks
      expect(find.text('Nocturnal Focus — Curated'), findsOneWidget);
      expect(find.text('2 Tracks • 07:30'), findsOneWidget);
      expect(find.text('Midnight Focus'), findsOneWidget);
      expect(find.text('Vector Horizon'), findsOneWidget);

      // Play All starts track 1 and seeds the queue
      await tester.tap(find.byKey(const Key('result_play_all_button')));
      await tester.pumpAndSettle();
      expect(stubAudio.playedTrackIds, contains('trk_1'));
      expect(queueProvider.length, 2);

      // Tap individual track 2 to play it directly
      await tester.drag(
        find.byKey(const Key('result_scroll_view')),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('result_track_tile_trk_2')));
      await tester.pumpAndSettle();
      expect(stubAudio.playedTrackIds.last, 'trk_2');

      // Scroll back to primary action row and save playlist through existing PlaylistProvider architecture
      await tester.drag(
        find.byKey(const Key('result_scroll_view')),
        const Offset(0, 180),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('result_save_playlist_button')));
      await tester.pumpAndSettle();
      expect(find.text('Save Generated Playlist'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('result_save_title_input')),
        'My Confirmed AI Focus Mix',
      );
      await tester.tap(find.byKey(const Key('result_save_confirm_button')));
      await tester.pumpAndSettle();

      expect(playlistRepo.createdPayloads.length, 1);
      final savedPayload = playlistRepo.createdPayloads.first;
      expect(savedPayload['name'], 'My Confirmed AI Focus Mix');
      expect(savedPayload['isAiGenerated'], isTrue);
      expect(savedPayload['trackIds'], <String>['trk_1', 'trk_2']);

      // Shared AiPlaylistProvider state synchronized with saved playlist ID
      expect(aiProvider.isSaved, isTrue);
      expect(aiProvider.savedPlaylistId, 'pl_saved_1');
      expect(find.text('SAVED PLAYLIST'), findsOneWidget);
    },
  );

  testWidgets(
    'supports regenerating proposal and surfaces errors cleanly with retry',
    (tester) async {
      final aiRepo = _FakeAiPlaylistRepository();
      final aiProvider = AiPlaylistProvider(
        repository: aiRepo,
        readAccessToken: () async => 'jwt',
      );
      aiProvider.setPrompt('Late night synthwave flow');
      await aiProvider.generateFromCurrentOptions();

      await tester.pumpWidget(
        _wrapResultScreen(aiPlaylistProvider: aiProvider),
      );
      await tester.pumpAndSettle();
      expect(find.text('Midnight Focus'), findsOneWidget);

      // Fail next regeneration -> shows error banner without losing existing proposal
      aiRepo.failNext = true;
      await tester.tap(find.byKey(const Key('result_regenerate_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('result_error_banner')), findsOneWidget);
      expect(find.text('Regeneration failed temporarily.'), findsOneWidget);

      // Tap Retry -> succeeds and replaces proposal with refreshed tracks
      await tester.tap(find.byKey(const Key('result_error_action_button')));
      await tester.pumpAndSettle();
      expect(find.text('Nocturnal Focus — Take 2'), findsOneWidget);
      expect(find.text('Analog Drift'), findsOneWidget);
      expect(aiProvider.isSaved, isFalse);
    },
  );
}
