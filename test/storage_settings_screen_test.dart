import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/features/audio_settings/models/audio_settings_model.dart';
import 'package:cadence_ai/features/audio_settings/providers/audio_settings_provider.dart';
import 'package:cadence_ai/features/audio_settings/repositories/audio_settings_repository.dart';
import 'package:cadence_ai/features/audio_settings/services/audio_settings_service.dart';
import 'package:cadence_ai/features/downloads/models/download_model.dart';
import 'package:cadence_ai/features/downloads/providers/download_provider.dart';
import 'package:cadence_ai/features/downloads/repositories/download_repository.dart';
import 'package:cadence_ai/features/downloads/services/download_service.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/settings/screens/storage_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  late HttpServer server;
  late Directory tempRoot;
  late Directory vaultDir;
  late Directory cacheDir;
  late String baseUrl;
  late String persistedDownloadQuality;
  late List<String> serverCalls;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
  });

  setUp(() async {
    HttpOverrides.global = null;
    persistedDownloadQuality = 'lossless';
    serverCalls = <String>[];
    tempRoot = await Directory.systemTemp.createTemp('cadence_storage_test_');
    vaultDir = Directory('${tempRoot.path}${Platform.pathSeparator}vault')
      ..createSync(recursive: true);
    cacheDir = Directory('${tempRoot.path}${Platform.pathSeparator}cache')
      ..createSync(recursive: true);

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.address}:${server.port}';

    server.listen((HttpRequest req) async {
      final path = req.uri.path;
      serverCalls.add('${req.method} $path');

      if (path == '/api/v1/users/me/preferences' && req.method == 'GET') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'audio': <String, Object?>{
                'streamingQuality': 'high',
                'wifiStreamingQuality': 'lossless',
                'downloadQuality': persistedDownloadQuality,
              },
            },
          }),
        );
        await req.response.close();
        return;
      }

      if (path == '/api/v1/users/me/preferences' && req.method == 'PATCH') {
        final raw = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final audio = decoded['audio'] as Map<String, dynamic>?;
        if (audio != null && audio['downloadQuality'] is String) {
          persistedDownloadQuality = audio['downloadQuality'] as String;
        }
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'audio': <String, Object?>{
                'streamingQuality': 'high',
                'wifiStreamingQuality': 'lossless',
                'downloadQuality': persistedDownloadQuality,
              },
            },
          }),
        );
        await req.response.close();
        return;
      }

      if (path == '/audio/track.flac') {
        final payload = List<int>.filled(8192, 11);
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType('audio', 'flac');
        req.response.contentLength = payload.length;
        req.response.add(payload);
        await req.response.close();
        return;
      }

      if (path == '/audio/stem.wav') {
        final payload = List<int>.filled(4096, 22);
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType('audio', 'wav');
        req.response.contentLength = payload.length;
        req.response.add(payload);
        await req.response.close();
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    if (tempRoot.existsSync()) {
      try {
        tempRoot.deleteSync(recursive: true);
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (tempRoot.existsSync()) {
          tempRoot.deleteSync(recursive: true);
        }
      }
    }
  });

  DownloadProvider createDownloadsProvider() {
    final service = DownloadService(
      apiClient: ApiClient(baseUrl: baseUrl),
      storageDirectory: vaultDir,
      cacheDirectory: cacheDir,
    );
    return DownloadProvider(
      repository: DownloadRepository(service: service),
      readDefaultQuality: () => persistedDownloadQuality,
    );
  }

  AudioSettingsProvider createAudioSettingsProvider({HttpClient? httpClient}) {
    final service = AudioSettingsService(
      apiClient: ApiClient(baseUrl: baseUrl, httpClient: httpClient),
    );
    return AudioSettingsProvider(
      repository: AudioSettingsRepository(service: service),
      readAccessToken: () async => 'test-jwt-token',
    );
  }

  group('DownloadProvider storage policy & granular cleanup', () {
    test('tracks real app cache + vault bytes, persists cache limit, clears stems only, and purges cache safely', () async {
      final provider = createDownloadsProvider();
      addTearDown(provider.dispose);

      // Seed real app cache file + real downloaded track (8 KB) + real stem (4 KB).
      final cacheFile = File(
        '${cacheDir.path}${Platform.pathSeparator}waveform_cache.bin',
      )..writeAsBytesSync(List<int>.filled(2048, 5));

      expect(
        await provider.startDownload(
          TrackModel(
            id: 'trk_music_1',
            title: 'Nocturnal Drift',
            artistId: 'art_1',
            artistName: 'Kaelen Vance',
            audioUrl: '$baseUrl/audio/track.flac',
          ),
          category: DownloadCategory.track,
        ),
        isTrue,
      );
      expect(
        await provider.startDownload(
          TrackModel(
            id: 'trk_stem_1',
            title: 'Nocturnal Vocals Stem',
            artistId: 'art_1',
            artistName: 'Kaelen Vance',
            audioUrl: '$baseUrl/audio/stem.wav',
          ),
          category: DownloadCategory.stem,
        ),
        isTrue,
      );

      await provider.verifyLocalVault();
      expect(provider.verifiedAudioCount, 1);
      expect(provider.verifiedStemCount, 1);
      expect(provider.audioStorageBytes, 8192);
      expect(provider.stemStorageBytes, 4096);
      expect(provider.appCacheBytes, 2048);
      expect(provider.totalCacheBytes, 2048);

      // Persist custom storage limit and verify reload preserves it.
      await provider.setCacheLimitMb(4096);
      expect(provider.cacheLimitMb, 4096);

      final reloaded = createDownloadsProvider();
      addTearDown(reloaded.dispose);
      await reloaded.loadDownloads();
      expect(reloaded.cacheLimitMb, 4096);

      // Clear stems only -> removes stem file, preserves music track.
      final removedStems = await provider.clearStemsOnly();
      expect(removedStems, 1);
      expect(provider.verifiedStemCount, 0);
      expect(provider.verifiedAudioCount, 1);

      // Purge cache -> removes waveform_cache.bin, preserves music track.
      final reclaimed = await provider.purgeTempAndOrphanedFiles();
      expect(reclaimed, 2048);
      expect(cacheFile.existsSync(), isFalse);
      expect(provider.totalCacheBytes, 0);
      expect(provider.verifiedAudioCount, 1);
    });
  });

  group('StorageSettingsScreen UI, format sync & BR-017 confirmations', () {
    testWidgets(
      'displays real device metrics, persists download format, and guards destructive actions with confirmations',
      (WidgetTester tester) async {
        HttpOverrides.global = null;
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final audioHttpClient = HttpClient();
        final downloads = createDownloadsProvider();
        final audioSettings = createAudioSettingsProvider(
          httpClient: audioHttpClient,
        );
        addTearDown(() {
          audioHttpClient.close(force: true);
          downloads.dispose();
          audioSettings.dispose();
        });

        // Seed real files on disk before building screen.
        await tester.runAsync(() async {
          File('${cacheDir.path}${Platform.pathSeparator}dsp_preview.bin')
              .writeAsBytesSync(List<int>.filled(2048, 3));
          await audioSettings.load();
          await downloads.loadDownloads();
          await downloads.startDownload(
            TrackModel(
              id: 'trk_1',
              title: 'Midnight Echoes',
              artistId: 'art_1',
              artistName: 'Kaelen Vance',
              audioUrl: '$baseUrl/audio/track.flac',
            ),
            category: DownloadCategory.track,
          );
          await downloads.startDownload(
            TrackModel(
              id: 'trk_stem_1',
              title: 'Midnight Drums Stem',
              artistId: 'art_1',
              artistName: 'Kaelen Vance',
              audioUrl: '$baseUrl/audio/stem.wav',
            ),
            category: DownloadCategory.stem,
          );
        });

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<DownloadProvider>.value(value: downloads),
              ChangeNotifierProvider<AudioSettingsProvider>.value(
                value: audioSettings,
              ),
            ],
            child: MaterialApp(
              home: StorageSettingsScreen(
                downloadProvider: downloads,
                audioSettingsProvider: audioSettings,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Real SHA-256 verification status + real Storage Engine metrics.
        expect(
          find.text('All 2 Offline Files Verified (SHA-256)'),
          findsOneWidget,
        );
        expect(find.text('Storage Engine'), findsOneWidget);
        expect(find.text('8.0 KB • 1 track'), findsOneWidget);
        expect(find.text('4.0 KB • 1 stem'), findsOneWidget);
        expect(find.text('2.0 KB local cache'), findsOneWidget);

        // Select Hi-Res Studio Master download format -> syncs to backend PATCH.
        await tester.scrollUntilVisible(
          find.byKey(const Key('download_format_hires')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('download_format_hires')));
        for (var i = 0; i < 20 && persistedDownloadQuality != 'hires'; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        await tester.pumpAndSettle();
        expect(
          audioSettings.settings.downloadQuality,
          AudioQualityTier.hires.apiValue,
        );
        expect(persistedDownloadQuality, 'hires');
        expect(serverCalls, contains('PATCH /api/v1/users/me/preferences'));

        // Toggle Download Over Wi-Fi Only off.
        await tester.scrollUntilVisible(
          find.byKey(const Key('storage_wifi_only_switch')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('storage_wifi_only_switch')));
        await tester.pumpAndSettle();
        expect(downloads.wifiOnlyDownloads, isFalse);

        // BR-017: Clear Stems requires explicit confirmation (cancel first, then confirm).
        await tester.scrollUntilVisible(
          find.byKey(const Key('storage_clear_stems_button')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('storage_clear_stems_button')));
        await tester.pumpAndSettle();
        expect(find.text('Clear Downloaded AI Stems?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(downloads.verifiedStemCount, 1);

        await tester.tap(find.byKey(const Key('storage_clear_stems_button')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('storage_confirm_clear_stems_button')),
        );
        await tester.pumpAndSettle();
        expect(downloads.verifiedStemCount, 0);
        expect(downloads.verifiedAudioCount, 1);

        // BR-017: Purge Cache requires confirmation and clears real cache file.
        await tester.tap(find.byKey(const Key('storage_purge_cache_button')));
        await tester.pumpAndSettle();
        expect(find.text('Purge Temporary & App Cache?'), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('storage_confirm_purge_cache_button')),
        );
        await tester.pumpAndSettle();
        expect(downloads.totalCacheBytes, 0);

        // BR-017: Clear All Downloaded Content requires confirmation and empties vault.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('storage_clear_all_button')));
        await tester.pumpAndSettle();
        expect(find.text('Clear All Downloaded Content?'), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('storage_confirm_clear_all_button')),
        );
        await tester.pumpAndSettle();
        expect(downloads.completedCount, 0);
        expect(downloads.audioStorageBytes, 0);
        audioHttpClient.close(force: true);
      },
    );
  });
}
