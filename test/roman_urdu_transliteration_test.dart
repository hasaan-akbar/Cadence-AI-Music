import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_transliteration_models.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/ai_lyrics_generator_screen.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Stage5FakeLyricsRepository extends LyricsRepository {
  _Stage5FakeLyricsRepository({
    this.storedLyrics,
    this.onGenerate,
    this.onTransliterate,
  });

  final LyricsModel? storedLyrics;
  final Future<LyricsGenerationResultModel> Function(
    LyricsGenerationRequestModel request,
  )?
  onGenerate;
  final Future<LyricsTransliterationResultModel> Function(
    LyricsTransliterationRequestModel request,
  )?
  onTransliterate;

  int transliterateCalls = 0;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async => storedLyrics;

  @override
  Future<LyricsGenerationResultModel> generateOriginalLyrics({
    required LyricsGenerationRequestModel request,
    required String accessToken,
  }) => onGenerate!(request);

  @override
  Future<LyricsTransliterationResultModel> transliterateText({
    required LyricsTransliterationRequestModel request,
    required String accessToken,
  }) {
    transliterateCalls++;
    return onTransliterate!(request);
  }
}

void main() {
  group('Stage 5 Flutter Roman Urdu & Transliteration', () {
    testWidgets(
      'AI Lyrics Generator toggles Urdu (RTL) <-> Roman Urdu (LTR), caches result, and hides toggle for English',
      (WidgetTester tester) async {
        final repo = _Stage5FakeLyricsRepository(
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
              title: 'City Lights',
              lyrics: '[Verse 1]\nMidnight glows across the glass',
              genre: 'Pop',
              mood: 'Emotional',
              languageCode: 'en',
              language: 'English',
              script: 'Latin',
              textDirection: 'ltr',
            );
          },
          onTransliterate: (req) async => LyricsTransliterationResultModel(
            originalText: req.text,
            transliteratedText:
                '[Verse 1]\nraat ki khamoshi mein teri yaad aayi hai',
            sourceScript: 'Urdu',
            targetScript: 'Roman Urdu',
            sourceDirection: 'rtl',
            targetDirection: 'ltr',
          ),
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        const urduTrack = TrackModel(
          id: 'trk_ur_roman',
          title: 'رات کی خاموشی',
          artistId: 'a1',
          artistName: 'Artist',
          audioUrl: 'https://cdn.example.com/ur.mp3',
          language: MusicLanguage.urdu,
        );
        const englishTrack = TrackModel(
          id: 'trk_en_roman',
          title: 'Night Sky',
          artistId: 'a2',
          artistName: 'Artist',
          audioUrl: 'https://cdn.example.com/en.mp3',
          language: MusicLanguage.english,
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: AiLyricsGeneratorScreen(track: urduTrack),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Auto-generated Urdu lyrics -> toggle appears and starts in RTL Urdu.
        expect(find.byKey(const Key('lyrics_gen_toggle_urdu')), findsOneWidget);
        expect(find.byKey(const Key('lyrics_gen_toggle_roman')), findsOneWidget);
        expect(
          tester
              .widget<Directionality>(
                find.byKey(const Key('lyrics_gen_result_directionality')),
              )
              .textDirection,
          equals(TextDirection.rtl),
        );

        // 2. Switch to Roman Urdu -> LTR, original Urdu preserved.
        await tester.ensureVisible(
          find.byKey(const Key('lyrics_gen_toggle_roman')),
        );
        await tester.tap(find.byKey(const Key('lyrics_gen_toggle_roman')));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('raat ki khamoshi mein teri yaad aayi hai'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Directionality>(
                find.byKey(const Key('lyrics_gen_result_directionality')),
              )
              .textDirection,
          equals(TextDirection.ltr),
        );
        expect(
          provider.generatedLyrics!.lyrics,
          contains('رات کی خاموشی'),
        );
        expect(repo.transliterateCalls, equals(1));

        // 3. Toggle back to Urdu and back to Roman Urdu -> cached (no extra call).
        await tester.tap(find.byKey(const Key('lyrics_gen_toggle_urdu')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('lyrics_gen_toggle_roman')));
        await tester.pump();
        expect(repo.transliterateCalls, equals(1));

        // 4. Switch to English track -> Roman Urdu toggle must NOT appear.
        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: AiLyricsGeneratorScreen(track: englishTrack),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('lyrics_gen_toggle_roman')), findsNothing);
      },
    );

    testWidgets(
      'Synchronized Urdu lyrics switch preserves LRC timestamps, active highlight, and original text',
      (WidgetTester tester) async {
        final urduModel = LyricsModel(
          lyricsId: 'lyr_ur_sync',
          trackId: 'trk_ur_1',
          language: MusicLanguage.urdu,
          isSynchronized: true,
          lines: const <LyricsLineModel>[
            LyricsLineModel(
              startTimeMs: 0,
              endTimeMs: 5000,
              text: 'رات کی خاموشی میں تیری یاد آئی ہے',
            ),
            LyricsLineModel(
              startTimeMs: 5000,
              endTimeMs: 10000,
              text: 'فاصلوں کے پار بھی یہ روشنی جگمگائی ہے',
            ),
          ],
        );
        final repo = _Stage5FakeLyricsRepository(
          storedLyrics: urduModel,
          onTransliterate: (req) async => LyricsTransliterationResultModel(
            originalText: req.text,
            transliteratedText:
                'raat ki khamoshi mein teri yaad aayi hai\n'
                'faaslon ke paar bhi yeh roshni jagmagayi hai',
            sourceScript: 'Urdu',
            targetScript: 'Roman Urdu',
          ),
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        await provider.loadLyrics(
          'trk_ur_1',
          initialPosition: const Duration(milliseconds: 6200),
        );
        expect(provider.activeLineIndex, equals(1));

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_ur_1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Urdu toggle chips visible ('اردو' & 'Roman Urdu').
        expect(find.text('اردو'), findsOneWidget);
        expect(find.text('Roman Urdu'), findsOneWidget);

        await tester.tap(find.byKey(const Key('lyrics_mode_roman')));
        await tester.pumpAndSettle();

        expect(
          find.text('raat ki khamoshi mein teri yaad aayi hai'),
          findsOneWidget,
        );
        // Active line index and original LRC timestamps remain completely untouched!
        expect(provider.activeLineIndex, equals(1));
        expect(provider.lyrics!.lines[0].startTimeMs, equals(0));
        expect(provider.lyrics!.lines[1].startTimeMs, equals(5000));
        expect(
          provider.lyrics!.lines[0].text,
          equals('رات کی خاموشی میں تیری یاد آئی ہے'),
        );
      },
    );

    test(
      'preserves original Urdu lyrics when transliteration fails or is loading',
      () async {
        final completer = Completer<LyricsTransliterationResultModel>();
        final repo = _Stage5FakeLyricsRepository(
          onGenerate: (_) async => const LyricsGenerationResultModel(
            status: LyricsGenerationStatus.generated,
            title: 'دوریاں',
            lyrics: 'رات کی خاموشی',
            genre: 'Pop',
            mood: 'Emotional',
            languageCode: 'ur',
            language: 'Urdu',
            script: 'Urdu',
            textDirection: 'rtl',
          ),
          onTransliterate: (_) => completer.future,
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        await provider.generateOriginalLyrics(
          const LyricsGenerationRequestModel(theme: 'Night', language: 'ur'),
        );

        final pending = provider.setGeneratedRomanUrduMode(true);
        expect(provider.isTransliterating, isTrue);

        completer.completeError(
          const NetworkException('Transliteration service unavailable', statusCode: 503),
        );
        await pending;

        expect(provider.isTransliterating, isFalse);
        expect(provider.showGeneratedRomanUrdu, isFalse);
        expect(provider.transliterationErrorMessage, contains('unavailable'));
        expect(provider.generatedLyrics!.lyrics, equals('رات کی خاموشی'));
      },
    );
  });
}
