import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:cadence_ai/core/services/permission_service.dart';
import 'package:cadence_ai/features/music_player/models/playback_state_model.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/cadence_audio_handler.dart';
import 'package:cadence_ai/features/music_player/services/media_artwork_cache_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_session_storage_service.dart';
import 'package:cadence_ai/features/settings/providers/permissions_provider.dart';
import 'package:cadence_ai/features/settings/screens/permissions_governance_screen.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Valid minimal 1x1 PNG bytes for deterministic artwork tests.
final Uint8List _validPngBytes = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _Stage5FakePermissionGateway extends PermissionPlatformGateway {
  _Stage5FakePermissionGateway({
    required this.statuses,
    required this.availability,
  });

  Map<AppPermissionType, AppPermissionStatus> statuses;
  NotificationAvailabilityInfo availability;
  int checkAvailabilityCalls = 0;
  int requestPermissionCalls = 0;
  final List<String?> openedChannelIds = <String?>[];
  final List<AppPermissionType?> openedPermissions = <AppPermissionType?>[];

  @override
  Future<AppPermissionStatus> checkStatus(AppPermissionType permission) async {
    return statuses[permission] ?? AppPermissionStatus.unavailable;
  }

  @override
  Future<AppPermissionStatus> requestPermission(
    AppPermissionType permission,
  ) async {
    requestPermissionCalls++;
    return statuses[permission] ?? AppPermissionStatus.denied;
  }

  @override
  Future<bool> openAppSettings({AppPermissionType? permission}) async {
    openedPermissions.add(permission);
    openedChannelIds.add(null);
    return true;
  }

  @override
  Future<bool> openNotificationChannelSettings({
    required String channelId,
  }) async {
    openedPermissions.add(AppPermissionType.notifications);
    openedChannelIds.add(channelId);
    return true;
  }

  @override
  Future<NotificationAvailabilityInfo> checkNotificationAvailability({
    String channelId = NotificationAvailabilityInfo.defaultMediaChannelId,
  }) async {
    checkAvailabilityCalls++;
    return availability;
  }
}

class _FakePlayerRepository extends PlayerRepository {
  int startCalls = 0;
  int pauseCalls = 0;
  int resumeCalls = 0;
  int stopCalls = 0;
  Duration? lastSeek;
  TrackModel? lastStartedTrack;

  @override
  Future<Duration?> startPlayback(
    TrackModel track, {
    String? accessToken,
    String? audioQuality,
    double volume = 1.0,
    PlayerRepeatMode repeatMode = PlayerRepeatMode.off,
  }) async {
    startCalls++;
    lastStartedTrack = track;
    return track.duration;
  }

  @override
  Future<void> pausePlayback() async {
    pauseCalls++;
  }

  @override
  Future<void> resumePlayback() async {
    resumeCalls++;
  }

  @override
  Future<void> seekTo(Duration position) async {
    lastSeek = position;
  }

  @override
  Future<void> stopPlayback() async {
    stopCalls++;
  }

  @override
  Future<void> setRepeatMode(PlayerRepeatMode mode) async {}

  @override
  Future<void> setVolume(double volume) async {}
}

class _ThrowingMediaBridge implements BackgroundMediaBridge {
  int syncItemAttempts = 0;
  int syncStateAttempts = 0;

  @override
  void bindCallbacks(MediaTransportCallbacks callbacks) {}

  @override
  void unbindCallbacks() {}

  @override
  void syncMediaItem({
    required TrackModel? track,
    required List<TrackModel> queueTracks,
    Uri? artUri,
    Duration? durationOverride,
  }) {
    syncItemAttempts++;
    throw PlatformException(
      code: 'NOTIFICATION_FAILED',
      message: 'Simulated OS notification channel failure',
    );
  }

  @override
  void syncPlaybackState({
    required PlaybackStateModel state,
    required bool hasNext,
    required bool hasPrevious,
    int? queueIndex,
  }) {
    syncStateAttempts++;
    throw PlatformException(
      code: 'NOTIFICATION_STATE_FAILED',
      message: 'Simulated MediaSession state update failure',
    );
  }

  @override
  void clearSession() {}
}

TrackModel _localTrack({
  required String id,
  required String title,
  String artist = 'Local Artist',
  String? album = 'Local Album',
  String? artworkUrl,
  String audioPath = '/storage/emulated/0/Music/song.mp3',
}) {
  return TrackModel(
    id: id,
    title: title,
    artistId: 'artist_$id',
    artistName: artist,
    albumTitle: album,
    audioUrl: audioPath,
    artworkUrl: artworkUrl,
    durationSeconds: 210,
    sourceType: AudioSourceType.local,
  );
}

TrackModel _jamendoTrack({
  required String id,
  required String title,
  String artist = 'Jamendo Artist',
  String? album = 'Jamendo Album',
  String? artworkUrl,
}) {
  return TrackModel(
    id: id,
    title: title,
    artistId: 'artist_$id',
    artistName: artist,
    albumTitle: album,
    audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=12345&format=mp32',
    artworkUrl: artworkUrl,
    durationSeconds: 185,
    sourceType: AudioSourceType.jamendo,
    sourceTrackId: '12345',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 4 Stage 5 — Permission & Channel Availability Tests (1–7)', () {
    const channel = MethodChannelPermissionGateway.defaultChannel;

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('1. Android 13+ notification permission granted reports available', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'checkNotificationAvailability') {
              return <String, Object?>{
                'status': 'available',
                'runtimePermission': 'granted',
                'appNotificationsEnabled': true,
                'mediaChannelEnabled': true,
                'channelId': CadenceAudioHandler.notificationChannelId,
              };
            }
            return 'granted';
          });

      final provider = PermissionsProvider();
      addTearDown(provider.dispose);
      await provider.refreshAll();

      expect(provider.areMediaNotificationsAvailable, isTrue);
      expect(
        provider.notificationAvailability.status,
        NotificationAvailabilityStatus.available,
      );
      expect(
        provider.statusFor(AppPermissionType.notifications),
        AppPermissionStatus.granted,
      );
    });

    test('2. Notification runtime permission denied reports permissionDenied', () async {
      final gateway = _Stage5FakePermissionGateway(
        statuses: <AppPermissionType, AppPermissionStatus>{
          AppPermissionType.notifications: AppPermissionStatus.denied,
          AppPermissionType.microphone: AppPermissionStatus.notDetermined,
          AppPermissionType.storage: AppPermissionStatus.granted,
        },
        availability: const NotificationAvailabilityInfo(
          status: NotificationAvailabilityStatus.permissionDenied,
          runtimePermissionStatus: AppPermissionStatus.denied,
          appNotificationsEnabled: false,
          mediaChannelEnabled: true,
        ),
      );

      final provider = PermissionsProvider(
        service: PermissionService(gateway: gateway),
      );
      addTearDown(provider.dispose);
      await provider.refreshAll();

      expect(provider.areMediaNotificationsAvailable, isFalse);
      expect(
        provider.notificationAvailability.status,
        NotificationAvailabilityStatus.permissionDenied,
      );
      expect(
        provider.statusFor(AppPermissionType.notifications),
        AppPermissionStatus.denied,
      );
    });

    test(
      '3. App-level notifications disabled does not report notifications as granted',
      () async {
        final gateway = _Stage5FakePermissionGateway(
          statuses: <AppPermissionType, AppPermissionStatus>{
            AppPermissionType.notifications: AppPermissionStatus.granted,
            AppPermissionType.microphone: AppPermissionStatus.notDetermined,
            AppPermissionType.storage: AppPermissionStatus.granted,
          },
          availability: const NotificationAvailabilityInfo(
            status: NotificationAvailabilityStatus.appNotificationsDisabled,
            runtimePermissionStatus: AppPermissionStatus.granted,
            appNotificationsEnabled: false,
            mediaChannelEnabled: true,
          ),
        );

        final provider = PermissionsProvider(
          service: PermissionService(gateway: gateway),
        );
        addTearDown(provider.dispose);
        await provider.refreshAll();

        expect(provider.areMediaNotificationsAvailable, isFalse);
        expect(
          provider.notificationAvailability.status,
          NotificationAvailabilityStatus.appNotificationsDisabled,
        );
        expect(
          provider.statusFor(AppPermissionType.notifications),
          AppPermissionStatus.permanentlyDenied,
        );
      },
    );

    test(
      '4. Media notification channel disabled is detected and targets channel settings',
      () async {
        final gateway = _Stage5FakePermissionGateway(
          statuses: <AppPermissionType, AppPermissionStatus>{
            AppPermissionType.notifications: AppPermissionStatus.granted,
            AppPermissionType.microphone: AppPermissionStatus.notDetermined,
            AppPermissionType.storage: AppPermissionStatus.granted,
          },
          availability: const NotificationAvailabilityInfo(
            status: NotificationAvailabilityStatus.mediaChannelDisabled,
            runtimePermissionStatus: AppPermissionStatus.granted,
            appNotificationsEnabled: true,
            mediaChannelEnabled: false,
            channelId: CadenceAudioHandler.notificationChannelId,
          ),
        );

        final provider = PermissionsProvider(
          service: PermissionService(gateway: gateway),
        );
        addTearDown(provider.dispose);
        await provider.refreshAll();

        expect(provider.areMediaNotificationsAvailable, isFalse);
        expect(
          provider.notificationAvailability.status,
          NotificationAvailabilityStatus.mediaChannelDisabled,
        );
        expect(
          provider.statusFor(AppPermissionType.notifications),
          AppPermissionStatus.permanentlyDenied,
        );

        await provider.openSystemSettings(
          permission: AppPermissionType.notifications,
        );
        expect(
          gateway.openedChannelIds.last,
          CadenceAudioHandler.notificationChannelId,
        );
      },
    );

    test('5. Older Android version handles notRequired runtime permission cleanly', () async {
      final gateway = _Stage5FakePermissionGateway(
        statuses: <AppPermissionType, AppPermissionStatus>{
          AppPermissionType.notifications: AppPermissionStatus.notRequired,
          AppPermissionType.microphone: AppPermissionStatus.notDetermined,
          AppPermissionType.storage: AppPermissionStatus.granted,
        },
        availability: const NotificationAvailabilityInfo(
          status: NotificationAvailabilityStatus.available,
          runtimePermissionStatus: AppPermissionStatus.notRequired,
          appNotificationsEnabled: true,
          mediaChannelEnabled: true,
        ),
      );

      final provider = PermissionsProvider(
        service: PermissionService(gateway: gateway),
      );
      addTearDown(provider.dispose);
      await provider.refreshAll();

      expect(provider.areMediaNotificationsAvailable, isTrue);
      expect(
        provider.notificationAvailability.runtimePermissionStatus,
        AppPermissionStatus.notRequired,
      );
    });

    testWidgets(
      '6 & 7. App resume refreshes notification status without triggering repeated permission prompt',
      (tester) async {
        final gateway = _Stage5FakePermissionGateway(
          statuses: <AppPermissionType, AppPermissionStatus>{
            AppPermissionType.notifications:
                AppPermissionStatus.permanentlyDenied,
            AppPermissionType.microphone: AppPermissionStatus.notDetermined,
            AppPermissionType.storage: AppPermissionStatus.granted,
          },
          availability: const NotificationAvailabilityInfo(
            status: NotificationAvailabilityStatus.mediaChannelDisabled,
            runtimePermissionStatus: AppPermissionStatus.granted,
            appNotificationsEnabled: true,
            mediaChannelEnabled: false,
          ),
        );

        final provider = PermissionsProvider(
          service: PermissionService(gateway: gateway),
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: PermissionsGovernanceScreen(
              permissionsProvider: provider,
              platformOverride: TargetPlatform.android,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Cadence AI Playback notification channel is disabled'),
          findsOneWidget,
        );

        // User enables channel in Android Settings and returns to Cadence AI.
        gateway.statuses[AppPermissionType.notifications] =
            AppPermissionStatus.granted;
        gateway.availability = const NotificationAvailabilityInfo(
          status: NotificationAvailabilityStatus.available,
          runtimePermissionStatus: AppPermissionStatus.granted,
          appNotificationsEnabled: true,
          mediaChannelEnabled: true,
        );

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(provider.areMediaNotificationsAvailable, isTrue);
        expect(
          provider.statusFor(AppPermissionType.notifications),
          AppPermissionStatus.granted,
        );
        // Critical: returning from Settings must never auto-prompt.
        expect(gateway.requestPermissionCalls, 0);
      },
    );
  });

  group('Phase 4 Stage 5 — Media Notification & Controls Tests (8–16)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cadence_stage5_art_');
    });

    tearDown(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (await tempDir.exists()) {
        try {
          await tempDir.delete(recursive: true);
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      }
    });

    test(
      '8, 9, 10, 11, 12. Metadata, album, valid artwork, missing/corrupt fallback artwork, and track transition sync',
      () async {
        final validArtFile = File('${tempDir.path}${Platform.pathSeparator}cover.png');
        await validArtFile.writeAsBytes(_validPngBytes, flush: true);

        final corruptArtFile = File('${tempDir.path}${Platform.pathSeparator}corrupt.png');
        await corruptArtFile.writeAsBytes(<int>[1, 2, 3, 4, 5], flush: true);

        final artCache = MediaArtworkCacheService(
          cacheDirectory: tempDir,
          fallbackAssetLoader: () async => _validPngBytes,
        );
        final handler = CadenceAudioHandler();
        final repo = _FakePlayerRepository();
        final queueProvider = QueueProvider();
        final sessionStorage = PlaybackSessionStorageService(
          storageFilePath: '${tempDir.path}${Platform.pathSeparator}session.json',
        );

        final player = PlayerProvider(
          repository: repo,
          queueProvider: queueProvider,
          mediaBridge: handler,
          artworkCacheService: artCache,
          sessionStorage: sessionStorage,
        );
        addTearDown(() {
          player.dispose();
          queueProvider.dispose();
        });

        final trackWithArt = _localTrack(
          id: 'local_1',
          title: 'Starlight Drive',
          artist: 'Nova Pulse',
          album: 'Midnight Echoes',
          artworkUrl: validArtFile.path,
        );
        final trackMissingArt = _localTrack(
          id: 'local_2',
          title: 'Silent Drift',
          artist: 'Echo Wave',
          album: null,
          artworkUrl: null,
        );
        final trackCorruptArt = _localTrack(
          id: 'local_3',
          title: 'Broken Cover Song',
          artist: 'Corrupt Artist',
          album: 'Fallback Album',
          artworkUrl: corruptArtFile.path,
        );
        final onlineTrack = _jamendoTrack(
          id: 'jamendo_99',
          title: 'Electric Horizon',
          artist: 'Synth Runner',
          album: 'Neon Roads',
          artworkUrl: 'https://usercontent.jamendo.com?type=album&id=99&width=300',
        );

        await player.playTrack(
          trackWithArt,
          queue: <TrackModel>[
            trackWithArt,
            trackMissingArt,
            trackCorruptArt,
            onlineTrack,
          ],
          queueIndex: 0,
        );
        await Future<void>.delayed(const Duration(milliseconds: 30));

        expect(handler.mediaItem.value?.title, 'Starlight Drive');
        expect(handler.mediaItem.value?.artist, 'Nova Pulse');
        expect(handler.mediaItem.value?.album, 'Midnight Echoes');
        expect(handler.mediaItem.value?.artUri, validArtFile.uri);

        // Track with missing artwork receives Cadence AI fallback cover.
        await player.skipToNext();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(handler.mediaItem.value?.title, 'Silent Drift');
        expect(handler.mediaItem.value?.artist, 'Echo Wave');
        expect(handler.mediaItem.value?.album, 'Local Music');
        expect(handler.mediaItem.value?.artUri?.path, endsWith('cadence_fallback_art.png'));

        // Track with corrupt local artwork falls back cleanly to Cadence AI cover.
        await player.skipToNext();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(handler.mediaItem.value?.title, 'Broken Cover Song');
        expect(handler.mediaItem.value?.artUri?.path, endsWith('cadence_fallback_art.png'));

        // Transition to online Jamendo track updates metadata without stale local values.
        await player.skipToNext();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(handler.mediaItem.value?.title, 'Electric Horizon');
        expect(handler.mediaItem.value?.artist, 'Synth Runner');
        expect(handler.mediaItem.value?.album, 'Neon Roads');
        expect(
          handler.mediaItem.value?.artUri.toString(),
          'https://usercontent.jamendo.com?type=album&id=99&width=300',
        );
      },
    );

    test(
      '13, 14, 15, 16. Play/Pause, Previous/Next, Pause state, and Resume state via CadenceAudioHandler',
      () async {
        final handler = CadenceAudioHandler();
        final repo = _FakePlayerRepository();
        final queueProvider = QueueProvider();
        final sessionStorage = PlaybackSessionStorageService(
          storageFilePath: '${tempDir.path}${Platform.pathSeparator}session2.json',
        );

        final player = PlayerProvider(
          repository: repo,
          queueProvider: queueProvider,
          mediaBridge: handler,
          artworkCacheService: MediaArtworkCacheService(
            cacheDirectory: tempDir,
            fallbackAssetLoader: () async => _validPngBytes,
          ),
          sessionStorage: sessionStorage,
        );
        addTearDown(() {
          player.dispose();
          queueProvider.dispose();
        });

        final t1 = _localTrack(id: 't1', title: 'Track One');
        final t2 = _localTrack(id: 't2', title: 'Track Two');
        await player.playTrack(t1, queue: <TrackModel>[t1, t2], queueIndex: 0);

        expect(handler.playbackState.value.playing, isTrue);
        expect(handler.playbackState.value.controls, contains(MediaControl.pause));
        expect(handler.playbackState.value.controls, contains(MediaControl.skipToNext));
        expect(handler.playbackState.value.controls, contains(MediaControl.skipToPrevious));

        // Pause from notification/lock screen.
        await handler.pause();
        expect(player.state.status, PlaybackStatus.paused);
        expect(handler.playbackState.value.playing, isFalse);
        expect(handler.playbackState.value.controls, contains(MediaControl.play));

        // Resume from notification/lock screen.
        await handler.play();
        expect(player.state.status, PlaybackStatus.playing);
        expect(handler.playbackState.value.playing, isTrue);
        expect(handler.playbackState.value.controls, contains(MediaControl.pause));

        // Next & Previous from notification/lock screen.
        await handler.skipToNext();
        expect(player.state.currentTrack?.id, 't2');
        expect(handler.mediaItem.value?.title, 'Track Two');

        await handler.skipToPrevious();
        expect(player.state.currentTrack?.id, 't1');
        expect(handler.mediaItem.value?.title, 'Track One');
      },
    );
  });

  group('Phase 4 Stage 5 — Lifecycle, Persistence & Resilience Tests (17–23)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cadence_stage5_life_');
    });

    tearDown(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (await tempDir.exists()) {
        try {
          await tempDir.delete(recursive: true);
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      }
    });

    test(
      '17 & 18. Background/resume and Settings return do not restart playback or reset queue; pre-settings flush persists session',
      () async {
        final sessionFile = File('${tempDir.path}${Platform.pathSeparator}session.json');
        final storage = PlaybackSessionStorageService(
          storageFilePath: sessionFile.path,
        );
        final handler = CadenceAudioHandler();
        final repo = _FakePlayerRepository();
        final queueProvider = QueueProvider();

        final player = PlayerProvider(
          repository: repo,
          queueProvider: queueProvider,
          mediaBridge: handler,
          artworkCacheService: MediaArtworkCacheService(
            cacheDirectory: tempDir,
            fallbackAssetLoader: () async => _validPngBytes,
          ),
          sessionStorage: storage,
        );
        addTearDown(() {
          player.dispose();
          queueProvider.dispose();
        });

        final t1 = _localTrack(id: 'q1', title: 'First Song');
        final t2 = _localTrack(id: 'q2', title: 'Second Song');
        await player.playTrack(t1, queue: <TrackModel>[t1, t2], queueIndex: 0);
        await player.seek(const Duration(seconds: 42));
        final startsBeforeSettings = repo.startCalls;

        final gateway = _Stage5FakePermissionGateway(
          statuses: <AppPermissionType, AppPermissionStatus>{
            AppPermissionType.notifications: AppPermissionStatus.permanentlyDenied,
          },
          availability: const NotificationAvailabilityInfo(
            status: NotificationAvailabilityStatus.appNotificationsDisabled,
            runtimePermissionStatus: AppPermissionStatus.granted,
            appNotificationsEnabled: false,
            mediaChannelEnabled: true,
          ),
        );
        final permissionsProvider = PermissionsProvider(
          service: PermissionService(gateway: gateway),
        );
        addTearDown(permissionsProvider.dispose);

        // Opening OS Settings flushes playback session first.
        await permissionsProvider.openSystemSettings(
          permission: AppPermissionType.notifications,
          beforeOpen: player.persistSessionNow,
        );

        final saved = await storage.loadSession();
        expect(saved, isNotNull);
        expect(saved!.currentTrackId, 'q1');
        expect(saved.queue.map((t) => t.id).toList(), <String>['q1', 'q2']);
        expect(saved.positionMs, 42000);

        // Simulate app resume after returning from Android Settings.
        player.setVisualizerForeground(false);
        player.setVisualizerForeground(true);
        player.syncMediaSessionNow(refreshArtworkIfMissing: true);

        expect(repo.startCalls, startsBeforeSettings);
        expect(queueProvider.queue.map((t) => t.id).toList(), <String>['q1', 'q2']);
        expect(player.state.currentTrack?.id, 'q1');
      },
    );

    test(
      '19 & 20. Singleton MediaSession initialization and single AudioService manifest declaration',
      () async {
        // Concurrent init calls in test environment return null cleanly without creating duplicates.
        final results = await Future.wait<CadenceAudioHandler?>(<Future<CadenceAudioHandler?>>[
          CadenceAudioHandler.init(),
          CadenceAudioHandler.init(),
        ]);
        expect(results.every((h) => h == null), isTrue);

        // Verify AndroidManifest.xml declares exactly one AudioService with mediaPlayback.
        final manifestFile = File('android/app/src/main/AndroidManifest.xml');
        expect(await manifestFile.exists(), isTrue);
        final manifest = await manifestFile.readAsString();
        final audioServiceMatches = RegExp(
          r'com\.ryanheise\.audioservice\.AudioService',
        ).allMatches(manifest);
        expect(audioServiceMatches.length, 1);
        expect(
          manifest.contains('android:foregroundServiceType="mediaPlayback"'),
          isTrue,
        );
        expect(
          manifest.contains('android.permission.POST_NOTIFICATIONS'),
          isTrue,
        );

        // Verify Android resource shrinker keep rules preserve notification icons in release builds.
        final keepFile = File('android/app/src/main/res/raw/keep.xml');
        expect(await keepFile.exists(), isTrue);
        final keepXml = await keepFile.readAsString();
        expect(keepXml.contains('@drawable/ic_stat_cadence'), isTrue);
        expect(keepXml.contains('@drawable/audio_service_*'), isTrue);
      },
    );

    test(
      '21 & 22. Session persistence works when notification permission is denied and restores existing format',
      () async {
        final audioFile = File('${tempDir.path}${Platform.pathSeparator}track.mp3');
        await audioFile.writeAsBytes(<int>[0x49, 0x44, 0x33, 0x03, 0x00], flush: true);

        final sessionFile = File('${tempDir.path}${Platform.pathSeparator}denied_session.json');
        final storage = PlaybackSessionStorageService(
          storageFilePath: sessionFile.path,
        );

        final repo1 = _FakePlayerRepository();
        final queue1 = QueueProvider();
        final player1 = PlayerProvider(
          repository: repo1,
          queueProvider: queue1,
          sessionStorage: storage,
          ensureNotificationPermission: () async {
            // Simulate denied permission — must not block persistence or playback.
          },
        );
        addTearDown(() {
          player1.dispose();
          queue1.dispose();
        });

        final track = _localTrack(
          id: 'persisted_1',
          title: 'Persisted Track',
          audioPath: audioFile.path,
        );
        await player1.playTrack(track, queue: <TrackModel>[track], queueIndex: 0);
        await player1.seek(const Duration(seconds: 75));
        await player1.persistSessionNow();

        // Simulate cold restart after Android killed process during Settings change.
        final repo2 = _FakePlayerRepository();
        final queue2 = QueueProvider();
        final player2 = PlayerProvider(
          repository: repo2,
          queueProvider: queue2,
          sessionStorage: storage,
          verifyLocalTrackAccessible: (_) async => true,
        );
        addTearDown(() {
          player2.dispose();
          queue2.dispose();
        });

        final restored = await player2.restorePersistedSession();
        expect(restored, isTrue);
        expect(player2.state.currentTrack?.id, 'persisted_1');
        expect(player2.state.position, const Duration(seconds: 75));
        expect(player2.wasPlayingBeforeRestore, isTrue);
        expect(queue2.queue.length, 1);
      },
    );

    test('23. Notification update failures do not interrupt audio playback', () async {
      final throwingBridge = _ThrowingMediaBridge();
      final repo = _FakePlayerRepository();
      final queueProvider = QueueProvider();
      final storage = PlaybackSessionStorageService(
        storageFilePath: '${tempDir.path}${Platform.pathSeparator}resilient.json',
      );

      final player = PlayerProvider(
        repository: repo,
        queueProvider: queueProvider,
        mediaBridge: throwingBridge,
        sessionStorage: storage,
      );
      addTearDown(() {
        player.dispose();
        queueProvider.dispose();
      });

      final track = _localTrack(id: 'resilient_1', title: 'Unstoppable Audio');
      await player.playTrack(track, queue: <TrackModel>[track], queueIndex: 0);

      expect(throwingBridge.syncItemAttempts, greaterThan(0));
      expect(throwingBridge.syncStateAttempts, greaterThan(0));
      expect(player.state.status, PlaybackStatus.playing);
      expect(player.state.currentTrack?.id, 'resilient_1');

      await player.pause();
      expect(player.state.status, PlaybackStatus.paused);

      await player.resume();
      expect(player.state.status, PlaybackStatus.playing);
    });
  });
}
