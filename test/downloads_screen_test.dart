import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/features/downloads/models/download_model.dart';
import 'package:cadence_ai/features/downloads/providers/download_provider.dart';
import 'package:cadence_ai/features/downloads/repositories/download_repository.dart';
import 'package:cadence_ai/features/downloads/screens/downloads_screen.dart';
import 'package:cadence_ai/features/downloads/services/download_service.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  late HttpServer server;
  late Directory tempDir;
  late String baseUrl;
  late List<String> serverCalls;
  Completer<void>? slowChunkGate;
  Completer<void>? slowFirstChunkSent;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
  });

  setUp(() async {
    HttpOverrides.global = null;
    serverCalls = <String>[];
    slowChunkGate = null;
    slowFirstChunkSent = null;
    tempDir = await Directory.systemTemp.createTemp('cadence_dl_test_');

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.address}:${server.port}';

    server.listen((HttpRequest req) async {
      final path = req.uri.path;
      serverCalls.add('${req.method} $path');

      if (path == '/api/v1/downloads' && req.method == 'GET') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'items': const <Object?>[],
              'summary': <String, Object?>{
                'totalRecords': 0,
                'completedCount': 0,
                'totalBytes': 0,
              },
              'availableTracks': <Map<String, Object?>>[
                <String, Object?>{
                  'id': 'trk_ok_1',
                  'trackId': 'trk_ok_1',
                  'title': 'Midnight Echoes',
                  'artistId': 'art_1',
                  'artistName': 'Kaelen Vance',
                  'albumTitle': 'Velvet Horizon',
                  'audioUrl': '$baseUrl/audio/ok.flac',
                  'durationSeconds': 210,
                  'isDownloadable': true,
                  'isAiSynthesized': false,
                },
                <String, Object?>{
                  'id': 'trk_stem_2',
                  'trackId': 'trk_stem_2',
                  'title': 'Vocal Isolation Stem',
                  'artistId': 'art_2',
                  'artistName': 'Cadence Studio',
                  'audioUrl': '$baseUrl/audio/stem.wav',
                  'durationSeconds': 180,
                  'isDownloadable': true,
                  'isAiSynthesized': true,
                },
              ],
            },
          }),
        );
        await req.response.close();
        return;
      }

      if (path == '/api/v1/downloads' && req.method == 'POST') {
        final rawBody = await utf8.decoder.bind(req).join();
        final body = jsonDecode(rawBody) as Map<String, dynamic>;
        final trackId = body['trackId'] as String? ?? '';
        if (trackId == 'trk_restricted') {
          req.response.statusCode = HttpStatus.forbidden;
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode(<String, Object?>{
              'success': false,
              'error': <String, Object?>{
                'code': 'download_not_permitted',
                'message': 'This track is not licensed for offline downloads.',
              },
            }),
          );
          await req.response.close();
          return;
        }

        final audioUrl = trackId == 'trk_slow'
            ? '$baseUrl/audio/slow.mp3'
            : (trackId == 'trk_fail'
                  ? '$baseUrl/audio/fail.mp3'
                  : (trackId == 'trk_stem_2'
                        ? '$baseUrl/audio/stem.wav'
                        : '$baseUrl/audio/ok.flac'));

        req.response.statusCode = HttpStatus.created;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'downloadId': 'dl_$trackId',
              'trackId': trackId,
              'title': trackId == 'trk_stem_2'
                  ? 'Vocal Isolation Stem'
                  : (trackId == 'trk_slow'
                        ? 'Slow Stream Track'
                        : 'Midnight Echoes'),
              'artistId': 'art_1',
              'artistName': 'Kaelen Vance',
              'audioUrl': audioUrl,
              'downloadUrl': audioUrl,
              'durationSeconds': 210,
              'quality': body['quality'] ?? 'lossless',
              'category': body['category'] ?? 'track',
              'status': 'queued',
              'sizeBytes': 0,
            },
          }),
        );
        await req.response.close();
        return;
      }

      if (path.startsWith('/api/v1/downloads/') && req.method == 'PATCH') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode(<String, Object?>{'success': true}));
        await req.response.close();
        return;
      }

      if (path.startsWith('/api/v1/downloads') && req.method == 'DELETE') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{'removed': true, 'removedCount': 1},
          }),
        );
        await req.response.close();
        return;
      }

      if (path == '/audio/ok.flac' || path == '/audio/stem.wav') {
        final payload = List<int>.filled(4096, 42);
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType(
          'audio',
          path.endsWith('.flac') ? 'flac' : 'wav',
        );
        req.response.contentLength = payload.length;
        req.response.add(payload.sublist(0, 2048));
        await req.response.flush();
        req.response.add(payload.sublist(2048));
        await req.response.close();
        return;
      }

      if (path == '/audio/slow.mp3') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType('audio', 'mpeg');
        req.response.contentLength = 8192;
        req.response.add(List<int>.filled(2048, 7));
        await req.response.flush();
        slowFirstChunkSent?.complete();
        await slowChunkGate?.future.timeout(
          const Duration(seconds: 3),
          onTimeout: () {},
        );
        try {
          req.response.add(List<int>.filled(6144, 7));
          await req.response.close();
        } catch (_) {
          // Client aborted stream during cancellation test.
        }
        return;
      }

      if (path == '/audio/fail.mp3') {
        req.response.statusCode = HttpStatus.internalServerError;
        req.response.write('upstream stream failure');
        await req.response.close();
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    if (await tempDir.exists()) {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    }
  });

  DownloadProvider createProvider() {
    final service = DownloadService(
      apiClient: ApiClient(baseUrl: baseUrl),
      storageDirectory: tempDir,
    );
    return DownloadProvider(
      repository: DownloadRepository(service: service),
      readAccessToken: () async => 'test-jwt-token',
      readDefaultQuality: () => 'lossless',
    );
  }

  group('AudioPlayerService.resolveAudioUri offline file support', () {
    test('resolves file:// URIs and Windows/POSIX local paths cleanly', () {
      final fileUri = AudioPlayerService.resolveAudioUri(
        'file:///tmp/cadence/track.flac',
      );
      expect(fileUri?.scheme, 'file');

      final posixPath = AudioPlayerService.resolveAudioUri(
        '/data/user/0/cadence/downloads/track.flac',
      );
      expect(posixPath?.scheme, 'file');

      final apiRelative = AudioPlayerService.resolveAudioUri(
        '/api/v1/media/med_123/stream',
      );
      expect(apiRelative?.scheme, anyOf('http', 'https'));
    });
  });

  group('DownloadProvider real local storage lifecycle', () {
    test('streams real bytes to local device storage, verifies file, and persists manifest', () async {
      final provider = createProvider();
      addTearDown(provider.dispose);

      await provider.loadDownloads();
      expect(provider.completedCount, 0);
      expect(provider.availableTracks.length, 2);

      final track = provider.availableTracks.first.toTrackModel();
      final ok = await provider.startDownload(track);
      expect(ok, isTrue);
      expect(provider.completedCount, 1);
      expect(provider.totalStorageBytes, 4096);

      final saved = provider.findByTrackId('trk_ok_1');
      expect(saved, isNotNull);
      expect(saved!.canPlayOffline, isTrue);
      expect(saved.localPath, endsWith('.flac'));
      expect(await File(saved.localPath).exists(), isTrue);
      expect(await File(saved.localPath).length(), 4096);

      // Local TrackModel points to file:// URI for true offline playback.
      final offlineTrack = saved.toOfflineTrackModel();
      expect(offlineTrack.audioUrl, startsWith('file://'));

      // Backend metadata endpoints were synced.
      expect(serverCalls, contains('POST /api/v1/downloads'));
      expect(serverCalls, contains('PATCH /api/v1/downloads/trk_ok_1'));

      // Re-loading a fresh provider reads manifest and verifies local file.
      final reloaded = createProvider();
      addTearDown(reloaded.dispose);
      await reloaded.loadDownloads();
      expect(reloaded.completedCount, 1);
      expect(reloaded.totalStorageBytes, 4096);
    });

    test(
      'enforces FR-DL-01 backend 403 download_not_permitted error cleanly',
      () async {
        final provider = createProvider();
        addTearDown(provider.dispose);

        const restricted = TrackModel(
          id: 'trk_restricted',
          title: 'Stream Only Exclusive',
          artistId: 'art_x',
          artistName: 'Restricted Label',
          audioUrl: 'http://localhost/audio/restricted.mp3',
        );

        final ok = await provider.startDownload(restricted);
        expect(ok, isFalse);
        expect(provider.completedCount, 0);
        expect(
          provider.errorMessage,
          contains('not licensed for offline downloads'),
        );
        expect(
          provider.findByTrackId('trk_restricted')?.status,
          DownloadStatus.failed,
        );
      },
    );

    test('supports live cancellation of in-flight HTTP download and deletes partial file', () async {
      final provider = createProvider();
      addTearDown(provider.dispose);

      slowFirstChunkSent = Completer<void>();
      slowChunkGate = Completer<void>();

      const slowTrack = TrackModel(
        id: 'trk_slow',
        title: 'Slow Stream Track',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        audioUrl: 'http://localhost/audio/slow.mp3',
      );

      final downloadFuture = provider.startDownload(slowTrack);
      await slowFirstChunkSent!.future.timeout(const Duration(seconds: 3));
      await provider.cancelDownload('trk_slow');
      slowChunkGate!.complete();

      final result = await downloadFuture;
      expect(result, isFalse);
      expect(
        provider.findByTrackId('trk_slow')?.status,
        DownloadStatus.cancelled,
      );
      expect(
        await File('${tempDir.path}${Platform.pathSeparator}trk_slow.part')
            .exists(),
        isFalse,
      );
    });

    test('handles download error state and removes local files on delete & clearAll', () async {
      final provider = createProvider();
      addTearDown(provider.dispose);

      const failingTrack = TrackModel(
        id: 'trk_fail',
        title: 'Broken Stream',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        audioUrl: 'http://localhost/audio/fail.mp3',
      );
      final failed = await provider.startDownload(failingTrack);
      expect(failed, isFalse);
      expect(provider.findByTrackId('trk_fail')?.status, DownloadStatus.failed);

      // Download a valid track, then remove it and verify file deletion.
      final validTrack = TrackModel(
        id: 'trk_ok_1',
        title: 'Midnight Echoes',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        audioUrl: '$baseUrl/audio/ok.flac',
      );
      expect(await provider.startDownload(validTrack), isTrue);
      final localPath = provider.findByTrackId('trk_ok_1')!.localPath;
      expect(await File(localPath).exists(), isTrue);

      await provider.removeDownload('trk_ok_1');
      expect(await File(localPath).exists(), isFalse);
      expect(provider.findByTrackId('trk_ok_1'), isNull);

      await provider.clearAllDownloads();
      expect(provider.downloads, isEmpty);
    });
  });

  group('DownloadsScreen UI & interaction tests', () {
    testWidgets(
      'renders Offline Vault, starts real download, plays offline, and confirms clear-all',
      (WidgetTester tester) async {
        HttpOverrides.global = null;
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final provider = createProvider();
        final queueProvider = QueueProvider();
        final playerProvider = PlayerProvider(queueProvider: queueProvider);
        addTearDown(() async {
          provider.dispose();
          queueProvider.dispose();
          playerProvider.dispose();
        });

        await tester.runAsync(() async {
          await provider.loadDownloads();
        });

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<DownloadProvider>.value(value: provider),
              ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
              ChangeNotifierProvider<PlayerProvider>.value(
                value: playerProvider,
              ),
            ],
            child: MaterialApp(
              home: DownloadsScreen(
                provider: provider,
                playerProvider: playerProvider,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Empty vault state + truthful 0 B storage display (no fake GB metrics).
        expect(find.text('Offline Vault'), findsOneWidget);
        expect(find.text('0 B Used'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const Key('downloads_empty_state')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const Key('downloads_empty_state')), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Midnight Echoes'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Midnight Echoes'), findsOneWidget);

        // Start a real download from the Available section.
        await tester.runAsync(() async {
          final track = provider.availableTracks.first.toTrackModel();
          await provider.startDownload(track);
        });
        await tester.pumpAndSettle();

        // Scroll back to top to inspect updated storage card & Local Ready badge.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
        await tester.pumpAndSettle();

        // Storage card now reflects real 4.0 KB file size and Local Ready status.
        expect(find.text('4.0 KB Used'), findsOneWidget);
        expect(find.text('Local Ready'), findsOneWidget);
        expect(find.text('On Device'), findsOneWidget);

        // Toggle Offline-Only Mode switch.
        await tester.tap(find.byKey(const Key('offline_only_mode_switch')));
        await tester.pump();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();
        expect(provider.offlineOnlyMode, isTrue);

        // Tapping Shuffle Vault plays the verified local file:// track offline.
        await tester.ensureVisible(
          find.byKey(const Key('shuffle_vault_button')),
        );
        await tester.tap(find.byKey(const Key('shuffle_vault_button')));
        await tester.pumpAndSettle();
        expect(playerProvider.state.currentTrack?.id, 'trk_ok_1');
        expect(
          playerProvider.state.currentTrack?.audioUrl,
          startsWith('file://'),
        );

        // Open Manage storage sheet -> Clear All requires explicit confirmation.
        await tester.ensureVisible(
          find.byKey(const Key('storage_manage_button')),
        );
        await tester.tap(find.byKey(const Key('storage_manage_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sheet_clear_all_downloads')));
        await tester.pumpAndSettle();
        expect(find.text('Clear All Downloads?'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('confirm_clear_all_downloads_button')),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          for (var i = 0; i < 40 && provider.completedCount > 0; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();

        expect(provider.completedCount, 0);
        expect(find.text('0 B Used'), findsOneWidget);
      },
    );
  });
}
