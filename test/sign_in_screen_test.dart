import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/authentication/models/auth_session_result.dart';
import 'package:cadence_ai/features/authentication/models/user_model.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/authentication/screens/sign_in_screen.dart';
import 'package:cadence_ai/features/authentication/services/auth_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubAuthApiService extends AuthApiService {
  _StubAuthApiService({this.result, this.error});

  final AuthSessionResult? result;
  final Object? error;
  String? lastEmail;
  String? lastPassword;
  bool? lastRememberMe;
  int logoutCalls = 0;

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
    bool rememberMe = true,
  }) async {
    lastEmail = email;
    lastPassword = password;
    lastRememberMe = rememberMe;
    if (error != null) throw error!;
    return result!;
  }

  @override
  Future<void> logout(String accessToken) async {
    logoutCalls++;
  }
}

Widget _signInHarness(AuthProvider provider) {
  return ChangeNotifierProvider<AuthProvider>.value(
    value: provider,
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: const SignInScreen(),
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) =>
            Scaffold(appBar: AppBar(), body: Text('ROUTE ${settings.name}')),
      ),
    ),
  );
}

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('SignInScreen UI & backend integration', () {
    testWidgets(
      'renders nocturnal header, inputs, remember toggle, and links',
      (tester) async {
        _setPhoneViewport(tester);
        final provider = AuthProvider();
        addTearDown(provider.dispose);

        await tester.pumpWidget(_signInHarness(provider));
        await tester.pump();

        expect(find.text('ACOUSTIC ENGINE ONLINE'), findsOneWidget);
        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Stay patched in'), findsOneWidget);
        expect(find.text('Forgot password?'), findsOneWidget);
        expect(find.widgetWithText(ElevatedButton, 'Sign In'), findsOneWidget);
        expect(find.text('ACTIVE WORKSPACE'), findsOneWidget);
        expect(find.text('OR LINK ACOUSTIC STREAM'), findsOneWidget);
        expect(find.text('Create Account'), findsOneWidget);
      },
    );

    testWidgets('validates invalid email format and empty password', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final api = _StubAuthApiService();
      final provider = AuthProvider(
        repository: AuthRepository(authApiService: api),
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(_signInHarness(provider));
      await tester.enterText(find.byType(TextFormField).at(0), 'not-an-email');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
      await tester.pump();

      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Password is required.'), findsOneWidget);
      expect(api.lastEmail, isNull);
    });

    testWidgets(
      'authenticates via AuthApiService, saves tokens, and navigates returning user to Home',
      (tester) async {
        _setPhoneViewport(tester);
        String? savedAccess;
        String? savedRefresh;
        bool? savedRemember;

        final api = _StubAuthApiService(
          result: const AuthSessionResult(
            user: UserModel(
              id: 'usr_1',
              email: 'julian.vane@cadence.fm',
              displayName: 'Julian Vane',
              onboardingCompleted: true,
            ),
            accessToken: 'jwt.access.token',
            refreshToken: 'opaque.refresh.token',
            sessionId: 'ses_1',
          ),
        );
        final repo = AuthRepository(
          authApiService: api,
          saveTokens:
              ({
                required String accessToken,
                required String refreshToken,
                required bool rememberMe,
              }) async {
                savedAccess = accessToken;
                savedRefresh = refreshToken;
                savedRemember = rememberMe;
              },
        );
        final provider = AuthProvider(repository: repo);
        addTearDown(provider.dispose);

        await tester.pumpWidget(_signInHarness(provider));
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'julian.vane@cadence.fm',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'StrongPass123!',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        expect(api.lastEmail, 'julian.vane@cadence.fm');
        expect(api.lastPassword, 'StrongPass123!');
        expect(api.lastRememberMe, isTrue);
        expect(savedAccess, 'jwt.access.token');
        expect(savedRefresh, 'opaque.refresh.token');
        expect(savedRemember, isTrue);
        expect(await repo.getAccessToken(), 'jwt.access.token');
        expect(find.text('ROUTE ${RouteNames.home}'), findsOneWidget);

        // Sign out revokes backend session and clears tokens.
        await provider.signOut();
        expect(api.logoutCalls, 1);
        expect(await repo.getAccessToken(), isNull);
      },
    );

    testWidgets(
      'routes first-time signed-in user (onboardingCompleted=false) to Onboarding',
      (tester) async {
        _setPhoneViewport(tester);
        final api = _StubAuthApiService(
          result: const AuthSessionResult(
            user: UserModel(
              id: 'usr_new',
              email: 'new@cadence.fm',
              displayName: 'New User',
              onboardingCompleted: false,
            ),
            accessToken: 'jwt.new.token',
            refreshToken: 'refresh.new.token',
            sessionId: 'ses_new',
          ),
        );
        final provider = AuthProvider(
          repository: AuthRepository(authApiService: api),
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(_signInHarness(provider));
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'new@cadence.fm',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'StrongPass123!',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        expect(find.text('ROUTE ${RouteNames.onboarding}'), findsOneWidget);
      },
    );

    testWidgets(
      'displays backend 401 unauthorized error message without navigating',
      (tester) async {
        _setPhoneViewport(tester);
        final api = _StubAuthApiService(
          error: const UnauthorizedNetworkException(
            'Incorrect email or password.',
          ),
        );
        final provider = AuthProvider(
          repository: AuthRepository(authApiService: api),
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(_signInHarness(provider));
        await tester.enterText(find.byType(TextFormField).at(0), 'a@b.com');
        await tester.enterText(find.byType(TextFormField).at(1), 'wrongpass');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        expect(find.text('Incorrect email or password.'), findsOneWidget);
        expect(find.text('ROUTE ${RouteNames.home}'), findsNothing);
      },
    );

    testWidgets('navigates to Forgot Password and Create Account routes', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final provider = AuthProvider();
      addTearDown(provider.dispose);

      await tester.pumpWidget(_signInHarness(provider));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('ROUTE ${RouteNames.forgotPassword}'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Create Account'));
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();
      expect(find.text('ROUTE ${RouteNames.createAccount}'), findsOneWidget);
    });
  });
}
