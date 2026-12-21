import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/features/local_music/models/local_track_model.dart';
import 'package:cadence_ai/features/local_music/providers/local_music_provider.dart';
import 'package:cadence_ai/features/local_music/repositories/local_music_repository.dart';
import 'package:cadence_ai/features/local_music/screens/local_music_library_screen.dart';
import 'package:cadence_ai/features/local_music/services/local_music_import_service.dart';
import 'package:cadence_ai/features/local_music/services/local_music_platform_channel.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Stage3FakeGateway implements LocalMusicPlatformGateway {
  _Stage3FakeGateway({required this.storageDir});

  final String storageDir;
  DeviceAudioScanResponse nextScanResponse = const DeviceAudioScanResponse();
  final Map<String, bool> accessibleByUri = <String, bool>{};

  @override
  Future<DeviceAudioScanResponse> scanDeviceAudio() async => nextScanResponse;

  @override
  Stream<LocalScanProgress> get scanProgressStream =>
      const Stream<LocalScanProgress>.empty();

  @override
  Future<AudioPickerResponse> pickAudioFiles() async =>
      const AudioPickerResponse(cancelled: true);

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<String> uris,
  ) async => const <ExtractedAudioMetadata>[];

  @override
  Future<Map<String, String?>> extractArtworkBatch(
    List<ArtworkExtractionRequest> requests,
  ) async => const <String, String?>{};

  @override
  Future<Map<String, bool>> checkUrisAccessible(List<String> uris) async =>
      <String, bool>{for (final u in uris) u: accessibleByUri[u] ?? true};

  @override
  Future<void> releaseUriPermission({String? uri, String? artworkPath}) async {}

  @override
  Future<String?> getStorageDirectory() async => storageDir;
}

class _CapturingPlaybackService extends PlaybackService {
  _CapturingPlaybackService()
    : super(
        audioPlayerService: AudioPlayerService(),
        audioSessionService: AudioSessionService(),
      );

  final List<TrackModel> loadedTracks = <TrackModel>[];

  @override
  Future<Duration?> loadAndPlay(
    TrackModel track, {
    Map<String, String>? headers,
    required double volume,
    required PlayerRepeatMode repeatMode,
  }) async {
    loadedTracks.add(track);
    return track.duration;
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {}
}

LocalTrackModel _localTrack({
  required String id,
  required String title,
  String artist = 'Local Artist',
  int? mediaStoreId,
  bool isAccessible = true,
}) {
  return LocalTrackModel(
    id: id,
    title: title,
    artist: artist,
    album: 'Vault',
    uri: 'content://media/external/audio/media/$id',
    fileName: '$id.mp3',
    durationMs: 180000,
    mediaStoreId: mediaStoreId,
    isAccessible: isAccessible,
    importedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  late Directory tempDir;
  late String storagePath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cadence_p4_s3_test_');
    storagePath = '${tempDir.path}${Platform.pathSeparator}lib.json';
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Phase 4 / Stage 3 — Local Favorites & Migration', () {
    test('1, 2, 3, 4, 5. add/remove/deduplicate favorites, persist across restarts & migrate Stage 1/2 snapshots', () async {
      // Stage 2 snapshot without favoriteTrackIds or recentlyPlayed
      final stage2Json = jsonEncode(<String, Object?>{
        'schemaVersion': 1,
        'preferredSortOption': 'title',
        'tracks': <Map<String, Object?>>[
          _localTrack(id: 'loc_b', title: 'Beta').toMap(),
          _localTrack(id: 'loc_a', title: 'Alpha').toMap(),
        ],
      });
      await File(storagePath).writeAsString(stage2Json);

      final gateway = _Stage3FakeGateway(storageDir: tempDir.path);
      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      final p1 = LocalMusicProvider(repository: repo);
      addTearDown(p1.dispose);
      await p1.loadLibrary(verifyAccessibility: false);

      expect(p1.favoriteTracks, isEmpty);
      expect(p1.recentlyPlayedTracks, isEmpty);

      // Add favorites and verify duplicate prevention
      expect(await p1.addFavorite('loc_b'), isTrue);
      expect(await p1.addFavorite('loc_b'), isFalse); // duplicate prevented
      expect(await p1.toggleFavorite('loc_a'), isTrue);
      expect(p1.isFavorite('loc_a'), isTrue);
      expect(p1.isFavorite('loc_b'), isTrue);
      expect(p1.favoriteTracks.map((t) => t.id).toList(), <String>['loc_a', 'loc_b']);

      // Remove favorite
      expect(await p1.removeFavorite('loc_b'), isTrue);
      expect(p1.isFavorite('loc_b'), isFalse);
      await p1.flushPersistence();

      // Reload across simulated app restart
      final p2 = LocalMusicProvider(
        repository: LocalMusicRepository(
          gateway: gateway,
          storageFilePath: storagePath,
        ),
      );
      addTearDown(p2.dispose);
      await p2.loadLibrary(verifyAccessibility: false);
      expect(p2.favoriteTrackIds, <String>['loc_a']);
      expect(p2.isFavorite('loc_a'), isTrue);
      expect(p2.isFavorite('loc_b'), isFalse);
    });

    test('13 & 14. preserves favorites when track becomes inaccessible or is removed and re-imported', () async {
      final gateway = _Stage3FakeGateway(storageDir: tempDir.path);
      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      final track = _localTrack(
        id: 'local_ms_77',
        title: 'Resilient Song',
        mediaStoreId: 77,
      );
      await repo.saveLibrary(LocalLibrarySnapshot(tracks: <LocalTrackModel>[track]));

      final provider = LocalMusicProvider(
        repository: repo,
        importService: LocalMusicImportService(gateway: gateway),
      );
      addTearDown(provider.dispose);
      await provider.loadLibrary(verifyAccessibility: false);

      await provider.addFavorite('local_ms_77');
      await provider.recordRecentlyPlayed(
        'local_ms_77',
        playedAt: DateTime.utc(2026, 2, 1, 10, 0),
      );

      // Simulate temporary inaccessibility -> favorite must NOT be lost!
      gateway.accessibleByUri[track.uri] = false;
      await provider.verifyAllTracksAccessible();
      expect(provider.findById('local_ms_77')?.isAccessible, isFalse);
      expect(provider.isFavorite('local_ms_77'), isTrue);
      expect(provider.favoriteTracks.length, 1);

      // Simulate removal and later MediaStore re-import with same stable ID
      await provider.removeTrack('local_ms_77');
      expect(provider.findById('local_ms_77'), isNull);
      gateway.nextScanResponse = const DeviceAudioScanResponse(
        totalDiscovered: 1,
        tracks: <ScannedDeviceAudioTrack>[
          ScannedDeviceAudioTrack(
            mediaStoreId: 77,
            uri: 'content://media/external/audio/media/local_ms_77',
            fileName: 'local_ms_77.mp3',
            title: 'Resilient Song',
            artist: 'Local Artist',
            durationMs: 180000,
            sizeBytes: 3000000,
          ),
        ],
      );
      await provider.importSongs();
      expect(provider.isFavorite('local_ms_77'), isTrue);
      expect(provider.recentlyPlayedTracks.map((t) => t.id), contains('local_ms_77'));
    });
  });

  group('Phase 4 / Stage 3 — Recently Played Tracking, Limit & PlayerProvider Integration', () {
    test('6, 7, 8, 9, 10, 11, 12. records genuine plays, ignores queue-only adds, deduplicates, enforces limit & persists', () async {
      final gateway = _Stage3FakeGateway(storageDir: tempDir.path);
      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      final t1 = _localTrack(id: 'loc_1', title: 'Track 1');
      final t2 = _localTrack(id: 'loc_2', title: 'Track 2');
      final t3 = _localTrack(id: 'loc_3', title: 'Track 3');
      final t4 = _localTrack(id: 'loc_4', title: 'Track 4');
      await repo.saveLibrary(
        LocalLibrarySnapshot(tracks: <LocalTrackModel>[t1, t2, t3, t4]),
      );

      final localMusic = LocalMusicProvider(
        repository: repo,
        maxRecentlyPlayedCount: 3, // test configurable history limit
      );
      await localMusic.loadLibrary(verifyAccessibility: false);

      final queue = QueueProvider();
      final playback = _CapturingPlaybackService();
      final player = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
        onLocalTrackStarted: localMusic.recordRecentlyPlayed,
      );
      addTearDown(() {
        localMusic.dispose();
        player.dispose();
        queue.dispose();
      });

      // 7. Merely adding to queue MUST NOT record Recently Played
      queue.addToQueue(t1.toTrackModel());
      expect(localMusic.recentlyPlayedTracks, isEmpty);

      // 6. Genuine playback via PlayerProvider records track
      await player.playTrack(t1.toTrackModel(), queue: <TrackModel>[t1.toTrackModel()]);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(localMusic.recentlyPlayedTracks.map((t) => t.id).toList(), <String>['loc_1']);

      // 8. Pause and resume must NOT create duplicate entries
      await player.pause();
      await player.resume();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(localMusic.recentlyPlayedEntries.length, 1);

      // 9, 10, 11. Play t2, t3, t4, then replay t2 -> newest first, limit=3, updated timestamp
      final base = DateTime.utc(2026, 3, 1, 12, 0);
      await localMusic.recordRecentlyPlayed('loc_2', playedAt: base.add(const Duration(minutes: 1)));
      await localMusic.recordRecentlyPlayed('loc_3', playedAt: base.add(const Duration(minutes: 2)));
      await localMusic.recordRecentlyPlayed('loc_4', playedAt: base.add(const Duration(minutes: 3)));
      expect(
        localMusic.recentlyPlayedTracks.map((t) => t.id).toList(),
        <String>['loc_4', 'loc_3', 'loc_2'], // loc_1 evicted by limit=3
      );

      final replayTime = base.add(const Duration(minutes: 10));
      await localMusic.recordRecentlyPlayed('loc_2', playedAt: replayTime);
      expect(
        localMusic.recentlyPlayedTracks.map((t) => t.id).toList(),
        <String>['loc_2', 'loc_4', 'loc_3'],
      );
      expect(localMusic.recentlyPlayedEntries.first.playedAt, replayTime);
      await localMusic.flushPersistence();

      // 12. Persists across restart
      final reloaded = LocalMusicProvider(
        repository: LocalMusicRepository(
          gateway: gateway,
          storageFilePath: storagePath,
        ),
      );
      addTearDown(reloaded.dispose);
      await reloaded.loadLibrary(verifyAccessibility: false);
      expect(
        reloaded.recentlyPlayedTracks.map((t) => t.id).toList(),
        <String>['loc_2', 'loc_4', 'loc_3'],
      );
    });
  });

  group('Phase 4 / Stage 3 — UI Favorites & Recently Played Queue Integration', () {
    testWidgets('15, 16, 17, 18. Favorites & Recently Played views play sequentially and queue without interrupting Jamendo', (tester) async {
      final gateway = _Stage3FakeGateway(storageDir: tempDir.path);
      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      final t1 = _localTrack(id: 'loc_1', title: 'Alpha Local');
      final t2 = _localTrack(id: 'loc_2', title: 'Beta Local');

      final localMusic = LocalMusicProvider(repository: repo);
      await tester.runAsync(() async {
        await repo.saveLibrary(
          LocalLibrarySnapshot(
            tracks: <LocalTrackModel>[t1, t2],
            favoriteTrackIds: const <String>['loc_1'],
            recentlyPlayed: <LocalRecentlyPlayedEntry>[
              LocalRecentlyPlayedEntry(
                trackId: 'loc_2',
                playedAt: DateTime.utc(2026, 4, 1, 9, 0),
              ),
              LocalRecentlyPlayedEntry(
                trackId: 'loc_1',
                playedAt: DateTime.utc(2026, 4, 1, 8, 0),
              ),
            ],
          ),
        );
        await localMusic.loadLibrary(verifyAccessibility: false);
      });

      final queue = QueueProvider();
      final playback = _CapturingPlaybackService();
      final player = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
        onLocalTrackStarted: localMusic.recordRecentlyPlayed,
      );
      addTearDown(() {
        localMusic.dispose();
        player.dispose();
        queue.dispose();
      });

      // Start online Jamendo track first
      const jamendo = TrackModel(
        id: 'jamendo_777',
        title: 'Online Stream',
        artistId: '7',
        artistName: 'Online Artist',
        audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=777&format=mp32',
        durationSeconds: 180,
        sourceType: AudioSourceType.jamendo,
      );
      await player.playTrack(jamendo, queue: <TrackModel>[jamendo]);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<LocalMusicProvider>.value(value: localMusic),
            ChangeNotifierProvider<QueueProvider>.value(value: queue),
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ],
          child: MaterialApp(
            home: LocalMusicLibraryScreen(provider: localMusic),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Favorites tab -> Add to Queue without interrupting Jamendo
      await tester.tap(find.byKey(const Key('local_category_favorites')));
      await tester.pumpAndSettle();
      expect(find.text('Alpha Local'), findsOneWidget);
      expect(find.text('Beta Local'), findsNothing);

      await tester.tap(find.byKey(const Key('local_favorites_queue_all')));
      await tester.pumpAndSettle();
      expect(player.state.currentTrack?.id, 'jamendo_777');
      expect(queue.queue.map((t) => t.id).toList(), <String>['jamendo_777', 'loc_1']);

      // Play Favorites sequentially -> automatically records loc_1 as newest played!
      await tester.tap(find.byKey(const Key('local_favorites_play_all')));
      await tester.pumpAndSettle();
      expect(player.state.currentTrack?.id, 'loc_1');

      // Switch to Recently Played tab -> loc_1 is now #1 (just played), followed by loc_2
      await tester.tap(find.byKey(const Key('local_category_recentlyPlayed')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('local_recent_played_play_all')));
      await tester.pumpAndSettle();
      expect(player.state.currentTrack?.id, 'loc_1');
      expect(queue.queue.map((t) => t.id).toList(), <String>['loc_1', 'loc_2']);
    });
  });
}
