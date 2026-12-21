import 'dart:io';

import 'package:cadence_ai/core/widgets/app_network_image.dart';
import 'package:cadence_ai/core/widgets/cadence_artwork_fallback.dart';
import 'package:cadence_ai/features/local_music/models/local_track_model.dart';
import 'package:cadence_ai/features/local_music/providers/local_music_provider.dart';
import 'package:cadence_ai/features/local_music/repositories/local_music_repository.dart';
import 'package:cadence_ai/features/local_music/services/local_music_import_service.dart';
import 'package:cadence_ai/features/local_music/services/local_music_platform_channel.dart';
import 'package:cadence_ai/features/local_music/widgets/local_track_tile.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/services/playback_session_storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Stage1FakeGateway implements LocalMusicPlatformGateway {
  _Stage1FakeGateway({required this.storageDir});

  final String storageDir;
  DeviceAudioScanResponse nextScanResponse = const DeviceAudioScanResponse();
  AudioPickerResponse nextPickerResponse = const AudioPickerResponse(
    cancelled: true,
  );
  final Map<String, ExtractedAudioMetadata> metadataByUri =
      <String, ExtractedAudioMetadata>{};
  final Map<String, String?> artworkByUri = <String, String?>{};
  final List<List<ArtworkExtractionRequest>> capturedArtworkBatches =
      <List<ArtworkExtractionRequest>>[];

  @override
  Future<DeviceAudioScanResponse> scanDeviceAudio() async => nextScanResponse;

  @override
  Stream<LocalScanProgress> get scanProgressStream =>
      const Stream<LocalScanProgress>.empty();

  @override
  Future<AudioPickerResponse> pickAudioFiles() async => nextPickerResponse;

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<String> uris,
  ) async {
    return uris
        .map(
          (uri) =>
              metadataByUri[uri] ??
              ExtractedAudioMetadata(
                uri: uri,
                fileName: uri.split('/').last,
              ),
        )
        .toList(growable: false);
  }

  @override
  Future<Map<String, String?>> extractArtworkBatch(
    List<ArtworkExtractionRequest> requests,
  ) async {
    capturedArtworkBatches.add(List<ArtworkExtractionRequest>.from(requests));
    return <String, String?>{
      for (final r in requests) r.uri: artworkByUri[r.uri],
    };
  }

  @override
  Future<Map<String, bool>> checkUrisAccessible(List<String> uris) async {
    return <String, bool>{for (final uri in uris) uri: true};
  }

  @override
  Future<void> releaseUriPermission({String? uri, String? artworkPath}) async {}

  @override
  Future<String?> getStorageDirectory() async => storageDir;
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cadence_p4_s1_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Phase 4 / Stage 1 — Local Artwork Extraction, Caching & Persistence', () {
    test('1, 2, 3, 8. album artwork reuse, embedded fallback & MediaStore reconciliation', () async {
      final albumArtFile = File(
        '${tempDir.path}${Platform.pathSeparator}album_42.jpg',
      );
      await albumArtFile.writeAsBytes(<int>[0xFF, 0xD8, 0xFF, 0xD9]);
      final trackArtFile = File(
        '${tempDir.path}${Platform.pathSeparator}track_abc123.jpg',
      );
      await trackArtFile.writeAsBytes(<int>[0xFF, 0xD8, 0xFF, 0xD9]);

      final gateway = _Stage1FakeGateway(storageDir: tempDir.path)
        ..nextScanResponse = DeviceAudioScanResponse(
          totalDiscovered: 3,
          tracks: <ScannedDeviceAudioTrack>[
            // Two tracks on album 42 sharing the same cached album_42.jpg
            ScannedDeviceAudioTrack(
              mediaStoreId: 101,
              uri: 'content://media/external/audio/media/101',
              fileName: 'track1.mp3',
              title: 'Opening Light',
              artist: 'Aurora',
              album: 'Horizons',
              albumId: 42,
              durationMs: 200000,
              sizeBytes: 4000000,
              artworkPath: albumArtFile.path,
            ),
            ScannedDeviceAudioTrack(
              mediaStoreId: 102,
              uri: 'content://media/external/audio/media/102',
              fileName: 'track2.mp3',
              title: 'Second Horizon',
              artist: 'Aurora',
              album: 'Horizons',
              albumId: 42,
              durationMs: 210000,
              sizeBytes: 4200000,
              artworkPath: albumArtFile.path,
            ),
            // Track with no albumId using track-specific embedded artwork fallback
            ScannedDeviceAudioTrack(
              mediaStoreId: 103,
              uri: 'content://media/external/audio/media/103',
              fileName: 'single.flac',
              title: 'Solo Single',
              artist: 'Indie Artist',
              durationMs: 185000,
              sizeBytes: 8000000,
              artworkPath: trackArtFile.path,
            ),
          ],
        );

      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: '${tempDir.path}${Platform.pathSeparator}lib.json',
      );
      final provider = LocalMusicProvider(
        repository: repo,
        importService: LocalMusicImportService(gateway: gateway),
      );
      addTearDown(provider.dispose);

      final result = await provider.importSongs();
      expect(result.importedCount, 3);
      expect(provider.allTracks.length, 3);

      final t1 = provider.findById('local_ms_101')!;
      final t2 = provider.findById('local_ms_102')!;
      final t3 = provider.findById('local_ms_103')!;

      // Album-level artwork reuse
      expect(t1.albumId, 42);
      expect(t2.albumId, 42);
      expect(t1.artworkPath, albumArtFile.path);
      expect(t2.artworkPath, albumArtFile.path);
      expect(t1.toTrackModel().artworkUrl, albumArtFile.path);
      expect(t1.toTrackModel().albumId, 'local_album_42');

      // Track-specific embedded artwork fallback
      expect(t3.albumId, isNull);
      expect(t3.artworkPath, trackArtFile.path);

      // Re-scanning does not duplicate tracks and preserves artwork across restart.
      final rescan = await provider.importSongs();
      expect(rescan.importedCount, 0);
      expect(rescan.duplicateCount, 3);

      final reloadedProvider = LocalMusicProvider(
        repository: LocalMusicRepository(
          gateway: gateway,
          storageFilePath: '${tempDir.path}${Platform.pathSeparator}lib.json',
        ),
      );
      addTearDown(reloadedProvider.dispose);
      await reloadedProvider.loadLibrary(verifyAccessibility: false);
      expect(reloadedProvider.findById('local_ms_101')?.artworkPath, albumArtFile.path);
      expect(reloadedProvider.findById('local_ms_101')?.albumId, 42);
    });

    test('5 & 6. lazy backfill skips valid cached files and recovers missing/empty cache files', () async {
      final validArt = File(
        '${tempDir.path}${Platform.pathSeparator}album_10.jpg',
      );
      await validArt.writeAsBytes(<int>[0xFF, 0xD8, 0xFF, 0xD9]);
      final zeroByteCorruptArt = File(
        '${tempDir.path}${Platform.pathSeparator}album_20.jpg',
      );
      await zeroByteCorruptArt.writeAsBytes(<int>[]); // empty/corrupted
      final freshArt = File(
        '${tempDir.path}${Platform.pathSeparator}album_20_fixed.jpg',
      );
      await freshArt.writeAsBytes(<int>[0xFF, 0xD8, 0xFF, 0xD9]);

      final libPath = '${tempDir.path}${Platform.pathSeparator}backfill_lib.json';
      final gateway = _Stage1FakeGateway(storageDir: tempDir.path)
        ..artworkByUri['content://audio/2'] = freshArt.path;
      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: libPath,
      );

      final now = DateTime.now().toUtc();
      await repo.saveLibrary(
        LocalLibrarySnapshot(
          tracks: <LocalTrackModel>[
            LocalTrackModel(
              id: 'local_1',
              title: 'Cached Track',
              artist: 'Artist 1',
              albumId: 10,
              artworkPath: validArt.path,
              uri: 'content://audio/1',
              fileName: 'a.mp3',
              importedAt: now,
            ),
            LocalTrackModel(
              id: 'local_2',
              title: 'Needs Backfill',
              artist: 'Artist 2',
              albumId: 20,
              artworkPath: zeroByteCorruptArt.path,
              uri: 'content://audio/2',
              fileName: 'b.mp3',
              importedAt: now,
            ),
          ],
        ),
      );

      final provider = LocalMusicProvider(repository: repo);
      addTearDown(provider.dispose);
      await provider.loadLibrary(verifyAccessibility: false);
      // Allow background backfill microtasks to finish.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Only track 2 (zero-byte file) was requested; valid cached track 1 was skipped!
      expect(gateway.capturedArtworkBatches.length, 1);
      expect(gateway.capturedArtworkBatches.first.length, 1);
      expect(gateway.capturedArtworkBatches.first.first.uri, 'content://audio/2');
      expect(gateway.capturedArtworkBatches.first.first.albumId, 20);
      expect(provider.findById('local_2')?.artworkPath, freshArt.path);
    });

    test('7. local artwork path survives Stage 4 playback session persistence & restoration', () async {
      final artFile = File(
        '${tempDir.path}${Platform.pathSeparator}album_77.jpg',
      );
      await artFile.writeAsBytes(<int>[0xFF, 0xD8, 0xFF, 0xD9]);
      final sessionPath = '${tempDir.path}${Platform.pathSeparator}session.json';
      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);

      final localTrack = LocalTrackModel(
        id: 'local_ms_77',
        title: 'Midnight Drive',
        artist: 'Neon Pulse',
        album: 'After Hours',
        albumId: 77,
        artworkPath: artFile.path,
        uri: 'content://media/external/audio/media/77',
        fileName: 'drive.mp3',
        durationMs: 240000,
        importedAt: DateTime.now().toUtc(),
      ).toTrackModel();

      await storage.saveSession(
        PersistedPlaybackSession(
          queue: <TrackModel>[localTrack],
          originalQueue: <TrackModel>[localTrack],
          currentIndex: 0,
          currentTrackId: localTrack.id,
          positionMs: 15000,
        ),
      );

      final restored = await storage.loadSession();
      expect(restored, isNotNull);
      expect(restored!.currentTrack?.artworkUrl, artFile.path);
      expect(restored.currentTrack?.albumId, 'local_album_77');
    });

    test('9. SAF manual import regression preserves embedded artwork', () async {
      final artFile = File(
        '${tempDir.path}${Platform.pathSeparator}track_saf.jpg',
      );
      await artFile.writeAsBytes(<int>[0xFF, 0xD8, 0xFF, 0xD9]);
      const safUri = 'content://com.android.providers.downloads.documents/document/55';

      final gateway = _Stage1FakeGateway(storageDir: tempDir.path)
        ..nextPickerResponse = const AudioPickerResponse(
          cancelled: false,
          files: <PickedAudioFile>[
            PickedAudioFile(
              uri: safUri,
              fileName: 'saf_track.mp3',
              mimeType: 'audio/mpeg',
              sizeBytes: 3000000,
            ),
          ],
        )
        ..metadataByUri[safUri] = ExtractedAudioMetadata(
          uri: safUri,
          fileName: 'saf_track.mp3',
          title: 'SAF Track',
          artist: 'SAF Artist',
          album: 'SAF Album',
          durationMs: 190000,
          artworkPath: artFile.path,
        );

      final importService = LocalMusicImportService(gateway: gateway);
      final result = await importService.pickAndImport(
        existingUris: const <String>{},
      );
      expect(result.importedCount, 1);
      expect(result.importedTracks.first.artworkPath, artFile.path);
    });

    testWidgets('4 & 5. missing or corrupted artwork renders consistent CadenceArtworkFallback', (tester) async {
      final trackNoArt = LocalTrackModel(
        id: 'local_no_art',
        title: 'No Cover Track',
        artist: 'Unknown Artist',
        uri: 'content://audio/no_art',
        fileName: 'no_art.mp3',
        importedAt: DateTime.now().toUtc(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                LocalTrackTile(
                  track: trackNoArt,
                  isPlaying: false,
                  onTap: () {},
                  onMoreTap: () {},
                ),
                const AppNetworkImage(
                  imageUrl: null,
                  width: 56,
                  height: 56,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(CadenceArtworkFallback), findsNWidgets(2));
    });
  });
}
