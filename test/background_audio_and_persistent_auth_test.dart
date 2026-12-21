import 'dart:io';

import 'package:cadence_ai/core/constants/app_constants.dart';
import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/app_router.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/authentication/models/auth_session_result.dart';
import 'package:cadence_ai/features/authentication/models/user_model.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/authentication/services/auth_api_service.dart';
import 'package:cadence_ai/features/authentication/services/auth_session_api_service.dart';
import 'package:cadence_ai/features/authentication/services/secure_auth_storage_service.dart';
import 'package:cadence_ai/features/music_player/models/playback_state_model.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/cadence_audio_handler.dart';
import 'package:cadence_ai/features/music_player/services/media_artwork_cache_service.dart';
import 'package:cadence_ai/features/splash/models/splash_state.dart';
import 'package:cadence_ai/features/splash/providers/splash_provider.dart';
import 'package:cadence_ai/features/splash/repositories/splash_repository.dart';
import 'package:cadence_ai/features/splash/screens/splash_screen.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

// ── Test Doubles ────────────────────────────────────────────────────────────

class _InMemorySecureStorageGateway implements SecureStorageGateway {
  final Map<String, String> store = <String, String>{};

  @override
  Future<String?> read(String key) async => store[key];

  @override
  Future<void> write(String key, String value) async {
    store[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    store.remove(key);
  }
}

class _FakeAuthApiService extends AuthApiService {
  AuthSessionResult? nextLoginResult;
  AuthSessionResult? nextRegisterResult;
  AuthSessionResult? nextRefreshResult;
  Object? refreshError;
  int logoutCalls = 0;
  int refreshCalls = 0;

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
    bool rememberMe = true,
  }) async {
    return nextLoginResult!;
  }

  @override
  Future<AuthSessionResult> register({
    required String displayName,
    required String email,
    required String password,
    List<String> favoriteGenres = const <String>[],
    bool acceptedTerms = true,
  }) async {
    return nextRegisterResult!;
  }

  @override
  Future<AuthSessionResult> refreshSession(String refreshToken) async {
    refreshCalls++;
    if (refreshError != null) throw refreshError!;
    return nextRefreshResult!;
  }

  @override
  Future<void> logout(String accessToken) async {
    logoutCalls++;
  }
}

class _FakeAuthSessionApiService extends AuthSessionApiService {
  UserModel? userToReturn;
  Object? errorToThrow;
  int fetchCalls = 0;

  @override
  Future<UserModel?> fetchCurrentSession(String accessToken) async {
    fetchCalls++;
    if (errorToThrow != null) throw errorToThrow!;
    return userToReturn;
  }
}

class _StubSplashRepository extends SplashRepository {
  @override
  Future<BackendHealthSnapshot> checkBackendAvailability() async =>
      const BackendHealthSnapshot(isReachable: true, status: 'ok');
}

class _RecordingMediaBridge implements BackgroundMediaBridge {
  MediaTransportCallbacks? callbacks;
  TrackModel? lastTrack;
  List<TrackModel> lastQueue = const <TrackModel>[];
  Uri? lastArtUri;
  PlaybackStateModel? lastState;
  bool lastHasNext = false;
  bool lastHasPrevious = false;
  int? lastQueueIndex;
  int syncStateCalls = 0;
  int clearCalls = 0;

  @override
  void bindCallbacks(MediaTransportCallbacks callbacks) {
    this.callbacks = callbacks;
  }

  @override
  void unbindCallbacks() {
    callbacks = null;
  }

  @override
  void syncMediaItem({
    required TrackModel? track,
    required List<TrackModel> queueTracks,
    Uri? artUri,
    Duration? durationOverride,
  }) {
    lastTrack = track;
    lastQueue = queueTracks;
    lastArtUri = artUri;
  }

  @override
  void syncPlaybackState({
    required PlaybackStateModel state,
    required bool hasNext,
    required bool hasPrevious,
    int? queueIndex,
  }) {
    syncStateCalls++;
    lastState = state;
    lastHasNext = hasNext;
    lastHasPrevious = hasPrevious;
    lastQueueIndex = queueIndex;
  }

  @override
  void clearSession() {
    clearCalls++;
    lastTrack = null;
    lastState = const PlaybackStateModel(status: PlaybackStatus.idle);
  }
}

class _FakePlayerRepository extends PlayerRepository {
  int startCalls = 0;
  int pauseCalls = 0;
  int resumeCalls = 0;
  int stopCalls = 0;
  Duration? lastSeekPosition;

  @override
  Future<Duration?> startPlayback(
    TrackModel track, {
    String? accessToken,
    String? audioQuality,
    double volume = 1.0,
    PlayerRepeatMode repeatMode = PlayerRepeatMode.off,
  }) async {
    startCalls++;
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
    lastSeekPosition = position;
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

Widget _buildSplashRouterHarness({
  required AuthProvider authProvider,
  required SplashProvider splashProvider,
}) {
  return ChangeNotifierProvider<AuthProvider>.value(
    value: authProvider,
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      initialRoute: RouteNames.splash,
      onGenerateRoute: (settings) {
        final Widget page = switch (settings.name) {
          RouteNames.splash => SplashScreen(splashProvider: splashProvider),
          RouteNames.home => const Scaffold(body: Text('DASHBOARD_HOME')),
          RouteNames.welcome => const Scaffold(body: Text('WELCOME_NEW_USER')),
          RouteNames.signIn => const Scaffold(body: Text('SIGN_IN_LOGIN')),
          RouteNames.onboarding => const Scaffold(body: Text('ONBOARDING')),
          _ => const Scaffold(body: Text('OTHER')),
        };
        return MaterialPageRoute<void>(
          builder: (_) => page,
          settings: settings,
        );
      },
    ),
  );
}

void main() {
  group('Module 1: Background MediaSession & Notification Synchronization', () {
    test(
      'syncs metadata, artwork, playback state, and bidirectional lock screen controls',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('cadence_art_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
        final artFile = File('${tempDir.path}${Platform.pathSeparator}art.jpg');
        await artFile.writeAsBytes(<int>[0xFF, 0xD8, 0xFF, 0xD9]);

        final bridge = _RecordingMediaBridge();
        final repo = _FakePlayerRepository();
        final queue = QueueProvider();
        var permissionRequested = false;

        final player = PlayerProvider(
          repository: repo,
          queueProvider: queue,
          mediaBridge: bridge,
          artworkCacheService: MediaArtworkCacheService(
            cacheDirectory: tempDir,
          ),
          ensureNotificationPermission: () async {
            permissionRequested = true;
          },
        );
        addTearDown(() {
          player.dispose();
          queue.dispose();
        });

        final track1 = TrackModel(
          id: 'trk_1',
          title: 'Midnight Frequencies',
          artistId: 'art_1',
          artistName: 'Nova Pulse',
          albumTitle: 'Nocturne',
          artworkUrl: artFile.path,
          audioUrl: 'content://media/audio/1',
          durationSeconds: 210,
          sourceType: AudioSourceType.local,
        );
        const track2 = TrackModel(
          id: 'trk_2',
          title: 'Solar Echoes',
          artistId: 'art_2',
          artistName: 'Kora Synth',
          albumTitle: 'Horizon',
          artworkUrl: null, // missing artwork handled gracefully
          audioUrl: 'https://cdn.example.com/track2.mp3',
          durationSeconds: 185,
          sourceType: AudioSourceType.online,
        );

        await player.playTrack(track1, queue: <TrackModel>[track1, track2]);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(permissionRequested, isTrue);
        expect(bridge.lastTrack?.id, 'trk_1');
        expect(bridge.lastTrack?.title, 'Midnight Frequencies');
        expect(bridge.lastTrack?.artistName, 'Nova Pulse');
        expect(bridge.lastArtUri, artFile.uri);
        expect(bridge.lastState?.status, PlaybackStatus.playing);
        expect(bridge.lastHasNext, isTrue);
        expect(bridge.lastQueueIndex, 0);

        // Lock screen / Notification Pause button -> syncs back to PlayerProvider.
        await bridge.callbacks!.onPause();
        expect(player.state.status, PlaybackStatus.paused);
        expect(bridge.lastState?.status, PlaybackStatus.paused);

        // Lock screen / Notification Play button -> resumes playback.
        await bridge.callbacks!.onPlay();
        expect(player.state.status, PlaybackStatus.playing);
        expect(bridge.lastState?.status, PlaybackStatus.playing);

        // Lock screen Seek -> syncs position to PlayerProvider & engine.
        await bridge.callbacks!.onSeek(const Duration(seconds: 45));
        expect(player.state.position, const Duration(seconds: 45));
        expect(repo.lastSeekPosition, const Duration(seconds: 45));

        // Lock screen Next -> switches track and updates notification metadata.
        await bridge.callbacks!.onSkipToNext();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(player.state.currentTrack?.id, 'trk_2');
        expect(bridge.lastTrack?.title, 'Solar Echoes');
        expect(
          bridge.lastArtUri?.path,
          endsWith('cadence_fallback_art.png'),
        ); // missing artwork resolves to Cadence AI fallback cover without crashing
        expect(bridge.lastQueueIndex, 1);

        // App minimize lifecycle sync does not pause playback.
        final callsBeforeMinimize = bridge.syncStateCalls;
        player.syncMediaSessionNow();
        expect(player.state.status, PlaybackStatus.playing);
        expect(bridge.syncStateCalls, greaterThan(callsBeforeMinimize));

        // Lock screen Previous (position < 3s) -> returns to Track 1.
        await bridge.callbacks!.onSkipToPrevious();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(player.state.currentTrack?.id, 'trk_1');

        // Sign-out clears active playback and dismisses media notification.
        await player.clearForSignOut();
        expect(player.state.currentTrack, isNull);
        expect(bridge.clearCalls, greaterThanOrEqualTo(1));
      },
    );
  });

  group('Module 2: Persistent Authentication & Smart App Navigation', () {
    const sampleUser = UserModel(
      id: 'usr_501',
      email: 'aria@cadence.ai',
      displayName: 'Aria Vance',
      isEmailVerified: true,
      onboardingCompleted: true,
    );

    testWidgets(
      'Fresh install navigates Splash -> Welcome (never directly to Dashboard)',
      (tester) async {
        final gateway = _InMemorySecureStorageGateway();
        final repo = AuthRepository(
          authApiService: _FakeAuthApiService(),
          sessionApiService: _FakeAuthSessionApiService(),
          secureStorage: SecureAuthStorageService(gateway: gateway),
        );
        final auth = AuthProvider(repository: repo);
        addTearDown(auth.dispose);
        final splash = SplashProvider(
          authProvider: auth,
          repository: _StubSplashRepository(),
        );
        addTearDown(splash.dispose);

        await tester.pumpWidget(
          _buildSplashRouterHarness(authProvider: auth, splashProvider: splash),
        );
        await tester.pump();
        await tester.pump(AppConstants.splashDelay);
        await tester.pumpAndSettle();

        expect(find.text('WELCOME_NEW_USER'), findsOneWidget);
        expect(auth.lifecycleState, AuthLifecycleState.newUser);
      },
    );

    testWidgets(
      'Register/SignIn persists encrypted session; reopening app goes Splash -> Dashboard directly',
      (tester) async {
        final gateway = _InMemorySecureStorageGateway();
        final storage = SecureAuthStorageService(gateway: gateway);
        final authApi = _FakeAuthApiService()
          ..nextLoginResult = AuthSessionResult(
            user: sampleUser,
            accessToken: 'jwt.access.valid',
            refreshToken: 'opaque.refresh.v1',
            sessionId: 'ses_501',
            expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
          );
        final sessionApi = _FakeAuthSessionApiService()
          ..userToReturn = sampleUser;

        // Launch 1: User signs in.
        final auth1 = AuthProvider(
          repository: AuthRepository(
            authApiService: authApi,
            sessionApiService: sessionApi,
            secureStorage: storage,
          ),
        );
        addTearDown(auth1.dispose);
        final ok = await auth1.signIn(
          'aria@cadence.ai',
          'StrongPass123!',
          rememberMe: true,
        );
        expect(ok, isTrue);
        expect(gateway.store.isNotEmpty, isTrue);

        // Launch 2 (simulated app restart): brand new Repository & Provider.
        final auth2 = AuthProvider(
          repository: AuthRepository(
            authApiService: authApi,
            sessionApiService: sessionApi,
            secureStorage: SecureAuthStorageService(gateway: gateway),
          ),
        );
        addTearDown(auth2.dispose);
        final splash = SplashProvider(
          authProvider: auth2,
          repository: _StubSplashRepository(),
        );
        addTearDown(splash.dispose);

        await tester.pumpWidget(
          _buildSplashRouterHarness(authProvider: auth2, splashProvider: splash),
        );
        await tester.pump();
        await tester.pump(AppConstants.splashDelay);
        await tester.pumpAndSettle();

        expect(find.text('DASHBOARD_HOME'), findsOneWidget);
        expect(auth2.isAuthenticated, isTrue);
        expect(auth2.user?.email, 'aria@cadence.ai');
      },
    );

    test(
      'Expired access token (401) silently refreshes via POST /api/v1/auth/refresh and rotates stored tokens',
      () async {
        final gateway = _InMemorySecureStorageGateway();
        final storage = SecureAuthStorageService(gateway: gateway);
        await storage.saveSession(
          PersistedAuthSession(
            accessToken: 'expired.jwt.token',
            refreshToken: 'valid.refresh.token',
            sessionId: 'ses_501',
            expiresAt: DateTime.now().toUtc().add(const Duration(days: 20)),
            user: sampleUser,
          ),
        );

        final authApi = _FakeAuthApiService()
          ..nextRefreshResult = AuthSessionResult(
            user: sampleUser,
            accessToken: 'fresh.jwt.token',
            refreshToken: 'rotated.refresh.token',
            sessionId: 'ses_501',
            expiresAt: DateTime.now().toUtc().add(const Duration(days: 20)),
          );
        final sessionApi = _FakeAuthSessionApiService()
          ..errorToThrow = const UnauthorizedNetworkException();

        final repo = AuthRepository(
          authApiService: authApi,
          sessionApiService: sessionApi,
          secureStorage: storage,
        );

        final restored = await repo.restoreSession();
        expect(restored?.id, sampleUser.id);
        expect(authApi.refreshCalls, 1);
        expect(await repo.getAccessToken(), 'fresh.jwt.token');

        final persistedAfter = await storage.readSession();
        expect(persistedAfter?.accessToken, 'fresh.jwt.token');
        expect(persistedAfter?.refreshToken, 'rotated.refresh.token');
      },
    );

    testWidgets(
      'Explicit logout clears credentials, runs cleanup hooks, and next launch opens Sign In (not Dashboard or Welcome)',
      (tester) async {
        final gateway = _InMemorySecureStorageGateway();
        final storage = SecureAuthStorageService(gateway: gateway);
        final authApi = _FakeAuthApiService()
          ..nextLoginResult = AuthSessionResult(
            user: sampleUser,
            accessToken: 'jwt.access.valid',
            refreshToken: 'opaque.refresh.v1',
            sessionId: 'ses_501',
            expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
          );
        final sessionApi = _FakeAuthSessionApiService()
          ..userToReturn = sampleUser;

        final auth1 = AuthProvider(
          repository: AuthRepository(
            authApiService: authApi,
            sessionApiService: sessionApi,
            secureStorage: storage,
          ),
        );
        addTearDown(auth1.dispose);
        var signOutHookRan = false;
        auth1.addSignOutListener(() {
          signOutHookRan = true;
        });

        await auth1.signIn('aria@cadence.ai', 'StrongPass123!');
        await auth1.signOut();

        expect(auth1.isAuthenticated, isFalse);
        expect(authApi.logoutCalls, 1);
        expect(signOutHookRan, isTrue);
        expect(await storage.readSession(), isNull);
        expect(await storage.readLifecycleState(), AuthLifecycleState.loggedOut);

        // Simulated reopen after logout -> routes directly to Sign In.
        final auth2 = AuthProvider(
          repository: AuthRepository(
            authApiService: authApi,
            sessionApiService: sessionApi,
            secureStorage: SecureAuthStorageService(gateway: gateway),
          ),
        );
        addTearDown(auth2.dispose);
        final splash = SplashProvider(
          authProvider: auth2,
          repository: _StubSplashRepository(),
        );
        addTearDown(splash.dispose);

        await tester.pumpWidget(
          _buildSplashRouterHarness(authProvider: auth2, splashProvider: splash),
        );
        await tester.pump();
        await tester.pump(AppConstants.splashDelay);
        await tester.pumpAndSettle();

        expect(find.text('SIGN_IN_LOGIN'), findsOneWidget);
        expect(auth2.isAuthenticated, isFalse);
      },
    );

    test(
      'Invalid/revoked session & refresh clears credentials and offline disconnect preserves valid cached session until revalidation',
      () async {
        final gateway = _InMemorySecureStorageGateway();
        final storage = SecureAuthStorageService(gateway: gateway);
        await storage.saveSession(
          PersistedAuthSession(
            accessToken: 'jwt.offline.valid',
            refreshToken: 'opaque.refresh.offline',
            sessionId: 'ses_offline',
            expiresAt: DateTime.now().toUtc().add(const Duration(days: 10)),
            user: sampleUser,
          ),
        );

        // Offline startup: preserves credentials & restores cached user.
        final offlineSessionApi = _FakeAuthSessionApiService()
          ..errorToThrow = const TimeoutNetworkException();
        final offlineAuthApi = _FakeAuthApiService()
          ..refreshError = const UnauthorizedNetworkException();
        final repo = AuthRepository(
          authApiService: offlineAuthApi,
          sessionApiService: offlineSessionApi,
          secureStorage: storage,
        );

        final offlineUser = await repo.restoreSession();
        expect(offlineUser?.id, sampleUser.id);
        expect(repo.isSessionPendingRevalidation, isTrue);
        expect(await storage.readSession(), isNotNull);

        // Later when network returns and backend says 401 (revoked): clears cleanly.
        offlineSessionApi.errorToThrow = const UnauthorizedNetworkException();
        final stillValid = await repo.revalidateSessionIfPending();
        expect(stillValid, isFalse);
        expect(await storage.readSession(), isNull);
        expect(repo.lifecycleState, AuthLifecycleState.loggedOut);
      },
    );

    testWidgets(
      'AppRouter protected route guard blocks unauthenticated access to Dashboard and redirects to Sign In',
      (tester) async {
        final gateway = _InMemorySecureStorageGateway();
        final auth = AuthProvider(
          repository: AuthRepository(
            authApiService: _FakeAuthApiService(),
            sessionApiService: _FakeAuthSessionApiService(),
            secureStorage: SecureAuthStorageService(gateway: gateway),
          ),
        );
        addTearDown(auth.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              initialRoute: RouteNames.home,
              onGenerateRoute: AppRouter.onGenerateRoute,
            ),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('Welcome back'), findsOneWidget);
      },
    );
  });
}
