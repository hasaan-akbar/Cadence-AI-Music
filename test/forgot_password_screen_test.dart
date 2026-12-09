import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/authentication/screens/forgot_password_screen.dart';
import 'package:cadence_ai/features/authentication/services/auth_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubRecoveryApiService extends AuthApiService {
  _StubRecoveryApiService({this.requestError, this.resetError});

  final Object? requestError;
  final Object? resetError;

  String? lastRequestedEmail;
  String? lastResetToken;
  String? lastNewPassword;

  @override
  Future<void> requestPasswordReset(String email) async {
    lastRequestedEmail = email;
    if (requestError != null) throw requestError!;
  }

  @override
  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    lastResetToken = token;
    lastNewPassword = newPassword;
    if (resetError != null) throw resetError!;
  }
}

Widget _forgotPasswordHarness(AuthProvider provider) {
  return ChangeNotifierProvider<AuthProvider>.value(
    value: provider,
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: const ForgotPasswordScreen(),
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) =>
            Scaffold(appBar: AppBar(), body: Text('ROUTE ${settings.name}')),
      ),
    ),
  );
}

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 880);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('ForgotPasswordScreen UI & backend integration', () {
    testWidgets(
      'renders Stitch hero, channel tabs, protocol card, and primary CTA',
      (tester) async {
        _setPhoneViewport(tester);
        final provider = AuthProvider();
        addTearDown(provider.dispose);

        await tester.pumpWidget(_forgotPasswordHarness(provider));
        await tester.pump();

        expect(find.text('Forgot Password'), findsOneWidget);
        expect(find.text('Reset Password'), findsOneWidget);
        expect(find.text('Email Recovery'), findsOneWidget);
        expect(find.text('SMS Security'), findsOneWidget);
        expect(find.text('Cadence Sound ID or Email'), findsOneWidget);
        expect(find.text('Neural Security Protocol'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Send Recovery Link'),
          findsOneWidget,
        );
        expect(find.text('Back to Sign In'), findsOneWidget);
      },
    );

    testWidgets(
      'validates email format, sends recovery request via AuthApiService, and shows confirmation banner',
      (tester) async {
        _setPhoneViewport(tester);
        final api = _StubRecoveryApiService();
        final provider = AuthProvider(
          repository: AuthRepository(authApiService: api),
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(_forgotPasswordHarness(provider));

        // Invalid email triggers validation without hitting API.
        await tester.enterText(find.byType(TextFormField).first, 'bad-email');
        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Send Recovery Link'),
        );
        await tester.pump();
        expect(find.text('Enter a valid email address.'), findsOneWidget);
        expect(api.lastRequestedEmail, isNull);

        // Valid email calls API and displays confirmation banner.
        await tester.enterText(
          find.byType(TextFormField).first,
          'kaelen.vance@soundlab.io',
        );
        await tester.pump();
        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Send Recovery Link'),
        );
        await tester.pumpAndSettle();

        expect(api.lastRequestedEmail, 'kaelen.vance@soundlab.io');
        expect(find.text('Acoustic Token Transmitted'), findsOneWidget);
        expect(find.textContaining('reset link has been sent'), findsOneWidget);
      },
    );

    testWidgets(
      'shows honest SMS unavailable notice and allows switching back to Email Recovery',
      (tester) async {
        _setPhoneViewport(tester);
        final provider = AuthProvider();
        addTearDown(provider.dispose);

        await tester.pumpWidget(_forgotPasswordHarness(provider));

        await tester.tap(find.text('SMS Security'));
        await tester.pump();
        expect(find.text('SMS Security Not Configured'), findsOneWidget);

        await tester.tap(find.text('Switch to Email Recovery'));
        await tester.pump();
        expect(find.text('Cadence Sound ID or Email'), findsOneWidget);
      },
    );

    testWidgets(
      'shows backend error state on network failure and completes token password reset',
      (tester) async {
        _setPhoneViewport(tester);
        final failingApi = _StubRecoveryApiService(
          requestError: const NetworkException('Network connection error'),
        );
        final failingProvider = AuthProvider(
          repository: AuthRepository(authApiService: failingApi),
        );
        addTearDown(failingProvider.dispose);

        await tester.pumpWidget(_forgotPasswordHarness(failingProvider));
        await tester.enterText(
          find.byType(TextFormField).first,
          'kaelen.vance@soundlab.io',
        );
        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Send Recovery Link'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Network connection error'), findsOneWidget);

        // Now verify in-app recovery token submission updates password.
        final successApi = _StubRecoveryApiService();
        final successProvider = AuthProvider(
          repository: AuthRepository(authApiService: successApi),
        );
        addTearDown(successProvider.dispose);

        await tester.pumpWidget(_forgotPasswordHarness(successProvider));
        final toggle = find.text('Already have a recovery token?');
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextFormField).at(1),
          'raw-token-123',
        );
        await tester.enterText(
          find.byType(TextFormField).at(2),
          'NewStrongPass#2',
        );
        await tester.enterText(
          find.byType(TextFormField).at(3),
          'NewStrongPass#2',
        );

        final updateBtn = find.widgetWithText(
          ElevatedButton,
          'Update Password',
        );
        await tester.ensureVisible(updateBtn);
        await tester.tap(updateBtn);
        await tester.pumpAndSettle();

        expect(successApi.lastResetToken, 'raw-token-123');
        expect(successApi.lastNewPassword, 'NewStrongPass#2');
        expect(find.text('Password Updated'), findsOneWidget);
      },
    );

    testWidgets('displays error when recovery token is expired or invalid', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final expiredApi = _StubRecoveryApiService(
        resetError: const NetworkException(
          'This password reset token has expired. Please request a new link.',
          code: 'reset_token_expired',
          statusCode: 400,
        ),
      );
      final provider = AuthProvider(
        repository: AuthRepository(authApiService: expiredApi),
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(_forgotPasswordHarness(provider));
      final toggle = find.text('Already have a recovery token?');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(1), 'expired-tok');
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'NewStrongPass#2',
      );
      await tester.enterText(
        find.byType(TextFormField).at(3),
        'NewStrongPass#2',
      );

      final updateBtn = find.widgetWithText(ElevatedButton, 'Update Password');
      await tester.ensureVisible(updateBtn);
      await tester.tap(updateBtn);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'This password reset token has expired. Please request a new link.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('navigates to Sign In when tapping Back to Sign In', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final provider = AuthProvider();
      addTearDown(provider.dispose);

      await tester.pumpWidget(_forgotPasswordHarness(provider));
      final backBtn = find.text('Back to Sign In');
      await tester.ensureVisible(backBtn);
      await tester.tap(backBtn);
      await tester.pumpAndSettle();

      expect(find.text('ROUTE ${RouteNames.signIn}'), findsOneWidget);
    });
  });
}
