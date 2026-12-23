import 'dart:async';

import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/ai_lyrics_generator_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeGenerationLyricsRepository extends LyricsRepository {
  _FakeGenerationLyricsRepository({required this.onGenerate});

  final Future<LyricsGenerationResultModel> Function(
    LyricsGenerationRequestModel request,
  )
  onGenerate;
  int generateCallCount = 0;

  @override
  Future<LyricsGenerationResultModel> generateOriginalLyrics({
    required LyricsGenerationRequestModel request,
    required String accessToken,
  }) {
    generateCallCount++;
    return onGenerate(request);
  }
}

Widget _wrapScreen(LyricsProvider provider) {
  return ChangeNotifierProvider<LyricsProvider>.value(
    value: provider,
    child: const MaterialApp(home: AiLyricsGeneratorScreen()),
  );
}

void main() {
  group('Stage 3 Flutter AI Lyrics Generator Screen & Provider', () {
    testWidgets('renders initial state and validates empty theme input', (
      WidgetTester tester,
    ) async {
      final repo = _FakeGenerationLyricsRepository(
        onGenerate: (_) async => const LyricsGenerationResultModel(
          status: LyricsGenerationStatus.generated,
          genre: 'Pop',
          mood: 'Emotional',
          language: 'English',
        ),
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'jwt-token',
      );

      await tester.pumpWidget(_wrapScreen(provider));
      expect(find.byKey(const Key('lyrics_gen_initial_state')), findsOneWidget);
      expect(find.text('Ready to Write'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('lyrics_gen_submit_button')),
      );
      await tester.tap(find.byKey(const Key('lyrics_gen_submit_button')));
      await tester.pump();

      expect(
        find.text('Enter a song theme with at least 3 characters.'),
        findsOneWidget,
      );
      expect(repo.generateCallCount, equals(0));
    });

    testWidgets(
      'shows loading state, prevents duplicate taps, and renders generated lyrics',
      (WidgetTester tester) async {
        final completer = Completer<LyricsGenerationResultModel>();
        final repo = _FakeGenerationLyricsRepository(
          onGenerate: (_) => completer.future,
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        await tester.pumpWidget(_wrapScreen(provider));
        await tester.enterText(
          find.byKey(const Key('lyrics_gen_theme_input')),
          'Long-distance relationship across time zones',
        );
        await tester.enterText(
          find.byKey(const Key('lyrics_gen_title_input')),
          'Across the Distance',
        );

        final submitFinder = find.byKey(const Key('lyrics_gen_submit_button'));
        await tester.ensureVisible(submitFinder);
        await tester.tap(submitFinder);
        await tester.pump();

        // Loading state visible; second tap must be ignored while in flight.
        expect(find.byKey(const Key('lyrics_gen_loading_state')), findsOneWidget);
        await tester.tap(submitFinder);
        await tester.pump();
        expect(repo.generateCallCount, equals(1));

        completer.complete(
          const LyricsGenerationResultModel(
            status: LyricsGenerationStatus.generated,
            title: 'Across the Distance',
            lyrics: '[Verse 1]\nCity lights across the ocean\n\n[Chorus]\nWe still shine',
            genre: 'Pop',
            mood: 'Emotional',
            language: 'English',
            structure: <String>['Verse 1', 'Chorus'],
            provider: 'gemini',
            model: 'gemini-2.0-flash',
            wordCount: 12,
            sectionCount: 2,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('lyrics_gen_result_card')), findsOneWidget);
        expect(find.text('Across the Distance'), findsWidgets);
        expect(
          find.textContaining('City lights across the ocean'),
          findsOneWidget,
        );
      },
    );

    testWidgets('renders provider unavailable and generic failure states', (
      WidgetTester tester,
    ) async {
      final unavailRepo = _FakeGenerationLyricsRepository(
        onGenerate: (_) async => const LyricsGenerationResultModel(
          status: LyricsGenerationStatus.providerUnavailable,
          genre: 'Pop',
          mood: 'Emotional',
          language: 'English',
          message: 'AI lyrics generation provider is not configured.',
        ),
      );
      final unavailProvider = LyricsProvider(
        repository: unavailRepo,
        readAccessToken: () async => 'jwt-token',
      );

      await tester.pumpWidget(_wrapScreen(unavailProvider));
      await tester.enterText(
        find.byKey(const Key('lyrics_gen_theme_input')),
        'Midnight rain in the city',
      );
      await tester.ensureVisible(
        find.byKey(const Key('lyrics_gen_submit_button')),
      );
      await tester.tap(find.byKey(const Key('lyrics_gen_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('lyrics_gen_error_state')), findsOneWidget);
      expect(find.text('AI Provider Unavailable'), findsOneWidget);

      final failRepo = _FakeGenerationLyricsRepository(
        onGenerate: (_) async => const LyricsGenerationResultModel(
          status: LyricsGenerationStatus.generationFailed,
          genre: 'Pop',
          mood: 'Emotional',
          language: 'English',
          message: 'The AI model returned empty lyrics.',
        ),
      );
      final failProvider = LyricsProvider(
        repository: failRepo,
        readAccessToken: () async => 'jwt-token',
      );

      await tester.pumpWidget(_wrapScreen(failProvider));
      await tester.enterText(
        find.byKey(const Key('lyrics_gen_theme_input')),
        'Midnight rain in the city',
      );
      await tester.ensureVisible(
        find.byKey(const Key('lyrics_gen_submit_button')),
      );
      await tester.tap(find.byKey(const Key('lyrics_gen_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Generation Failed'), findsOneWidget);
    });
  });
}
