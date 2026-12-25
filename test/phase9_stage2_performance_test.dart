import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/features/downloads/services/download_service.dart';
import 'package:cadence_ai/features/downloads/services/vault_checksum.dart';
import 'package:cadence_ai/features/local_music/models/local_track_model.dart';
import 'package:cadence_ai/features/local_music/providers/local_music_provider.dart';
import 'package:cadence_ai/features/local_music/repositories/local_music_repository.dart';
import 'package:cadence_ai/features/local_music/services/local_music_import_service.dart';
import 'package:cadence_ai/features/local_music/services/local_music_platform_channel.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_visualizer_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_session_storage_service.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePlayerEngine extends AudioPlayerService {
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
  final StreamController<int?> sessionCtrl = StreamController<int?>.broadcast();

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
  Stream<int?> get androidAudioSessionIdStream => sessionCtrl.stream;

  @override
  int? get currentAudioSessionId => 42;

  @override
  Future<Duration?> loadTrack(
    TrackModel track, {
    Map<String, String>? headers,
  }) async {
    durationCtrl.add(track.duration);
    return track.duration;
  }

  @override
  Future<void> play() async {
    statusCtrl.add(PlaybackStatus.playing);
  }

  @override
  Future<void> pause() async {
    statusCtrl.add(PlaybackStatus.paused);
  }

  @override
  Future<void> dispose() async {
    await positionCtrl.close();
    await bufferedCtrl.close();
    await durationCtrl.close();
    await statusCtrl.close();
    await completedCtrl.close();
    await sessionCtrl.close();
  }
}

class _CountingVisualizerGateway implements AudioVisualizerGateway {
  int hasPermissionCalls = 0;
  int attachCalls = 0;
  int detachCalls = 0;
  int setEnabledCalls = 0;
  final StreamController<List<double>> _bandsCtrl =
      StreamController<List<double>>.broadcast();

  @override
  Stream<List<double>> get fftBandStream => _bandsCtrl.stream;

  @override
  Future<bool> hasPermission() async {
    hasPermissionCalls++;
    return true;
  }

  @override
  Future<bool> attach(int audioSessionId) async {
    attachCalls++;
    return true;
  }

  @override
  Future<bool> setEnabled(bool enabled) async {
    setEnabledCalls++;
    return true;
  }

  @override
  Future<void> detach() async {
    detachCalls++;
  }

  Future<void> close() async {
    await _bandsCtrl.close();
  }
}

class _StubLocalGateway extends LocalMusicPlatformChannel {
  _StubLocalGateway(this.storageDir);

  final String storageDir;

  @override
  Future<String?> getStorageDirectory() async => storageDir;

  @override
  Future<DeviceAudioScanResponse> scanDeviceAudio() async =>
      const DeviceAudioScanResponse();

  @override
  Future<Map<String, String?>> extractArtworkBatch(
    List<ArtworkExtractionRequest> requests,
  ) async => const <String, String?>{};
}

void main() {
  group('Phase 9 Stage 2 — Performance & Resource Regression Tests', () {
    test(
      'PlayerProvider isolates 5Hz position/buffer ticks from notifyListeners and eliminates visualizer MethodChannel churn',
      () async {
        final engine = _FakePlayerEngine();
        final vizGateway = _CountingVisualizerGateway();
        final vizService = AudioVisualizerService(gateway: vizGateway);
        final provider = PlayerProvider(
          repository: PlayerRepository(
            playbackService: PlaybackService(audioPlayerService: engine),
          ),
          visualizerService: vizService,
        );
        addTearDown(() async {
          provider.dispose();
          await vizGateway.close();
        });

        const track = TrackModel(
          id: 'trk_perf_1',
          title: 'Perf Track',
          artistId: 'art_1',
          artistName: 'Cadence',
          durationSeconds: 180,
          audioUrl: 'https://example.com/audio.mp3',
        );

        await provider.playTrack(track);
        await Future<void>.delayed(const Duration(milliseconds: 30));

        var notifyCount = 0;
        var positionNotifies = 0;
        var bufferedNotifies = 0;
        provider.addListener(() => notifyCount++);
        provider.positionListenable.addListener(() => positionNotifies++);
        provider.bufferedPositionListenable.addListener(
          () => bufferedNotifies++,
        );

        final attachBefore = vizGateway.attachCalls;
        final permBefore = vizGateway.hasPermissionCalls;

        // Simulate 5 seconds of 200ms position + buffer updates (25 ticks each).
        for (var i = 1; i <= 25; i++) {
          engine.positionCtrl.add(Duration(milliseconds: i * 200));
          engine.bufferedCtrl.add(Duration(milliseconds: i * 400));
        }
        await Future<void>.delayed(const Duration(milliseconds: 30));

        // 0 ChangeNotifier broadcasts & 0 extra MethodChannel calls!
        expect(notifyCount, 0);
        expect(vizGateway.attachCalls, attachBefore);
        expect(vizGateway.hasPermissionCalls, permBefore);
        // Progress listenables still updated accurately on every tick.
        expect(positionNotifies, 25);
        expect(bufferedNotifies, 25);
        expect(
          provider.positionListenable.value,
          const Duration(milliseconds: 5000),
        );
        expect(provider.state.position, const Duration(milliseconds: 5000));
      },
    );

    test(
      'LocalMusicProvider caches visibleTracks across reads and invalidates cleanly on search/sort',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'cadence_local_perf_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final gateway = _StubLocalGateway(tempDir.path);
        final repo = LocalMusicRepository(gateway: gateway);
        final tracks = List<LocalTrackModel>.generate(
          500,
          (i) => LocalTrackModel(
            id: 'loc_$i',
            uri: 'file:///music/song_$i.mp3',
            title: '  Track   ${500 - i}  ',
            artist: 'Artist ${i % 25}',
            album: 'Album ${i % 10}',
            durationMs: 180000 + i * 100,
            fileName: 'song_$i.mp3',
            importedAt: DateTime.utc(2026, 1, 1).add(Duration(seconds: i)),
          ),
        );
        await repo.saveLibrary(LocalLibrarySnapshot(tracks: tracks));

        final provider = LocalMusicProvider(
          repository: repo,
          importService: LocalMusicImportService(gateway: gateway),
        );
        addTearDown(provider.dispose);
        await provider.loadLibrary(verifyAccessibility: false);

        final first = provider.visibleTracks;
        final cachedSw = Stopwatch()..start();
        for (var i = 0; i < 100; i++) {
          final hit = provider.visibleTracks;
          expect(identical(hit, first), isTrue);
        }
        cachedSw.stop();

        expect(first.length, 500);
        expect(cachedSw.elapsedMilliseconds, lessThan(20));

        provider.setSearchQuery('Track   100');
        final searched = provider.visibleTracks;
        expect(identical(searched, first), isFalse);
        expect(searched.length, 1);

        provider.setSearchQuery('');
        provider.setSortOption(LocalMusicSortOption.artist);
        final byArtist = provider.visibleTracks;
        expect(identical(byArtist, first), isFalse);
        expect(byArtist.length, 500);
        await provider.flushPersistence();
      },
    );

    test(
      'DownloadService verifies file integrity and scans vault asynchronously off UI isolate',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'cadence_dl_perf_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final service = DownloadService(
          storageDirectory: tempDir,
          forceIsolateHashing: true,
        );
        final payload = Uint8List.fromList(
          List<int>.generate(256 * 1024, (i) => i % 251),
        );
        final expectedSha = VaultChecksum.sha256Hex(payload);
        final audioFile = File('${tempDir.path}${Platform.pathSeparator}t1.mp3');
        await audioFile.writeAsBytes(payload, flush: true);

        final result = await service.verifyLocalFileIntegrity(
          audioFile.path,
          expectedSha256: expectedSha,
        );
        expect(result.isValid, isTrue);
        expect(result.actualSha256, expectedSha);
        expect(result.sizeBytes, payload.length);

        final scan = await service.scanVaultDiskUsage(const []);
        expect(scan.orphanFileCount, 1);
        expect(scan.tempOrOrphanBytes, payload.length);
      },
    );

    test(
      'ApiClient deduplicates concurrent identical GETs',
      () async {
        var hits = 0;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((req) async {
          hits++;
          await Future<void>.delayed(const Duration(milliseconds: 60));
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(<String, dynamic>{'ok': true, 'hit': hits}));
          await req.response.close();
        });

        final client = ApiClient(
          baseUrl: 'http://127.0.0.1:${server.port}',
        );
        addTearDown(() => client.close(force: true));

        final results = await Future.wait<Map<String, dynamic>>(
          <Future<Map<String, dynamic>>>[
            client.get('/api/v1/test/dedupe'),
            client.get('/api/v1/test/dedupe'),
            client.get('/api/v1/test/dedupe'),
          ],
        );

        expect(hits, 1);
        expect(results.length, 3);
        expect(results[0]['hit'], 1);
        expect(results[2]['hit'], 1);
      },
    );

    test(
      'PersistedPlaybackSession omits duplicate originalQueue when unshuffled and round-trips large queues',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'cadence_sess_perf_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final tracks = List<TrackModel>.generate(
          60,
          (i) => TrackModel(
            id: 'trk_$i',
            title: 'Song $i',
            artistId: 'art_$i',
            artistName: 'Artist $i',
            durationSeconds: 180,
            audioUrl: 'https://example.com/song_$i.mp3',
          ),
        );
        final session = PersistedPlaybackSession(
          queue: tracks,
          originalQueue: tracks,
          currentIndex: 5,
          currentTrackId: 'trk_5',
          positionMs: 42000,
        );

        final map = session.toMap();
        expect(map.containsKey('originalQueue'), isFalse);

        final storage = PlaybackSessionStorageService(
          storageFilePath:
              '${tempDir.path}${Platform.pathSeparator}session.json',
        );
        await storage.saveSession(session);
        final restored = await storage.loadSession();

        expect(restored, isNotNull);
        expect(restored!.queue.length, 60);
        expect(restored.originalQueue.length, 60);
        expect(restored.currentIndex, 5);
        expect(restored.positionMs, 42000);
      },
    );
  });
}
