import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/authentication/models/auth_session_result.dart';
import 'package:cadence_ai/features/authentication/models/user_model.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/authentication/screens/create_account_screen.dart';
import 'package:cadence_ai/features/authentication/services/auth_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubRegisterApiService extends AuthApiService {
  _StubRegisterApiService({this.result, this.error});

  final AuthSessionResult? result;
  final Object? error;
  String? lastDisplayName;
  String? lastEmail;
  String? lastPassword;
  List<String>? lastGenres;
  bool? lastAcceptedTerms;

  @override
  Future<AuthSessionResult> register({
    required String displayName,
    required String email,
    required String password,
    List<String> favoriteGenres = const <String>[],
    bool acceptedTerms = true,
  }) async {
    lastDisplayName = displayName;
    lastEmail = email;
    lastPassword = password;
    lastGenres = favoriteGenres;
    lastAcceptedTerms = acceptedTerms;
    if (error != null) throw error!;
    return result!;
  }
}

Widget _createAccountHarness(AuthProvider provider) {
  return ChangeNotifierProvider<AuthProvider>.value(
    value: provider,
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: const CreateAccountScreen(),
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) =>
            Scaffold(appBar: AppBar(), body: Text('ROUTE ${settings.name}')),
      ),
    ),
  );
}

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 920);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('CreateAccountScreen UI & backend integration', () {
    testWidgets(
      'renders Stitch header, inputs, password meter, vibes, and studio pass card',
      (tester) async {
        _setPhoneViewport(tester);
        final provider = AuthProvider();
        addTearDown(provider.dispose);

        await tester.pumpWidget(_createAccountHarness(provider));
        await tester.pump();

        expect(find.text('ACOUSTIC ENGINE V3.2'), findsOneWidget);
        expect(find.text('Full Name / Artist Pseudonym'), findsOneWidget);
        expect(find.text('Email Address'), findsOneWidget);
        expect(find.text('Password'), findsOneWidget);
        expect(find.text('24-bit encryption'), findsOneWidget);
        expect(find.text('Select Primary Acoustic Vibe'), findsOneWidget);
        expect(find.text('Ambient & Lo-Fi'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Create Account & Tune Profile'),
          findsOneWidget,
        );
        expect(find.text('OR SIGN UP WITH'), findsOneWidget);
        expect(find.text('Neural Studio Pass'), findsOneWidget);
      },
    );

    testWidgets(
      'updates live password strength meter and validates required fields + terms',
      (tester) async {
        _setPhoneViewport(tester);
        final api = _StubRegisterApiService();
        final provider = AuthProvider(
          repository: AuthRepository(authApiService: api),
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(_createAccountHarness(provider));

        await tester.enterText(
          find.byType(TextFormField).at(2),
          'HarmonicSecret#40',
        );
        await tester.pump();
        expect(find.text('Strong password'), findsOneWidget);

        await tester.enterText(find.byType(TextFormField).at(2), '123');
        await tester.pump();
        expect(find.text('Weak password'), findsOneWidget);

        final cta = find.widgetWithText(
          ElevatedButton,
          'Create Account & Tune Profile',
        );
        await tester.ensureVisible(cta);
        await tester.tap(cta);
        await tester.pump();

        expect(find.text('Display name is required.'), findsOneWidget);
        expect(find.text('Email is required.'), findsOneWidget);
        expect(
          find.text('Password must be at least 8 characters.'),
          findsOneWidget,
        );
        expect(
          find.text('Please accept the Terms of Service and Privacy Policy.'),
          findsOneWidget,
        );
        expect(api.lastEmail, isNull);
      },
    );

    testWidgets(
      'registers via AuthApiService, saves JWT tokens, and routes new user to Onboarding',
      (tester) async {
        _setPhoneViewport(tester);
        String? savedAccess;
        String? savedRefresh;

        final api = _StubRegisterApiService(
          result: const AuthSessionResult(
            user: UserModel(
              id: 'usr_new_1',
              email: 'curator@soundscape.fm',
              displayName: 'Elena Vance',
              isEmailVerified: false,
              onboardingCompleted: false,
            ),
            accessToken: 'jwt.register.access',
            refreshToken: 'opaque.register.refresh',
            sessionId: 'ses_new_1',
            emailVerificationStatus: 'pending',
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
              },
        );
        final provider = AuthProvider(repository: repo);
        addTearDown(provider.dispose);

        await tester.pumpWidget(_createAccountHarness(provider));
        await tester.enterText(find.byType(TextFormField).at(0), 'Elena Vance');
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'curator@soundscape.fm',
        );
        await tester.enterText(
          find.byType(TextFormField).at(2),
          'HarmonicSecret#40',
        );

        await tester.tap(find.widgetWithText(FilterChip, 'Ambient & Lo-Fi'));
        await tester.pump();

        final checkbox = find.byType(Checkbox);
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pump();

        final cta = find.widgetWithText(
          ElevatedButton,
          'Create Account & Tune Profile',
        );
        await tester.ensureVisible(cta);
        await tester.tap(cta);
        await tester.pumpAndSettle();

        expect(api.lastDisplayName, 'Elena Vance');
        expect(api.lastEmail, 'curator@soundscape.fm');
        expect(api.lastPassword, 'HarmonicSecret#40');
        expect(api.lastGenres, <String>['Ambient & Lo-Fi']);
        expect(api.lastAcceptedTerms, isTrue);
        expect(savedAccess, 'jwt.register.access');
        expect(savedRefresh, 'opaque.register.refresh');
        expect(await repo.getAccessToken(), 'jwt.register.access');
        expect(find.text('ROUTE ${RouteNames.onboarding}'), findsOneWidget);
      },
    );

    testWidgets(
      'displays 409 duplicate email error banner without navigating',
      (tester) async {
        _setPhoneViewport(tester);
        final api = _StubRegisterApiService(
          error: const NetworkException(
            'An account already exists for this email.',
            code: 'email_already_in_use',
            statusCode: 409,
          ),
        );
        final provider = AuthProvider(
          repository: AuthRepository(authApiService: api),
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(_createAccountHarness(provider));
        await tester.enterText(find.byType(TextFormField).at(0), 'Elena Vance');
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'used@soundscape.fm',
        );
        await tester.enterText(
          find.byType(TextFormField).at(2),
          'HarmonicSecret#40',
        );

        final checkbox = find.byType(Checkbox);
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pump();

        final cta = find.widgetWithText(
          ElevatedButton,
          'Create Account & Tune Profile',
        );
        await tester.ensureVisible(cta);
        await tester.tap(cta);
        await tester.pumpAndSettle();

        expect(
          find.text('An account already exists for this email.'),
          findsOneWidget,
        );
        expect(find.text('ROUTE ${RouteNames.onboarding}'), findsNothing);
        expect(find.text('ROUTE ${RouteNames.home}'), findsNothing);
      },
    );

    testWidgets('navigates to Sign In screen when tapping Sign In link', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final provider = AuthProvider();
      addTearDown(provider.dispose);

      await tester.pumpWidget(_createAccountHarness(provider));
      final signInLink = find.widgetWithText(TextButton, 'Sign In');
      await tester.ensureVisible(signInLink);
      await tester.tap(signInLink);
      await tester.pumpAndSettle();

      expect(find.text('ROUTE ${RouteNames.signIn}'), findsOneWidget);
    });
  });
}
