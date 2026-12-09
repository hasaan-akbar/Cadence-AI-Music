import 'package:cadence_ai/core/constants/app_constants.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/onboarding/screens/welcome_screen.dart';
import 'package:cadence_ai/features/onboarding/widgets/onboarding_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _welcomeHarness() {
  return MaterialApp(
    theme: AppTheme.darkTheme,
    home: const WelcomeScreen(),
    onGenerateRoute: (settings) => MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
    ),
  );
}

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('WelcomeScreen UI and navigation', () {
    testWidgets(
      'renders brand bar, layered hero showcase, telemetry badge, and CTAs',
      (tester) async {
        _setPhoneViewport(tester);
        await tester.pumpWidget(_welcomeHarness());
        await tester.pump();

        expect(find.text('CADENCE'), findsOneWidget);
        expect(find.text('Skip'), findsOneWidget);
        expect(find.text('Midnight Resonance'), findsOneWidget);
        expect(find.text('Kaelen Vance • 432Hz'), findsOneWidget);
        expect(find.text('Neural Sync'), findsOneWidget);
        expect(find.text('98.4% Match'), findsOneWidget);
        expect(find.byType(OnboardingIndicator), findsOneWidget);
        expect(find.text('FOCUS MODE'), findsOneWidget);
        expect(find.text('Theta 6.5 Hz'), findsOneWidget);
        expect(find.text('STEM ENGINE'), findsOneWidget);
        expect(find.text('Lossless 24-bit'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Get Started'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(OutlinedButton, 'I already have an account'),
          findsOneWidget,
        );
        expect(
          find.textContaining('v${AppConstants.appVersion}'),
          findsOneWidget,
        );
      },
    );

    testWidgets('Get Started navigates to Create Account route', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      await tester.pumpWidget(_welcomeHarness());
      await tester.pump();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Get Started'));
      await tester.pumpAndSettle();

      expect(find.text('ROUTE ${RouteNames.createAccount}'), findsOneWidget);
    });

    testWidgets('I already have an account navigates to Sign In route', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      await tester.pumpWidget(_welcomeHarness());
      await tester.pump();

      await tester.tap(
        find.widgetWithText(OutlinedButton, 'I already have an account'),
      );
      await tester.pumpAndSettle();

      expect(find.text('ROUTE ${RouteNames.signIn}'), findsOneWidget);
    });

    testWidgets('Skip button navigates to Sign In route', (tester) async {
      _setPhoneViewport(tester);
      await tester.pumpWidget(_welcomeHarness());
      await tester.pump();

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(find.text('ROUTE ${RouteNames.signIn}'), findsOneWidget);
    });

    testWidgets('tapping onboarding indicator dots switches showcase slides', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      await tester.pumpWidget(_welcomeHarness());
      await tester.pump();

      expect(find.text('FOCUS MODE'), findsOneWidget);

      final dots = find.descendant(
        of: find.byType(OnboardingIndicator),
        matching: find.byType(GestureDetector),
      );
      expect(dots, findsNWidgets(3));

      await tester.tap(dots.at(1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('LYRICS ENGINE'), findsOneWidget);
      expect(find.text('Multi-Script'), findsOneWidget);

      await tester.tap(dots.at(2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('PLAYLISTS'), findsOneWidget);
      expect(find.text('96kHz Ready'), findsOneWidget);
    });
  });
}
