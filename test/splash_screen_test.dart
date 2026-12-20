import 'package:cadence_ai/core/constants/app_constants.dart';
import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/authentication/models/user_model.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/authentication/services/auth_session_api_service.dart';
import 'package:cadence_ai/features/splash/models/splash_state.dart';
import 'package:cadence_ai/features/splash/providers/splash_provider.dart';
import 'package:cadence_ai/features/splash/repositories/splash_repository.dart';
import 'package:cadence_ai/features/splash/screens/splash_screen.dart';
import 'package:cadence_ai/features/splash/widgets/splash_ambient_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubSplashRepository extends SplashRepository {
  _StubSplashRepository(this._snapshot);

  final BackendHealthSnapshot _snapshot;

  @override
  Future<BackendHealthSnapshot> checkBackendAvailability() async => _snapshot;
}

class _StubAuthSessionApiService extends AuthSessionApiService {
  _StubAuthSessionApiService({this.user, this.error});

  final UserModel? user;
  final Object? error;
  int callCount = 0;

  @override
  Future<UserModel?> fetchCurrentSession(String accessToken) async {
    callCount++;
    if (error != null) throw error!;
    return user;
  }
}

Widget _buildSplashHarness({
  required AuthProvider authProvider,
  SplashProvider? splashProvider,
}) {
  return ChangeNotifierProvider<AuthProvider>.value(
    value: authProvider,
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      initialRoute: RouteNames.splash,
      onGenerateRoute: (settings) {
        final Widget page = switch (settings.name) {
          RouteNames.splash => SplashScreen(splashProvider: splashProvider),
          RouteNames.home => const Scaffold(body: Text('HOME PAGE')),
          RouteNames.welcome => const Scaffold(body: Text('WELCOME PAGE')),
          _ => const Scaffold(body: Text('OTHER PAGE')),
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
  group('SplashScreen visual composition & telemetry', () {
    testWidgets(
      'renders telemetry pills, brand identity, spatial badge, and version',
      (tester) async {
        final authProvider = AuthProvider();
        addTearDown(authProvider.dispose);
        final splashProvider = SplashProvider(
          authProvider: authProvider,
          repository: _StubSplashRepository(
            const BackendHealthSnapshot(isReachable: true, status: 'ok'),
          ),
        );
        addTearDown(splashProvider.dispose);

        await tester.pumpWidget(
          _buildSplashHarness(
            authProvider: authProvider,
            splashProvider: splashProvider,
          ),
        );
        await tester.pump();

        expect(find.text('ACOUSTIC CORE'), findsOneWidget);
        expect(find.text('96kHz / 32-bit'), findsOneWidget);
        expect(find.text(AppConstants.appName), findsOneWidget);
        expect(find.text(AppConstants.appTagline), findsOneWidget);
        expect(find.text('SPATIAL TUNED'), findsOneWidget);
        expect(find.text('v${AppConstants.appVersion}'), findsOneWidget);
        expect(
          find.text('Initializing Neural Synthesis Engine...'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'routes to Welcome even when backend health check reports offline',
      (tester) async {
        final authProvider = AuthProvider();
        addTearDown(authProvider.dispose);
        final splashProvider = SplashProvider(
          authProvider: authProvider,
          repository: _StubSplashRepository(
            const BackendHealthSnapshot(
              isReachable: false,
              errorMessage: 'Offline',
            ),
          ),
        );
        addTearDown(splashProvider.dispose);

        await tester.pumpWidget(
          _buildSplashHarness(
            authProvider: authProvider,
            splashProvider: splashProvider,
          ),
        );
        await tester.pump();
        await tester.pump(AppConstants.splashDelay);
        await tester.pumpAndSettle();

        expect(find.text('WELCOME PAGE'), findsOneWidget);
      },
    );

    testWidgets(
      'SplashAmbientBackground handles zero-size constraints without throwing',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: SizedBox.shrink(child: SplashAmbientBackground()),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(tester.takeException(), isNull);
      },
    );
  });

  group('AuthRepository session restoration integration', () {
    test('skips backend API call when no local session token exists', () async {
      final sessionApi = _StubAuthSessionApiService();
      final repo = AuthRepository(
        sessionApiService: sessionApi,
        readAccessToken: () async => null,
      );

      final user = await repo.restoreSession();
      expect(user, isNull);
      expect(sessionApi.callCount, 0);
    });

    test('restores authenticated user when backend validates token', () async {
      const expectedUser = UserModel(
        id: 'usr_123',
        email: 'listener@cadence.ai',
        displayName: 'Cadence Listener',
        isEmailVerified: true,
      );
      final sessionApi = _StubAuthSessionApiService(user: expectedUser);
      final repo = AuthRepository(
        sessionApiService: sessionApi,
        readAccessToken: () async => 'valid.jwt.token',
      );

      final user = await repo.restoreSession();
      expect(sessionApi.callCount, 1);
      expect(user?.id, 'usr_123');
      expect(repo.currentUser?.email, 'listener@cadence.ai');
    });

    test(
      'clears stale token and returns null on 401 unauthorized session',
      () async {
        var cleared = false;
        final sessionApi = _StubAuthSessionApiService(
          error: const UnauthorizedNetworkException(),
        );
        final repo = AuthRepository(
          sessionApiService: sessionApi,
          readAccessToken: () async => 'expired.jwt.token',
          clearAccessToken: () async {
            cleared = true;
          },
        );

        final user = await repo.restoreSession();
        expect(user, isNull);
        expect(cleared, isTrue);
        expect(repo.currentUser, isNull);
      },
    );

    testWidgets(
      'Splash navigates to Home when AuthRepository restores a valid session',
      (tester) async {
        const restoredUser = UserModel(
          id: 'usr_99',
          email: 'vip@cadence.ai',
          displayName: 'VIP Listener',
        );
        final authRepo = AuthRepository(
          sessionApiService: _StubAuthSessionApiService(user: restoredUser),
          readAccessToken: () async => 'valid.jwt.token',
        );
        final authProvider = AuthProvider(repository: authRepo);
        addTearDown(authProvider.dispose);
        final splashProvider = SplashProvider(
          authProvider: authProvider,
          repository: _StubSplashRepository(
            const BackendHealthSnapshot(isReachable: true, status: 'ok'),
          ),
        );
        addTearDown(splashProvider.dispose);

        await tester.pumpWidget(
          _buildSplashHarness(
            authProvider: authProvider,
            splashProvider: splashProvider,
          ),
        );
        await tester.pump();
        await tester.pump(AppConstants.splashDelay);
        await tester.pumpAndSettle();

        expect(find.text('HOME PAGE'), findsOneWidget);
      },
    );
  });
}
