import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/ai_lyrics_generator_screen.dart';
import 'package:cadence_ai/features/lyrics/widgets/lyrics_line_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _MultilingualFakeRepo extends LyricsRepository {
  _MultilingualFakeRepo({required this.onGenerate});

  final Future<LyricsGenerationResultModel> Function(
    LyricsGenerationRequestModel request,
  )
  onGenerate;
  LyricsGenerationRequestModel? lastRequest;

  @override
  Future<LyricsGenerationResultModel> generateOriginalLyrics({
    required LyricsGenerationRequestModel request,
    required String accessToken,
  }) {
    lastRequest = request;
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
  group('Stage 4 Flutter Multilingual Lyrics & RTL Support', () {
    testWidgets(
      'defaults to English, exposes script selector for Punjabi, and forwards language/script',
      (WidgetTester tester) async {
        final repo = _MultilingualFakeRepo(
          onGenerate: (req) async => LyricsGenerationResultModel(
            status: LyricsGenerationStatus.generated,
            title: 'دوریاں',
            lyrics: '[Verse 1]\nرات دی چپ وچ تیری یاد آوندی اے',
            genre: req.genre,
            mood: req.mood,
            languageCode: req.language,
            language: 'Punjabi',
            nativeLanguageName: 'ਪੰਜਾਬੀ / پنجابی',
            script: req.script ?? 'Shahmukhi',
            textDirection: req.script == 'Shahmukhi' ? 'rtl' : 'ltr',
          ),
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        await tester.pumpWidget(_wrapScreen(provider));

        // English is selected by default; Punjabi script selector hidden initially.
        final enChip = tester.widget<ChoiceChip>(
          find.byKey(const Key('lyrics_gen_lang_en')),
        );
        expect(enChip.selected, isTrue);
        expect(
          find.byKey(const Key('lyrics_gen_script_Shahmukhi')),
          findsNothing,
        );

        // Select Punjabi -> explicit Gurmukhi & Shahmukhi script chips appear.
        await tester.ensureVisible(find.byKey(const Key('lyrics_gen_lang_pa')));
        await tester.tap(find.byKey(const Key('lyrics_gen_lang_pa')));
        await tester.pump();

        expect(
          find.byKey(const Key('lyrics_gen_script_Gurmukhi')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('lyrics_gen_script_Shahmukhi')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('lyrics_gen_script_Shahmukhi')));
        await tester.pump();

        await tester.enterText(
          find.byKey(const Key('lyrics_gen_theme_input')),
          'Memories of home',
        );
        await tester.ensureVisible(
          find.byKey(const Key('lyrics_gen_submit_button')),
        );
        await tester.tap(find.byKey(const Key('lyrics_gen_submit_button')));
        await tester.pumpAndSettle();

        expect(repo.lastRequest?.language, equals('pa'));
        expect(repo.lastRequest?.script, equals('Shahmukhi'));
        final dirWidget = tester.widget<Directionality>(
          find.byKey(const Key('lyrics_gen_result_directionality')),
        );
        expect(dirWidget.textDirection, equals(TextDirection.rtl));
      },
    );

    testWidgets(
      'renders Urdu & Arabic in RTL and Hindi in LTR while preserving Unicode',
      (WidgetTester tester) async {
        final repo = _MultilingualFakeRepo(
          onGenerate: (req) async {
            if (req.language == 'ur') {
              return const LyricsGenerationResultModel(
                status: LyricsGenerationStatus.generated,
                title: 'دوریاں',
                lyrics: '[Verse 1]\nرات کی خاموشی میں تیری یاد آئی ہے',
                genre: 'Pop',
                mood: 'Emotional',
                languageCode: 'ur',
                language: 'Urdu',
                nativeLanguageName: 'اردو',
                script: 'Urdu',
                textDirection: 'rtl',
              );
            }
            return const LyricsGenerationResultModel(
              status: LyricsGenerationStatus.generated,
              title: 'दूरियाँ',
              lyrics: '[Verse 1]\nरात की खामोशी में तेरी याद आती है',
              genre: 'Pop',
              mood: 'Emotional',
              languageCode: 'hi',
              language: 'Hindi',
              nativeLanguageName: 'हिन्दी',
              script: 'Devanagari',
              textDirection: 'ltr',
            );
          },
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        await tester.pumpWidget(_wrapScreen(provider));
        await tester.enterText(
          find.byKey(const Key('lyrics_gen_theme_input')),
          'Quiet night skies',
        );

        // 1. Generate in Urdu -> RTL + Urdu Unicode preserved.
        await tester.ensureVisible(find.byKey(const Key('lyrics_gen_lang_ur')));
        await tester.tap(find.byKey(const Key('lyrics_gen_lang_ur')));
        await tester.pump();
        await tester.ensureVisible(
          find.byKey(const Key('lyrics_gen_submit_button')),
        );
        await tester.tap(find.byKey(const Key('lyrics_gen_submit_button')));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Directionality>(
                find.byKey(const Key('lyrics_gen_result_directionality')),
              )
              .textDirection,
          equals(TextDirection.rtl),
        );
        expect(
          find.textContaining('رات کی خاموشی میں تیری یاد آئی ہے'),
          findsOneWidget,
        );

        // 2. Switch to Hindi -> LTR + Devanagari Unicode preserved.
        await tester.ensureVisible(find.byKey(const Key('lyrics_gen_lang_hi')));
        await tester.tap(find.byKey(const Key('lyrics_gen_lang_hi')));
        await tester.pump();
        await tester.ensureVisible(
          find.byKey(const Key('lyrics_gen_submit_button')),
        );
        await tester.tap(find.byKey(const Key('lyrics_gen_submit_button')));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Directionality>(
                find.byKey(const Key('lyrics_gen_result_directionality')),
              )
              .textDirection,
          equals(TextDirection.ltr),
        );
        expect(
          find.textContaining('रात की खामोशी में तेरी याद आती है'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'surfaces unsupported language backend error and renders RTL LyricsLineWidget',
      (WidgetTester tester) async {
        final repo = _MultilingualFakeRepo(
          onGenerate: (_) async => throw const NetworkException(
            'Unsupported language requested.',
            statusCode: 400,
          ),
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        await tester.pumpWidget(_wrapScreen(provider));
        await tester.enterText(
          find.byKey(const Key('lyrics_gen_theme_input')),
          'Desert stars',
        );
        await tester.ensureVisible(
          find.byKey(const Key('lyrics_gen_submit_button')),
        );
        await tester.tap(find.byKey(const Key('lyrics_gen_submit_button')));
        await tester.pumpAndSettle();

        expect(find.text('Invalid Generation Request'), findsOneWidget);
        expect(find.text('Unsupported language requested.'), findsOneWidget);

        // Verify LyricsLineWidget respects per-line RTL directionality cleanly.
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: LyricsLineWidget(
                line: LyricsLineModel(
                  startTimeMs: 0,
                  endTimeMs: 4000,
                  text: 'في سكون الليل أسمع همس الرياح',
                ),
                textDirection: TextDirection.rtl,
              ),
            ),
          ),
        );
        final lineText = tester.widget<Text>(
          find.text('في سكون الليل أسمع همس الرياح'),
        );
        expect(lineText.textAlign, equals(TextAlign.right));
      },
    );
  });
}
