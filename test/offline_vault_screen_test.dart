import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/features/downloads/models/download_model.dart';
import 'package:cadence_ai/features/downloads/providers/download_provider.dart';
import 'package:cadence_ai/features/downloads/repositories/download_repository.dart';
import 'package:cadence_ai/features/downloads/screens/offline_vault_screen.dart';
import 'package:cadence_ai/features/downloads/services/download_service.dart';
import 'package:cadence_ai/features/downloads/services/vault_checksum.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  late HttpServer server;
  late Directory tempRoot;
  late Directory vaultDir;
  late String baseUrl;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
  });

  setUp(() async {
    HttpOverrides.global = null;
    tempRoot = await Directory.systemTemp.createTemp('cadence_vault_test_');
    vaultDir = Directory('${tempRoot.path}${Platform.pathSeparator}vault')
      ..createSync(recursive: true);

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.address}:${server.port}';

    server.listen((HttpRequest req) async {
      final path = req.uri.path;
      if (path == '/audio/track.flac') {
        final payload = List<int>.filled(6144, 19);
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType('audio', 'flac');
        req.response.contentLength = payload.length;
        req.response.add(payload);
        await req.response.close();
        return;
      }
      if (path == '/audio/stem.wav') {
        final payload = List<int>.filled(2048, 37);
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

  DownloadService createService() => DownloadService(
    apiClient: ApiClient(baseUrl: baseUrl),
    storageDirectory: vaultDir,
  );

  DownloadProvider createProvider() => DownloadProvider(
    repository: DownloadRepository(service: createService()),
    readDefaultQuality: () => 'lossless',
  );

  group('VaultChecksum & security confinement', () {
    test('matches FIPS 180-4 SHA-256 test vector', () {
      final digest = VaultChecksum.sha256Hex(
        Uint8List.fromList(utf8.encode('abc')),
      );
      expect(
        digest,
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test(
      'blocks verification and deletion of files outside the app-private vault',
      () async {
        final service = createService();
        final outsideFile = File(
          '${tempRoot.path}${Platform.pathSeparator}outside_secret.txt',
        )..writeAsStringSync('do-not-delete');

        expect(await service.isPathInsideVault(outsideFile.path), isFalse);

        final verification = await service.verifyLocalFileIntegrity(
          outsideFile.path,
        );
        expect(verification.isInsideVault, isFalse);
        expect(verification.isValid, isFalse);

        await service.deleteLocalFile(outsideFile.path);
        expect(outsideFile.existsSync(), isTrue);
      },
    );

    test('detects tampered local file via SHA-256 mismatch and cleans orphan .part files', () async {
      final provider = createProvider();
      addTearDown(provider.dispose);

      final track = TrackModel(
        id: 'trk_vault_1',
        title: 'Midnight Resonance',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        audioUrl: '$baseUrl/audio/track.flac',
        durationSeconds: 224,
      );

      expect(await provider.startDownload(track), isTrue);
      final saved = provider.findByTrackId('trk_vault_1')!;
      expect(saved.hasSha256, isTrue);
      expect(saved.canPlayOffline, isTrue);

      // Place an untracked stale .part file inside the vault directory.
      final stalePart = File(
        '${vaultDir.path}${Platform.pathSeparator}stale_transfer.part',
      )..writeAsBytesSync(List<int>.filled(1024, 9));

      await provider.verifyLocalVault();
      expect(provider.orphanFileCount, 1);
      expect(provider.tempOrOrphanBytes, 1024);

      final reclaimed = await provider.purgeTempAndOrphanedFiles();
      expect(reclaimed, 1024);
      expect(stalePart.existsSync(), isFalse);
      expect(provider.orphanFileCount, 0);
      expect(File(saved.localPath).existsSync(), isTrue);

      // Tamper with the verified audio file's bytes on disk.
      File(saved.localPath).writeAsBytesSync(List<int>.filled(6144, 99));
      await provider.verifyLocalVault();

      final checked = provider.findByTrackId('trk_vault_1')!;
      expect(checked.canPlayOffline, isFalse);
      expect(checked.status, DownloadStatus.failed);
      expect(checked.errorMessage, contains('SHA-256 integrity mismatch'));
      expect(provider.corruptedCount, 1);
    });
  });

  group('OfflineVaultScreen UI, offline playback & file management', () {
    testWidgets(
      'displays verified local content, filters stems, plays offline file://, inspects SHA-256, and clears vault',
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
        addTearDown(() {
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
              home: OfflineVaultScreen(
                provider: provider,
                playerProvider: playerProvider,
                queueProvider: queueProvider,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Empty state with honest 0 B storage and no fabricated metrics.
        expect(find.text('0 B Used'), findsOneWidget);
        expect(find.text('VAULT EMPTY'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const Key('vault_empty_state')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Offline Vault is Empty'), findsOneWidget);

        // Download a real Track (6 KB) and a real AI Stem (2 KB) to local vault.
        await tester.runAsync(() async {
          await provider.startDownload(
            TrackModel(
              id: 'trk_offline_1',
              title: 'Midnight Resonance',
              artistId: 'art_1',
              artistName: 'Kaelen Vance',
              audioUrl: '$baseUrl/audio/track.flac',
              durationSeconds: 215,
            ),
            category: DownloadCategory.track,
          );
          await provider.startDownload(
            TrackModel(
              id: 'trk_stem_1',
              title: 'Liquid Architecture Vocals',
              artistId: 'art_2',
              artistName: 'NeuroDyne',
              audioUrl: '$baseUrl/audio/stem.wav',
              durationSeconds: 184,
            ),
            category: DownloadCategory.stem,
          );
        });
        await tester.pumpAndSettle();

        // Scroll to top and confirm real 8.0 KB total storage & LOCAL READY badge.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
        await tester.pumpAndSettle();

        expect(find.text('8.0 KB Used'), findsOneWidget);
        expect(find.text('LOCAL READY'), findsOneWidget);

        // Filter to AI Stems only.
        await tester.scrollUntilVisible(
          find.byKey(const Key('vault_chip_stem')),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('vault_chip_stem')));
        await tester.pumpAndSettle();
        expect(find.text('Liquid Architecture Vocals'), findsOneWidget);
        expect(find.text('Midnight Resonance'), findsNothing);

        // Tap stem item to play its local file:// URI offline.
        await tester.tap(find.byKey(const Key('vault_item_trk_stem_1')));
        await tester.pumpAndSettle();
        expect(playerProvider.state.currentTrack?.id, 'trk_stem_1');
        expect(
          playerProvider.state.currentTrack?.audioUrl,
          startsWith('file://'),
        );

        // Inspect real SHA-256 fingerprint via item context menu.
        await tester.tap(find.byKey(const Key('vault_item_menu_trk_stem_1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('File & SHA-256 Details'));
        await tester.pumpAndSettle();
        expect(find.text('Local Vault File Details'), findsOneWidget);
        expect(
          find.byKey(const Key('vault_file_sha256_trk_stem_1')),
          findsOneWidget,
        );
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // Reset chip to All and enable Offline Only Mode.
        await tester.ensureVisible(find.byKey(const Key('vault_chip_all')));
        await tester.tap(find.byKey(const Key('vault_chip_all')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('vault_offline_only_switch')),
        );
        await tester.tap(find.byKey(const Key('vault_offline_only_switch')));
        await tester.pumpAndSettle();
        expect(provider.offlineOnlyMode, isTrue);
        expect(find.text('SAVED'), findsOneWidget);
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
        await tester.pumpAndSettle();
        expect(find.text('OFFLINE ONLY'), findsOneWidget);

        // Verify SHA-256 footer reports 2 local files intact.
        await tester.scrollUntilVisible(
          find.byKey(const Key('vault_integrity_footer')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text('SHA-256 VERIFIED • 2 LOCAL FILES INTACT'),
          findsOneWidget,
        );

        // Open Manage storage sheet -> Clear Offline Vault with confirmation.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 700));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('storage_manage_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('vault_sheet_clear_all')));
        await tester.pumpAndSettle();
        expect(find.text('Clear Offline Vault?'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('vault_confirm_clear_all_button')),
        );
        await tester.pumpAndSettle();

        expect(provider.completedCount, 0);
        expect(find.text('0 B Used'), findsOneWidget);
      },
    );
  });
}
