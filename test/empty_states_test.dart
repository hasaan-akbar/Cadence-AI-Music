import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/core/widgets/app_empty_state.dart';
import 'package:cadence_ai/features/library/widgets/library_empty_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpViewport(
    WidgetTester tester, {
    required Widget child,
    ThemeMode themeMode = ThemeMode.dark,
  }) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('AppEmptyState & LibraryEmptyState', () {
    testWidgets(
      'renders full Stitch-aligned framed empty state with live status, CTAs, suggestions, and tip callout',
      (tester) async {
        var primaryTapped = false;
        var secondaryTapped = false;
        var suggestionTapped = false;
        var tipTapped = false;

        await pumpViewport(
          tester,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: AppEmptyState(
              framed: true,
              icon: Icons.cloud_off_rounded,
              statusLabel: 'Offline Vault Ready',
              statusDetail: '0 Cached Files • 2.0 GB Budget',
              title: 'Your Offline Vault Is Empty',
              subtitle:
                  'Download licensed tracks or AI stems to listen offline.',
              primaryLabel: 'Explore Discovery Radar',
              primaryIcon: Icons.auto_awesome_rounded,
              primaryButtonKey: const Key('empty_primary_cta'),
              onPrimaryAction: () => primaryTapped = true,
              secondaryLabel: 'Browse Library',
              secondaryIcon: Icons.library_music_outlined,
              secondaryButtonKey: const Key('empty_secondary_cta'),
              onSecondaryAction: () => secondaryTapped = true,
              suggestionsTitle: 'Start Exploring',
              suggestionsSubtitle: 'From your catalogue',
              suggestions: <AppEmptyStateSuggestion>[
                AppEmptyStateSuggestion(
                  itemKey: const Key('empty_suggestion_1'),
                  title: 'Discovery Radar',
                  subtitle: 'Browse licensed tracks tailored to your tastes',
                  icon: Icons.radar_rounded,
                  trailingIcon: Icons.arrow_forward_rounded,
                  onTap: () => suggestionTapped = true,
                ),
              ],
              tipMessage: 'Configure Wi-Fi-only downloads and storage limits in Storage Settings.',
              tipActionLabel: 'Adjust Storage & Download Limits',
              tipActionKey: const Key('empty_tip_cta'),
              onTipAction: () => tipTapped = true,
            ),
          ),
        );

        expect(find.text('OFFLINE VAULT READY'), findsOneWidget);
        expect(find.text('0 Cached Files • 2.0 GB Budget'), findsOneWidget);
        expect(find.text('Your Offline Vault Is Empty'), findsOneWidget);
        expect(find.text('Start Exploring'), findsOneWidget);

        // Ensure zero hardcoded Stitch mockup strings are embedded by default.
        for (final forbidden in const <String>[
          '128 GB Free',
          '77.05 GB',
          '192k DAC',
          'Midnight Deep Focus',
          '432Hz Ambient',
          'Tokyo Rainy Night',
          'Cadence Ambient Core',
        ]) {
          expect(find.textContaining(forbidden), findsNothing);
        }

        await tester.tap(find.byKey(const Key('empty_primary_cta')));
        await tester.tap(find.byKey(const Key('empty_secondary_cta')));
        await tester.tap(find.byKey(const Key('empty_suggestion_1')));
        await tester.tap(find.byKey(const Key('empty_tip_cta')));
        await tester.pumpAndSettle();

        expect(primaryTapped, isTrue);
        expect(secondaryTapped, isTrue);
        expect(suggestionTapped, isTrue);
        expect(tipTapped, isTrue);
      },
    );

    testWidgets(
      'supports backwards-compatible compact AppEmptyState with custom action in light theme',
      (tester) async {
        var retried = false;

        await pumpViewport(
          tester,
          themeMode: ThemeMode.light,
          child: AppEmptyState(
            compact: true,
            title: 'No Matching Results',
            subtitle: 'Try searching for another artist, song, or album.',
            icon: Icons.search_off_rounded,
            action: OutlinedButton(
              key: const Key('custom_retry_action'),
              onPressed: () => retried = true,
              child: const Text('Clear Query'),
            ),
          ),
        );

        expect(find.text('No Matching Results'), findsOneWidget);
        await tester.tap(find.byKey(const Key('custom_retry_action')));
        await tester.pumpAndSettle();
        expect(retried, isTrue);
      },
    );

    testWidgets(
      'LibraryEmptyState renders framed empty state based on actual data and hides when items load',
      (tester) async {
        final items = ValueNotifier<List<String>>(<String>[]);
        addTearDown(items.dispose);

        await pumpViewport(
          tester,
          child: ValueListenableBuilder<List<String>>(
            valueListenable: items,
            builder: (context, currentItems, _) {
              if (currentItems.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: LibraryEmptyState(
                    title: 'Your Library is Empty',
                    subtitle: 'Save songs and albums to access them here.',
                    primaryLabel: 'Explore Catalogue',
                    onPrimaryAction: () => items.value = <String>['Track One'],
                  ),
                );
              }
              return ListTile(title: Text(currentItems.first));
            },
          ),
        );

        expect(find.text('Your Library is Empty'), findsOneWidget);
        await tester.tap(find.text('Explore Catalogue'));
        await tester.pumpAndSettle();

        expect(find.text('Your Library is Empty'), findsNothing);
        expect(find.text('Track One'), findsOneWidget);
      },
    );
  });
}
