import 'dart:io';

import 'package:cadence_ai/core/theme/app_theme.dart';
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
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeLocalMusicGateway implements LocalMusicPlatformGateway {
  DeviceAudioScanResponse nextScanResponse = const DeviceAudioScanResponse();
  AudioPickerResponse nextPickerResponse = const AudioPickerResponse(
    cancelled: true,
  );
  final Map<String, ExtractedAudioMetadata> metadataByUri =
      <String, ExtractedAudioMetadata>{};
  final Map<String, bool> accessibleByUri = <String, bool>{};
  final List<String> releasedUris = <String>[];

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
                isAccessible: accessibleByUri[uri] ?? true,
              ),
        )
        .toList(growable: false);
  }

  @override
  Future<Map<String, bool>> checkUrisAccessible(List<String> uris) async {
    return <String, bool>{
      for (final uri in uris) uri: accessibleByUri[uri] ?? true,
    };
  }

  @override
  Future<void> releaseUriPermission({String? uri, String? artworkPath}) async {
    if (uri != null && uri.isNotEmpty) {
      releasedUris.add(uri);
    }
  }

  @override
  Future<Map<String, String?>> extractArtworkBatch(
    List<ArtworkExtractionRequest> requests,
  ) async => const <String, String?>{};

  @override
  Future<String?> getStorageDirectory() async => null;
}

class _TrackingPlayerRepository extends PlayerRepository {
  _TrackingPlayerRepository()
    : super(playbackService: PlaybackService(audioPlayerService: AudioPlayerService()));

  final List<TrackModel> playedTracks = <TrackModel>[];
  final List<String?> passedTokens = <String?>[];
  int recordPlayCalls = 0;

  @override
  Future<Duration?> startPlayback(
    TrackModel track, {
    String? accessToken,
    String? audioQuality,
    double volume = 1.0,
    PlayerRepeatMode repeatMode = PlayerRepeatMode.off,
  }) async {
    playedTracks.add(track);
    passedTokens.add(accessToken);
    return track.duration > Duration.zero
        ? track.duration
        : const Duration(seconds: 180);
  }

  @override
  Future<void> recordPlayEvent({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 0,
    String source = 'full_player',
  }) async {
    recordPlayCalls++;
  }
}

void main() {
  group('LocalAudioFormats validation & fallbacks', () {
    test('accepts MP3, M4A, AAC, WAV, FLAC, OGG, and OPUS and rejects non-audio', () {
      for (final ext in <String>[
        'mp3',
        'm4a',
        'aac',
        'wav',
        'flac',
        'ogg',
        'opus',
      ]) {
        expect(
          LocalAudioFormats.isSupported(fileName: 'song.$ext'),
          isTrue,
          reason: '$ext must be supported',
        );
      }
      expect(
        LocalAudioFormats.isSupported(
          fileName: 'notes.pdf',
          mimeType: 'application/pdf',
        ),
        isFalse,
      );
      expect(
        LocalAudioFormats.isSupported(
          fileName: 'cover.jpg',
          mimeType: 'image/jpeg',
        ),
        isFalse,
      );
    });

    test('AudioPlayerService.resolveAudioUri supports Android content:// URIs', () {
      final uri = AudioPlayerService.resolveAudioUri(
        'content://com.android.externalstorage.documents/document/primary%3AMusic%2Fsong.mp3',
      );
      expect(uri, isNotNull);
      expect(uri!.scheme, 'content');
    });
  });

  group('LocalMusicProvider import, persistence, sorting, search & removal', () {
    late Directory tempDir;
    late String storagePath;
    late _FakeLocalMusicGateway gateway;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cadence_local_music_');
      storagePath = '${tempDir.path}${Platform.pathSeparator}library.json';
      gateway = _FakeLocalMusicGateway();
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('imports multiple songs, filters duplicates & unsupported files, extracts fallbacks', () async {
      gateway.nextPickerResponse = const AudioPickerResponse(
        cancelled: false,
        files: <PickedAudioFile>[
          PickedAudioFile(
            uri: 'content://media/audio/1',
            fileName: 'midnight_pulse.mp3',
            mimeType: 'audio/mpeg',
            sizeBytes: 4200000,
          ),
          PickedAudioFile(
            uri: 'content://media/audio/2',
            fileName: 'Noor Studio - Echoes of Lahore.flac',
            mimeType: 'audio/flac',
            sizeBytes: 24000000,
          ),
          PickedAudioFile(
            uri: 'content://media/docs/3',
            fileName: 'readme.txt',
            mimeType: 'text/plain',
            sizeBytes: 1024,
          ),
        ],
      );
      gateway.metadataByUri['content://media/audio/1'] =
          const ExtractedAudioMetadata(
            uri: 'content://media/audio/1',
            fileName: 'midnight_pulse.mp3',
            mimeType: 'audio/mpeg',
            sizeBytes: 4200000,
            title: 'Midnight Pulse',
            artist: 'Elena Vance',
            album: 'Nocturne Sessions',
            durationMs: 215000,
            trackNumber: 1,
          );
      // Audio #2 has no embedded tags -> must infer artist + title from filename.
      gateway.metadataByUri['content://media/audio/2'] =
          const ExtractedAudioMetadata(
            uri: 'content://media/audio/2',
            fileName: 'Noor Studio - Echoes of Lahore.flac',
            mimeType: 'audio/flac',
            sizeBytes: 24000000,
            durationMs: 184000,
          );

      final repo = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      final provider = LocalMusicProvider(
        repository: repo,
        importService: LocalMusicImportService(gateway: gateway),
      );
      addTearDown(provider.dispose);

      final firstImport = await provider.importPickedFiles(
        gateway.nextPickerResponse.files,
      );
      expect(firstImport.cancelled, isFalse);
      expect(firstImport.importedCount, 2);
      expect(firstImport.unsupportedFiles, <String>['readme.txt']);
      expect(provider.totalCount, 2);

      // Re-importing the same selection skips duplicates cleanly.
      final secondImport = await provider.importPickedFiles(
        gateway.nextPickerResponse.files,
      );
      expect(secondImport.importedCount, 0);
      expect(secondImport.duplicateCount, 2);
      expect(provider.totalCount, 2);

      // Verify metadata fallback extraction on song #2.
      final inferred = provider.allTracks.firstWhere(
        (t) => t.uri == 'content://media/audio/2',
      );
      expect(inferred.title, 'Echoes of Lahore');
      expect(inferred.artist, 'Noor Studio');
      expect(inferred.formatBadge, 'FLAC');

      // Verify sorting and search.
      provider.setSortOption(LocalMusicSortOption.title);
      expect(provider.visibleTracks.first.title, 'Echoes of Lahore');
      provider.setSortOption(LocalMusicSortOption.artist);
      expect(provider.visibleTracks.first.artist, 'Elena Vance');

      provider.setSearchQuery('nocturne');
      expect(provider.visibleTracks.length, 1);
      expect(provider.visibleTracks.first.title, 'Midnight Pulse');
      await provider.flushPersistence();
    });

    test('persists library & local playlist across restart and never deletes original file on remove', () async {
      // Create a real dummy file on disk to prove removal never deletes it.
      final originalAudio = File(
        '${tempDir.path}${Platform.pathSeparator}demo_track.wav',
      );
      await originalAudio.writeAsBytes(<int>[0, 1, 2, 3, 4, 5]);

      gateway.metadataByUri[originalAudio.path] = ExtractedAudioMetadata(
        uri: originalAudio.path,
        fileName: 'demo_track.wav',
        mimeType: 'audio/wav',
        sizeBytes: 6,
        title: 'Demo Acoustic',
        artist: 'Local Artist',
        album: 'Field Recordings',
        durationMs: 95000,
      );

      final repo1 = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      final provider1 = LocalMusicProvider(
        repository: repo1,
        importService: LocalMusicImportService(gateway: gateway),
      );
      addTearDown(provider1.dispose);

      await provider1.importPickedFiles(<PickedAudioFile>[
        PickedAudioFile(
          uri: originalAudio.path,
          fileName: 'demo_track.wav',
          mimeType: 'audio/wav',
          sizeBytes: 6,
        ),
      ]);
      final trackId = provider1.allTracks.first.id;
      final localPlaylist = await provider1.createLocalPlaylist(
        name: 'Offline Favorites',
        initialTrackIds: <String>[trackId],
      );

      // Simulate app restart with a brand new repository & provider reading the same JSON file.
      final repo2 = LocalMusicRepository(
        gateway: gateway,
        storageFilePath: storagePath,
      );
      final provider2 = LocalMusicProvider(
        repository: repo2,
        importService: LocalMusicImportService(gateway: gateway),
      );
      addTearDown(provider2.dispose);

      await provider2.loadLibrary();
      expect(provider2.totalCount, 1);
      expect(provider2.allTracks.first.title, 'Demo Acoustic');
      expect(provider2.localPlaylists.length, 1);
      expect(provider2.localTracksForPlaylist(localPlaylist.id).length, 1);

      // Remove track from library and assert original file still exists on disk!
      final removed = await provider2.removeTrack(trackId);
      expect(removed, isTrue);
      expect(provider2.totalCount, 0);
      expect(await originalAudio.exists(), isTrue);
    });
  });

  group('PlayerProvider local vs online playback integration', () {
    test('switches cleanly between local and online tracks without uploading local plays to backend', () async {
      final repo = _TrackingPlayerRepository();
      final queue = QueueProvider();
      var localAccessible = true;

      final player = PlayerProvider(
        repository: repo,
        queueProvider: queue,
        readAccessToken: () async => 'test.jwt.token',
        verifyLocalTrackAccessible: (_) async => localAccessible,
      );
      addTearDown(() {
        player.dispose();
        queue.dispose();
      });

      const localTrack = TrackModel(
        id: 'local_abc123',
        title: 'Local MP3',
        artistId: '',
        artistName: 'Device Artist',
        audioUrl: 'content://media/audio/10',
        durationSeconds: 200,
        sourceType: AudioSourceType.local,
      );
      const onlineTrack = TrackModel(
        id: 'trk_online_1',
        title: 'Cloud Stream',
        artistId: 'art_1',
        artistName: 'Cloud Artist',
        audioUrl: 'https://cdn.example.com/audio.mp3',
        durationSeconds: 210,
        sourceType: AudioSourceType.online,
      );

      // Play local track: no auth token sent, no cloud listening_history upload.
      await player.playTrack(
        localTrack,
        queue: const <TrackModel>[localTrack, onlineTrack],
      );
      expect(player.state.currentTrack?.isLocal, isTrue);
      expect(player.state.status, PlaybackStatus.playing);
      expect(repo.passedTokens.last, isNull);
      expect(repo.recordPlayCalls, 0);

      // Skip to online track: auth token sent and cloud listening history recorded.
      await player.skipToNext();
      await Future<void>.delayed(Duration.zero);
      expect(player.state.currentTrack?.isOnline, isTrue);
      expect(repo.passedTokens.last, 'test.jwt.token');
      expect(repo.recordPlayCalls, 1);

      // Seeking, shuffle, and repeat work cleanly.
      await player.seek(const Duration(seconds: 42));
      expect(player.state.position, const Duration(seconds: 42));
      player.toggleShuffle();
      expect(player.state.isShuffleEnabled, isTrue);
      await player.setRepeatMode(PlayerRepeatMode.all);
      expect(player.state.repeatMode, PlayerRepeatMode.all);

      // Missing/deleted local track produces safe error without crashing.
      localAccessible = false;
      await player.playTrack(localTrack);
      expect(player.state.status, PlaybackStatus.error);
      expect(player.state.errorMessage, isNotNull);
    });
  });

  group('LocalMusicLibraryScreen widget behavior', () {
    testWidgets('renders empty state with Import Music CTA and updates after automatic scan', (tester) async {
      final gateway = _FakeLocalMusicGateway();
      gateway.nextScanResponse = const DeviceAudioScanResponse(
        totalDiscovered: 1,
        tracks: <ScannedDeviceAudioTrack>[
          ScannedDeviceAudioTrack(
            mediaStoreId: 42,
            uri: 'content://media/external/audio/media/42',
            fileName: 'sunset_drive.mp3',
            title: 'Sunset Drive',
            artist: 'Analog Horizon',
            album: 'Night Waves',
            durationMs: 195000,
            sizeBytes: 3000000,
            mimeType: 'audio/mpeg',
            relativePath: 'Music/',
          ),
        ],
      );

      final provider = LocalMusicProvider(
        repository: _InMemoryLocalMusicRepository(gateway: gateway),
        importService: LocalMusicImportService(gateway: gateway),
      );
      addTearDown(provider.dispose);
      await provider.loadLibrary();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<QueueProvider>(create: (_) => QueueProvider()),
            ChangeNotifierProvider<PlayerProvider>(
              create: (context) => PlayerProvider(
                repository: _TrackingPlayerRepository(),
                queueProvider: context.read<QueueProvider>(),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: LocalMusicLibraryScreen(provider: provider),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('No Local Songs Imported Yet'), findsOneWidget);
      expect(find.byKey(const Key('local_music_empty_import_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('local_music_empty_import_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Sunset Drive'), findsOneWidget);
      expect(find.text('Analog Horizon • Night Waves'), findsOneWidget);
      expect(find.text('MP3'), findsOneWidget);
    });
  });

  group('Automatic MediaStore scanning, deduplication, and reconciliation', () {
    test('discovers across folders, preserves missing-metadata tracks, prevents duplicates, detects new and removed tracks', () async {
      final gateway = _FakeLocalMusicGateway();
      gateway.nextScanResponse = const DeviceAudioScanResponse(
        totalDiscovered: 5,
        tracks: <ScannedDeviceAudioTrack>[
          ScannedDeviceAudioTrack(
            mediaStoreId: 101,
            uri: 'content://media/external/audio/media/101',
            fileName: 'song_a.mp3',
            title: 'Song A',
            artist: 'Artist A',
            album: 'Album A',
            durationMs: 210000,
            sizeBytes: 4000000,
            mimeType: 'audio/mpeg',
            relativePath: 'Music/',
          ),
          ScannedDeviceAudioTrack(
            mediaStoreId: 102,
            uri: 'content://media/external/audio/media/102',
            fileName: 'voice_note.m4a',
            title: null,
            artist: null,
            album: null,
            durationMs: 45000,
            sizeBytes: 500000,
            mimeType: 'audio/mp4',
            relativePath: 'Recordings/',
          ),
          ScannedDeviceAudioTrack(
            mediaStoreId: 103,
            uri: 'content://media/external/audio/media/103',
            fileName: 'whatsapp_clip.opus',
            durationMs: 12000,
            sizeBytes: 120000,
            mimeType: 'audio/opus',
            relativePath: 'Download/Bluetooth/',
          ),
          ScannedDeviceAudioTrack(
            mediaStoreId: 104,
            uri: 'content://media/external/audio/media/104',
            fileName: 'not_audio.pdf',
            sizeBytes: 20000,
            mimeType: 'application/pdf',
            relativePath: 'Download/',
          ),
          // Duplicate MediaStore ID in same batch.
          ScannedDeviceAudioTrack(
            mediaStoreId: 101,
            uri: 'content://media/external/audio/media/101',
            fileName: 'song_a.mp3',
            title: 'Song A',
            artist: 'Artist A',
            sizeBytes: 4000000,
            mimeType: 'audio/mpeg',
          ),
        ],
      );

      final provider = LocalMusicProvider(
        repository: _InMemoryLocalMusicRepository(gateway: gateway),
        importService: LocalMusicImportService(gateway: gateway),
      );
      addTearDown(provider.dispose);
      await provider.loadLibrary();

      // First automatic scan.
      final first = await provider.importSongs();
      expect(first.totalDiscovered, 5);
      expect(first.importedCount, 3);
      expect(first.duplicateCount, 1);
      expect(first.unsupportedFiles, <String>['not_audio.pdf']);
      expect(provider.totalCount, 3);
      // Missing metadata track still imported with safe fallbacks.
      final voiceNote = provider.allTracks.firstWhere((t) => t.mediaStoreId == 102);
      expect(voiceNote.title, 'voice note');
      expect(voiceNote.artist, 'Unknown Artist');

      // Repeated scan: 0 duplicates added.
      final second = await provider.importSongs();
      expect(second.importedCount, 0);
      expect(second.duplicateCount, 4);
      expect(provider.totalCount, 3);

      // Next scan: 1 newly added song + track 103 removed from device.
      gateway.nextScanResponse = const DeviceAudioScanResponse(
        totalDiscovered: 3,
        tracks: <ScannedDeviceAudioTrack>[
          ScannedDeviceAudioTrack(
            mediaStoreId: 101,
            uri: 'content://media/external/audio/media/101',
            fileName: 'song_a.mp3',
            title: 'Song A (Remastered)',
            artist: 'Artist A',
            sizeBytes: 4000000,
            mimeType: 'audio/mpeg',
          ),
          ScannedDeviceAudioTrack(
            mediaStoreId: 102,
            uri: 'content://media/external/audio/media/102',
            fileName: 'voice_note.m4a',
            sizeBytes: 500000,
            mimeType: 'audio/mp4',
          ),
          ScannedDeviceAudioTrack(
            mediaStoreId: 105,
            uri: 'content://media/external/audio/media/105',
            fileName: 'new_download.flac',
            title: 'New Download',
            artist: 'New Artist',
            sizeBytes: 9000000,
            mimeType: 'audio/flac',
            relativePath: 'Download/',
          ),
        ],
      );

      final third = await provider.importSongs();
      expect(third.importedCount, 1);
      expect(provider.totalCount, 4);
      // Metadata reconciled in-place.
      final updatedA = provider.allTracks.firstWhere((t) => t.mediaStoreId == 101);
      expect(updatedA.title, 'Song A (Remastered)');
      // Removed source file marked inaccessible without deleting record.
      final removedClip = provider.allTracks.firstWhere((t) => t.mediaStoreId == 103);
      expect(removedClip.isAccessible, isFalse);
    });

    test('handles permission denied without false success message', () async {
      final gateway = _FakeLocalMusicGateway();
      gateway.nextScanResponse = const DeviceAudioScanResponse(
        permissionDenied: true,
      );
      final provider = LocalMusicProvider(
        repository: _InMemoryLocalMusicRepository(gateway: gateway),
        importService: LocalMusicImportService(gateway: gateway),
      );
      addTearDown(provider.dispose);
      await provider.loadLibrary();

      final result = await provider.importSongs();
      expect(result.permissionDenied, isTrue);
      expect(result.hasErrors, isTrue);
      expect(result.importedCount, 0);
      expect(result.buildSummaryMessage(), contains('permission'));
    });

    test('handles large library (1200 tracks) without arbitrary limit', () async {
      final gateway = _FakeLocalMusicGateway();
      final largeTracks = List<ScannedDeviceAudioTrack>.generate(
        1200,
        (i) => ScannedDeviceAudioTrack(
          mediaStoreId: 10000 + i,
          uri: 'content://media/external/audio/media/${10000 + i}',
          fileName: 'track_$i.mp3',
          title: 'Track $i',
          artist: 'Artist ${i % 20}',
          durationMs: 180000,
          sizeBytes: 3000000 + i,
          mimeType: 'audio/mpeg',
          relativePath: i.isEven ? 'Music/' : 'Download/Bluetooth/',
        ),
      );
      gateway.nextScanResponse = DeviceAudioScanResponse(
        totalDiscovered: 1200,
        tracks: largeTracks,
      );

      final provider = LocalMusicProvider(
        repository: _InMemoryLocalMusicRepository(gateway: gateway),
        importService: LocalMusicImportService(gateway: gateway),
      );
      addTearDown(provider.dispose);
      await provider.loadLibrary();

      final result = await provider.importSongs();
      expect(result.totalDiscovered, 1200);
      expect(result.importedCount, 1200);
      expect(provider.totalCount, 1200);
    });
  });
}

class _InMemoryLocalMusicRepository extends LocalMusicRepository {
  _InMemoryLocalMusicRepository({required super.gateway});

  LocalLibrarySnapshot _snapshot = const LocalLibrarySnapshot();

  @override
  Future<LocalLibrarySnapshot> loadLibrary({
    bool verifyAccessibility = true,
  }) async => _snapshot;

  @override
  Future<void> saveLibrary(LocalLibrarySnapshot snapshot) async {
    _snapshot = snapshot;
  }
}
