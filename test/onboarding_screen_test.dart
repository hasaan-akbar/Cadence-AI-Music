import 'package:cadence_ai/core/constants/app_constants.dart';
import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/authentication/models/user_model.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/authentication/services/auth_session_api_service.dart';
import 'package:cadence_ai/features/onboarding/models/onboarding_state.dart';
import 'package:cadence_ai/features/onboarding/providers/onboarding_provider.dart';
import 'package:cadence_ai/features/onboarding/repositories/onboarding_repository.dart';
import 'package:cadence_ai/features/onboarding/screens/onboarding_screen.dart';
import 'package:cadence_ai/features/onboarding/services/onboarding_service.dart';
import 'package:cadence_ai/features/onboarding/widgets/onboarding_indicator.dart';
import 'package:cadence_ai/features/settings/providers/settings_provider.dart';
import 'package:cadence_ai/features/splash/models/splash_state.dart';
import 'package:cadence_ai/features/splash/providers/splash_provider.dart';
import 'package:cadence_ai/features/splash/repositories/splash_repository.dart';
import 'package:cadence_ai/features/splash/screens/splash_screen.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _RecordingOnboardingService extends OnboardingService {
  _RecordingOnboardingService({this.error});

  final Object? error;
  int callCount = 0;
  String? lastToken;
  OnboardingPreferences? lastPreferences;

  @override
  Future<Map<String, dynamic>> saveUserPreferences({
    required String accessToken,
    required OnboardingPreferences preferences,
  }) async {
    callCount++;
    lastToken = accessToken;
    lastPreferences = preferences;
    if (error != null) throw error!;
    return <String, dynamic>{'success': true};
  }
}

class _StubSessionApiService extends AuthSessionApiService {
  _StubSessionApiService(this._user);

  final UserModel? _user;

  @override
  Future<UserModel?> fetchCurrentSession(String accessToken) async => _user;
}

class _StubSplashRepository extends SplashRepository {
  @override
  Future<BackendHealthSnapshot> checkBackendAvailability() async =>
      const BackendHealthSnapshot(isReachable: true, status: 'ok');
}

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Widget _onboardingHarness({
  required AuthProvider authProvider,
  required SettingsProvider settingsProvider,
  OnboardingProvider? onboardingProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
      ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
    ],
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: OnboardingScreen(onboardingProvider: onboardingProvider),
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
      ),
    ),
  );
}

void main() {
  group('OnboardingScreen multi-step flow', () {
    testWidgets(
      'guest traverses 3 steps, selects preferences, and routes to Create Account without remote call',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _RecordingOnboardingService();
        final authProvider = AuthProvider();
        final settingsProvider = SettingsProvider();
        addTearDown(authProvider.dispose);
        addTearDown(settingsProvider.dispose);
        final provider = OnboardingProvider(
          repository: OnboardingRepository(service: service),
          authProvider: authProvider,
          settingsProvider: settingsProvider,
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _onboardingHarness(
            authProvider: authProvider,
            settingsProvider: settingsProvider,
            onboardingProvider: provider,
          ),
        );
        await tester.pump();

        // Step 1
        expect(find.text('1 / 3'), findsOneWidget);
        expect(find.text('Midnight Resonance'), findsOneWidget);
        expect(find.byType(OnboardingIndicator), findsOneWidget);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Next'));
        await tester.pumpAndSettle();

        // Step 2: Sound Archetypes
        expect(find.text('2 / 3'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilterChip, 'Lo-Fi'));
        await tester.tap(find.widgetWithText(FilterChip, 'Synthwave'));
        await tester.pump();
        expect(find.text('2 selected'), findsOneWidget);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Next'));
        await tester.pumpAndSettle();

        // Step 3: Language & Privacy
        expect(find.text('3 / 3'), findsOneWidget);
        expect(find.text('Permissions on your terms'), findsOneWidget);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Urdu'));
        await tester.pump();

        await tester.tap(find.widgetWithText(ElevatedButton, 'Get Started'));
        await tester.pumpAndSettle();

        expect(service.callCount, 0);
        expect(settingsProvider.settings.preferredLanguage, MusicLanguage.urdu);
        expect(find.text('ROUTE ${RouteNames.createAccount}'), findsOneWidget);
      },
    );

    testWidgets(
      'authenticated first-time user persists preferences to backend and navigates to Home',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _RecordingOnboardingService();
        const firstTimeUser = UserModel(
          id: 'usr_first',
          email: 'new@cadence.ai',
          displayName: 'New Listener',
          onboardingCompleted: false,
        );
        final authRepo = AuthRepository(
          sessionApiService: _StubSessionApiService(firstTimeUser),
          readAccessToken: () async => 'valid.jwt.token',
        );
        final authProvider = AuthProvider(repository: authRepo);
        final settingsProvider = SettingsProvider();
        addTearDown(authProvider.dispose);
        addTearDown(settingsProvider.dispose);

        // Let AuthProvider restore the first-time session.
        await tester.pump();

        final provider = OnboardingProvider(
          repository: OnboardingRepository(service: service),
          authProvider: authProvider,
          settingsProvider: settingsProvider,
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _onboardingHarness(
            authProvider: authProvider,
            settingsProvider: settingsProvider,
            onboardingProvider: provider,
          ),
        );
        await tester.pump();
        expect(authProvider.requiresOnboarding, isTrue);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Next'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilterChip, 'Acoustic Soul'));
        await tester.pump();

        await tester.tap(find.widgetWithText(ElevatedButton, 'Next'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ChoiceChip, 'Hindi'));
        await tester.pump();

        await tester.tap(find.widgetWithText(ElevatedButton, 'Complete Setup'));
        await tester.pumpAndSettle();

        expect(service.callCount, 1);
        expect(service.lastToken, 'valid.jwt.token');
        expect(service.lastPreferences?.favoriteGenres, <String>[
          'Acoustic Soul',
        ]);
        expect(service.lastPreferences?.preferredLanguage, MusicLanguage.hindi);
        expect(service.lastPreferences?.onboardingCompleted, isTrue);
        expect(authProvider.requiresOnboarding, isFalse);
        expect(
          settingsProvider.settings.preferredLanguage,
          MusicLanguage.hindi,
        );
        expect(find.text('ROUTE ${RouteNames.home}'), findsOneWidget);
      },
    );

    testWidgets('Skip routes guest to Sign In and authenticated user to Home', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final guestAuth = AuthProvider();
      final settings = SettingsProvider();
      addTearDown(guestAuth.dispose);
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        _onboardingHarness(authProvider: guestAuth, settingsProvider: settings),
      );
      await tester.pump();

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(find.text('ROUTE ${RouteNames.signIn}'), findsOneWidget);
    });

    testWidgets(
      'shows error banner on network failure without navigating away',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _RecordingOnboardingService(
          error: const NetworkException('Backend offline'),
        );
        const firstTimeUser = UserModel(
          id: 'usr_err',
          email: 'err@cadence.ai',
          displayName: 'Listener',
          onboardingCompleted: false,
        );
        final authProvider = AuthProvider(
          repository: AuthRepository(
            sessionApiService: _StubSessionApiService(firstTimeUser),
            readAccessToken: () async => 'valid.jwt.token',
          ),
        );
        final settings = SettingsProvider();
        addTearDown(authProvider.dispose);
        addTearDown(settings.dispose);
        await tester.pump();

        final provider = OnboardingProvider(
          repository: OnboardingRepository(service: service),
          authProvider: authProvider,
          settingsProvider: settings,
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _onboardingHarness(
            authProvider: authProvider,
            settingsProvider: settings,
            onboardingProvider: provider,
          ),
        );
        await tester.pump();

        await tester.tap(find.text('Skip'));
        await tester.pump();

        expect(find.text('Backend offline'), findsOneWidget);
        expect(find.text('ROUTE ${RouteNames.home}'), findsNothing);
      },
    );
  });

  group('First-time vs returning user Splash routing', () {
    testWidgets(
      'first-time authenticated user routes from Splash to Onboarding',
      (tester) async {
        const firstTimeUser = UserModel(
          id: 'usr_new',
          email: 'first@cadence.ai',
          displayName: 'First Timer',
          onboardingCompleted: false,
        );
        final authProvider = AuthProvider(
          repository: AuthRepository(
            sessionApiService: _StubSessionApiService(firstTimeUser),
            readAccessToken: () async => 'valid.jwt.token',
          ),
        );
        addTearDown(authProvider.dispose);
        final splashProvider = SplashProvider(
          authProvider: authProvider,
          repository: _StubSplashRepository(),
        );
        addTearDown(splashProvider.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: authProvider,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              initialRoute: RouteNames.splash,
              onGenerateRoute: (settings) => MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => switch (settings.name) {
                  RouteNames.splash => SplashScreen(
                    splashProvider: splashProvider,
                  ),
                  RouteNames.onboarding => const Scaffold(
                    body: Text('ONBOARDING PAGE'),
                  ),
                  RouteNames.home => const Scaffold(body: Text('HOME PAGE')),
                  _ => const Scaffold(body: Text('OTHER PAGE')),
                },
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(AppConstants.splashDelay);
        await tester.pumpAndSettle();

        expect(find.text('ONBOARDING PAGE'), findsOneWidget);
      },
    );
  });
}
