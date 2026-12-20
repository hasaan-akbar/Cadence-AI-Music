import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/core/widgets/app_empty_state.dart';
import 'package:cadence_ai/core/widgets/app_loader.dart';
import 'package:cadence_ai/core/widgets/cadence_logo_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CadenceLogoWidget & asset registration', () {
    testWidgets('loads screens/logo.png from rootBundle without errors', (
      tester,
    ) async {
      final bytes = await rootBundle.load(CadenceLogoWidget.assetPath);
      expect(bytes.lengthInBytes, greaterThan(0));
    });

    testWidgets('renders with BoxFit.contain and configured dimensions in dark and light themes', (
      tester,
    ) async {
      for (final theme in <ThemeData>[AppTheme.darkTheme, AppTheme.lightTheme]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: Center(
                child: CadenceLogoWidget(
                  width: 72,
                  height: 72,
                  showFrame: true,
                  showGlow: true,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final imageFinder = find.byType(Image);
        expect(imageFinder, findsOneWidget);
        final imageWidget = tester.widget<Image>(imageFinder);
        expect(imageWidget.fit, BoxFit.contain);
        final provider = imageWidget.image as AssetImage;
        expect(provider.assetName, 'screens/logo.png');
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('AppLoader and branded AppEmptyState render CadenceLogoWidget', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: Column(
              children: <Widget>[
                Expanded(child: AppLoader(message: 'Loading...')),
                Expanded(
                  child: AppEmptyState(
                    title: 'Nothing Playing',
                    showBrandLogo: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CadenceLogoWidget), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  });
}
