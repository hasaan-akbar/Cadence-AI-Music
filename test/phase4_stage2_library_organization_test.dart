import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/features/local_music/models/local_track_model.dart';
import 'package:cadence_ai/features/local_music/providers/local_music_provider.dart';
import 'package:cadence_ai/features/local_music/repositories/local_music_repository.dart';
import 'package:cadence_ai/features/local_music/screens/local_music_library_screen.dart';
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

class _Stage2FakeGateway implements LocalMusicPlatformGateway {
  _Stage2FakeGateway({required this.storageDir});

  final String storageDir;

  @override
  Future<DeviceAudioScanResponse> scanDeviceAudio() async =>
      const DeviceAudioScanResponse();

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
      <String, bool>{for (final u in uris) u: true};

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

LocalTrackModel _makeTrack({
  required String id,
  required String title,
  required String artist,
  String? album,
  int? albumId,
  int? trackNumber,
  String? relativePath,
  String? artworkPath,
  DateTime? importedAt,
}) {
  return LocalTrackModel(
    id: id,
    title: title,
    artist: artist,
    album: album,
    albumId: albumId,
    trackNumber: trackNumber,
    relativePath: relativePath,
    artworkPath: artworkPath,
    uri: 'content://media/external/audio/media/$id',
    fileName: '$id.mp3',
    durationMs: 180000,
    importedAt: importedAt ?? DateTime.utc(2026, 1, 1),
  );
}

void main() {
  late Directory tempDir;
  late String storagePath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cadence_p4_s2_test_');
    storagePath = '${tempDir.path}${Platform.pathSeparator}lib.json';
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Phase 4 / Stage 2 — Default A–Z Sorting & Sort Persistence', () {
    test('1, 2, 3, 4. defaults to A–Z, case-insensitive, handles empty titles & stable tie-breakers', () async {
      final gateway = _Stage2FakeGateway(storageDir: tempDir.path);
      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      await repo.saveLibrary(
        LocalLibrarySnapshot(
          tracks: <LocalTrackModel>[
            _makeTrack(id: 't_empty', title: '   ', artist: 'Zed'),
            _makeTrack(id: 't_b', title: 'Beta', artist: 'Artist B', album: 'Album 1'),
            _makeTrack(id: 't_a2', title: 'alpha', artist: 'Artist B', album: 'Album 1'),
            _makeTrack(id: 't_a1_b', title: 'Alpha', artist: 'Artist A', album: 'Album 2'),
            _makeTrack(id: 't_a1_a2', title: 'Alpha', artist: 'Artist A', album: 'Album 1'),
            _makeTrack(id: 't_a1_a1', title: 'Alpha', artist: 'Artist A', album: 'Album 1'),
          ],
        ),
      );

      final provider = LocalMusicProvider(repository: repo);
      addTearDown(provider.dispose);
      await provider.loadLibrary(verifyAccessibility: false);

      expect(provider.sortOption, LocalMusicSortOption.title);
      expect(
        provider.visibleTracks.map((t) => t.id).toList(),
        <String>['t_a1_a1', 't_a1_a2', 't_a1_b', 't_a2', 't_b', 't_empty'],
      );
    });

    test('5 & 6. persists sort preference across restarts and migrates legacy snapshots to A–Z', () async {
      // Legacy JSON without preferredSortOption -> defaults to A–Z
      final legacyJson = jsonEncode(<String, Object?>{
        'schemaVersion': 1,
        'tracks': <Map<String, Object?>>[
          _makeTrack(id: 't1', title: 'Zebra', artist: 'A').toMap(),
          _makeTrack(id: 't2', title: 'Apple', artist: 'B').toMap(),
        ],
      });
      await File(storagePath).writeAsString(legacyJson);

      final gateway = _Stage2FakeGateway(storageDir: tempDir.path);
      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      final p1 = LocalMusicProvider(repository: repo);
      addTearDown(p1.dispose);
      await p1.loadLibrary(verifyAccessibility: false);
      expect(p1.sortOption, LocalMusicSortOption.title);
      expect(p1.visibleTracks.first.id, 't2');

      // Change sort preference to recentlyAdded and verify persistence across restart
      p1.setSortOption(LocalMusicSortOption.recentlyAdded);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final p2 = LocalMusicProvider(
        repository: LocalMusicRepository(
          gateway: gateway,
          storageFilePath: storagePath,
        ),
      );
      addTearDown(p2.dispose);
      await p2.loadLibrary(verifyAccessibility: false);
      expect(p2.sortOption, LocalMusicSortOption.recentlyAdded);
    });
  });

  group('Phase 4 / Stage 2 — Albums, Artists, Folders & Search', () {
    test('7, 8, 9, 10. groups albums, artists, nested folders cleanly and searches across all fields', () async {
      final gateway = _Stage2FakeGateway(storageDir: tempDir.path);
      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      await repo.saveLibrary(
        LocalLibrarySnapshot(
          tracks: <LocalTrackModel>[
            // Same albumId (10) with two different artists -> Various Artists, 1 album entry
            _makeTrack(
              id: 't1',
              title: 'Dawn',
              artist: '  Luna Park  ',
              album: 'Compilation',
              albumId: 10,
              trackNumber: 2,
              relativePath: 'Music/Jazz/',
            ),
            _makeTrack(
              id: 't2',
              title: 'Intro',
              artist: 'Kairo',
              album: 'Compilation',
              albumId: 10,
              trackNumber: 1,
              relativePath: 'Downloads/Jazz/',
            ),
            // Same artist with different casing -> merged into 1 artist group
            _makeTrack(
              id: 't3',
              title: 'Moonlight',
              artist: 'luna park',
              album: 'Nocturne',
              relativePath: 'Music/Jazz/',
            ),
            // Missing relativePath -> Device Storage
            _makeTrack(
              id: 't4',
              title: 'Ambient Loop',
              artist: '   ',
              album: null,
              relativePath: null,
            ),
          ],
        ),
      );

      final provider = LocalMusicProvider(repository: repo);
      addTearDown(provider.dispose);
      await provider.loadLibrary(verifyAccessibility: false);

      // 7. Albums: Compilation (id:10), Nocturne, Unknown Album -> 3 groups, no duplicates
      expect(provider.albums.length, 3);
      final comp = provider.albums.firstWhere((a) => a.albumId == 10);
      expect(comp.artistDisplay, 'Various Artists');
      expect(comp.tracks.map((t) => t.id).toList(), <String>['t2', 't1']); // trackNumber 1 then 2

      // 8. Artists: Kairo, Luna Park (merged), Unknown Artist -> 3 groups
      expect(provider.artists.length, 3);
      final luna = provider.artists.firstWhere((a) => a.id == 'luna park');
      expect(luna.trackCount, 2);

      // 9. Folders: Downloads/Jazz, Music/Jazz (nested distinct!), Device Storage -> 3 folders
      expect(provider.folders.length, 3);
      expect(
        provider.folders.map((f) => f.fullPath).toSet(),
        containsAll(<String>['Music/Jazz', 'Downloads/Jazz', 'Device Storage']),
      );

      // 10. Search by folder path ("downloads/jazz") matches t2 cleanly
      provider.setSearchQuery('  downloads/jazz  ');
      expect(provider.visibleTracks.map((t) => t.id).toList(), <String>['t2']);
      expect(provider.visibleFolders.length, 1);
      expect(provider.visibleFolders.first.fullPath, 'Downloads/Jazz');
    });
  });

  group('Phase 4 / Stage 2 — UI Navigation & Playback/Queue Integration', () {
    testWidgets('11, 12, 13, 14, 15. navigates Albums/Artists/Folders, plays collections & queues without interrupting Jamendo playback', (tester) async {
      final gateway = _Stage2FakeGateway(storageDir: tempDir.path);
      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      final localMusic = LocalMusicProvider(repository: repo);
      await tester.runAsync(() async {
        await repo.saveLibrary(
          LocalLibrarySnapshot(
            tracks: <LocalTrackModel>[
              _makeTrack(
                id: 'loc_1',
                title: 'First Song',
                artist: 'Aurora',
                album: 'Skyline',
                albumId: 5,
                trackNumber: 1,
                relativePath: 'Music/Ambient',
              ),
              _makeTrack(
                id: 'loc_2',
                title: 'Second Song',
                artist: 'Aurora',
                album: 'Skyline',
                albumId: 5,
                trackNumber: 2,
                relativePath: 'Music/Ambient',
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
      );
      addTearDown(() {
        localMusic.dispose();
        player.dispose();
        queue.dispose();
      });

      // Start an online Jamendo track first to verify non-interrupting Queue actions
      const jamendoTrack = TrackModel(
        id: 'jamendo_999',
        title: 'Online Jamendo Hit',
        artistId: '99',
        artistName: 'Online Artist',
        audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=999&format=mp32',
        durationSeconds: 200,
        sourceType: AudioSourceType.jamendo,
      );
      await player.playTrack(jamendoTrack, queue: <TrackModel>[jamendoTrack]);
      expect(player.state.currentTrack?.id, 'jamendo_999');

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

      // Switch to Albums tab -> open Skyline -> Queue Album without interrupting Jamendo
      await tester.tap(find.byKey(const Key('local_category_albums')));
      await tester.pumpAndSettle();
      expect(find.text('Skyline'), findsOneWidget);
      await tester.tap(find.text('Skyline'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('local_collection_queue_all_button')));
      await tester.pumpAndSettle();
      // Active Jamendo track is NOT interrupted; 2 local tracks appended -> mixed queue of 3!
      expect(player.state.currentTrack?.id, 'jamendo_999');
      expect(queue.length, 3);
      expect(
        queue.queue.map((t) => t.id).toList(),
        <String>['jamendo_999', 'loc_1', 'loc_2'],
      );

      // Tap Play Album -> starts sequential playback of Skyline
      await tester.tap(find.byKey(const Key('local_collection_play_all_button')));
      await tester.pumpAndSettle();
      expect(player.state.currentTrack?.id, 'loc_1');
      expect(queue.queue.map((t) => t.id).toList(), <String>['loc_1', 'loc_2']);

      // Pop back and switch to Artists & Folders tabs
      await tester.pageBack();
      await tester.pumpAndSettle();
      final artistsChip = find.byKey(const Key('local_category_artists'));
      await tester.ensureVisible(artistsChip);
      await tester.pumpAndSettle();
      await tester.tap(artistsChip);
      await tester.pumpAndSettle();
      expect(find.text('Aurora'), findsOneWidget);

      final foldersChip = find.byKey(const Key('local_category_folders'));
      await tester.ensureVisible(foldersChip);
      await tester.pumpAndSettle();
      await tester.tap(foldersChip);
      await tester.pumpAndSettle();
      expect(find.text('Ambient'), findsOneWidget);
    });
  });
}
