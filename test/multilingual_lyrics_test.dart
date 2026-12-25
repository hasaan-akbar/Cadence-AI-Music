import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/ai_lyrics_generator_screen.dart';
import 'package:cadence_ai/features/lyrics/widgets/lyrics_line_widget.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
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

Widget _wrapScreen(LyricsProvider provider, {TrackModel? track}) {
  return ChangeNotifierProvider<LyricsProvider>.value(
    value: provider,
    child: MaterialApp(home: AiLyricsGeneratorScreen(track: track)),
  );
}

void main() {
  group('Stage 4 Flutter Multilingual Lyrics & RTL Support', () {
    testWidgets(
      'auto-detects Urdu track language and renders RTL generated lyrics without manual form',
      (WidgetTester tester) async {
        final repo = _MultilingualFakeRepo(
          onGenerate: (req) async => LyricsGenerationResultModel(
            status: LyricsGenerationStatus.generated,
            title: 'دوریاں',
            lyrics: '[Verse 1]\nرات کی خاموشی میں تیری یاد آئی ہے',
            genre: req.genre,
            mood: req.mood,
            languageCode: req.language,
            language: 'Urdu',
            nativeLanguageName: 'اردو',
            script: 'Urdu',
            textDirection: 'rtl',
          ),
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );
        const urduTrack = TrackModel(
          id: 'trk_ur_rtl',
          title: 'رات کی خاموشی',
          artistId: 'a1',
          artistName: 'Artist',
          audioUrl: 'https://cdn.example.com/ur.mp3',
          language: MusicLanguage.urdu,
        );

        await tester.pumpWidget(_wrapScreen(provider, track: urduTrack));
        await tester.pumpAndSettle();

        expect(repo.lastRequest?.isAutoAnalyze, isTrue);
        expect(repo.lastRequest?.language, equals('ur'));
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

        const urduTrack = TrackModel(
          id: 'trk_ur',
          title: 'دوریاں',
          artistId: 'a1',
          artistName: 'Artist',
          audioUrl: 'https://cdn.example.com/ur.mp3',
          language: MusicLanguage.urdu,
        );
        const hindiTrack = TrackModel(
          id: 'trk_hi',
          title: 'दूरियाँ',
          artistId: 'a2',
          artistName: 'Artist',
          audioUrl: 'https://cdn.example.com/hi.mp3',
          language: MusicLanguage.hindi,
        );

        // 1. Generate in Urdu -> RTL + Urdu Unicode preserved.
        await tester.pumpWidget(_wrapScreen(provider, track: urduTrack));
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
        await tester.pumpWidget(_wrapScreen(provider, track: hindiTrack));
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

        const track = TrackModel(
          id: 'trk_err',
          title: 'Desert stars',
          artistId: 'a1',
          artistName: 'Artist',
          audioUrl: 'https://cdn.example.com/d.mp3',
        );
        await tester.pumpWidget(_wrapScreen(provider, track: track));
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
