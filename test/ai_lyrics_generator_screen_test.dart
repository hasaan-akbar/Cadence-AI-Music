import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/ai_lyrics_generator_screen.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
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

const TrackModel _sampleTrack = TrackModel(
  id: 'trk_gen_1',
  title: 'Across the Distance',
  artistId: 'art_1',
  artistName: 'Cadence Artist',
  audioUrl: 'https://cdn.example.com/across.mp3',
  durationSeconds: 195,
  genre: 'Pop',
);

Widget _wrapScreen(LyricsProvider provider, {TrackModel? track}) {
  return ChangeNotifierProvider<LyricsProvider>.value(
    value: provider,
    child: MaterialApp(home: AiLyricsGeneratorScreen(track: track)),
  );
}

void main() {
  group('One-Click Flutter AI Lyrics Generator Screen & Provider', () {
    testWidgets(
      'renders idle state with zero manual form fields when no track is active',
      (WidgetTester tester) async {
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
        expect(find.byKey(const Key('lyrics_gen_theme_input')), findsNothing);
        expect(find.byKey(const Key('lyrics_gen_title_input')), findsNothing);
        expect(repo.generateCallCount, equals(0));
      },
    );

    testWidgets(
      'automatically generates lyrics in one click, prevents duplicates, and displays result',
      (WidgetTester tester) async {
        final completer = Completer<LyricsGenerationResultModel>();
        final repo = _FakeGenerationLyricsRepository(
          onGenerate: (_) => completer.future,
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        await tester.pumpWidget(_wrapScreen(provider, track: _sampleTrack));
        await tester.pump();

        // Loading state visible; tapping Generate again while in-flight is ignored.
        expect(find.byKey(const Key('lyrics_gen_loading_state')), findsOneWidget);
        await tester.tap(find.byKey(const Key('lyrics_gen_regenerate_button')));
        await tester.pump();
        expect(repo.generateCallCount, equals(1));

        completer.complete(
          const LyricsGenerationResultModel(
            status: LyricsGenerationStatus.generated,
            title: 'Across the Distance',
            lyrics:
                '[Verse 1]\nCity lights across the ocean\n\n[Chorus]\nWe still shine',
            genre: 'Pop',
            mood: 'Emotional',
            language: 'English',
            structure: <String>['Verse 1', 'Chorus'],
            provider: 'groq',
            model: 'llama-3.3-70b-versatile',
            wordCount: 12,
            sectionCount: 2,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('lyrics_gen_result_card')), findsOneWidget);
        expect(find.text('Across the Distance'), findsWidgets);
        expect(find.textContaining('City lights across the ocean'), findsOneWidget);
      },
    );

    testWidgets(
      'displays provider unavailable error state and allows one-tap retry',
      (WidgetTester tester) async {
        var shouldFail = true;
        final repo = _FakeGenerationLyricsRepository(
          onGenerate: (_) async {
            if (shouldFail) {
              throw const NetworkException(
                'AI lyrics generation provider is temporarily unavailable.',
                statusCode: 503,
              );
            }
            return const LyricsGenerationResultModel(
              status: LyricsGenerationStatus.generated,
              title: 'Across the Distance',
              lyrics: '[Verse 1]\nRecovered lyrics line',
              genre: 'Pop',
              mood: 'Emotional',
              language: 'English',
            );
          },
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        await tester.pumpWidget(_wrapScreen(provider, track: _sampleTrack));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('lyrics_gen_error_state')), findsOneWidget);
        expect(find.text('AI Provider Unavailable'), findsOneWidget);

        shouldFail = false;
        await tester.tap(find.byKey(const Key('lyrics_gen_retry_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('lyrics_gen_result_card')), findsOneWidget);
        expect(find.textContaining('Recovered lyrics line'), findsOneWidget);
      },
    );
  });
}
