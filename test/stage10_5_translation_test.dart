import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/features/lyrics/widgets/lyrics_line_widget.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Stage105FakeLyricsRepository extends LyricsRepository {
  _Stage105FakeLyricsRepository({
    required this.initialLyrics,
    this.translatedResponses = const <String, LyricsModel>{},
    this.errorToThrow,
  });

  final LyricsModel initialLyrics;
  final Map<String, LyricsModel> translatedResponses;
  Object? errorToThrow;

  int translateCallCount = 0;
  Map<String, dynamic>? lastTranslatePayload;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    return initialLyrics;
  }

  @override
  Future<LyricsModel> translateLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    translateCallCount++;
    lastTranslatePayload = payload;
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    final target = payload['target_language'] as String;
    final found = translatedResponses[target];
    if (found != null) return found;
    return LyricsModel(
      lyricsId: 'trans-$target',
      trackId: initialLyrics.trackId,
      language: MusicLanguage.fromCode(target),
      sourceLanguage: initialLyrics.sourceLanguage ?? initialLyrics.language.code,
      displayLanguage: target,
      isTranslation: true,
      translationOf: initialLyrics.lyricsId,
      lyricsSource: 'ai_translation',
      lyricsType: 'translation',
      fromPersistentStorage: true,
      lines: <LyricsLineModel>[
        LyricsLineModel(
          startTimeMs: 0,
          endTimeMs: 0,
          text: '[$target] Translated verse line',
        ),
      ],
    );
  }
}

LyricsModel _sampleAiRomanUrduLyrics() {
  return const LyricsModel(
    lyricsId: 'lyr-orig-105',
    trackId: 'trk-105',
    language: MusicLanguage.romanUrdu,
    sourceLanguage: 'ur',
    displayLanguage: 'roman_ur',
    isAiGenerated: true,
    lyricsSource: 'ai_generated',
    lyricsType: 'original',
    lines: <LyricsLineModel>[
      LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: '[Verse 1]'),
      LyricsLineModel(
        startTimeMs: 0,
        endTimeMs: 0,
        text: 'Raat ke saaye mein chaand chamke',
      ),
      LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: '[Chorus]'),
      LyricsLineModel(
        startTimeMs: 0,
        endTimeMs: 0,
        text: 'Chalo saath mere is raat mein',
      ),
    ],
  );
}

void main() {
  group('Stage 10.5 — Flutter Multilingual Lyrics Translation', () {
    test('LyricsModel.fromMap parses structured translation fields and sections', () {
      final model = LyricsModel.fromMap(<String, dynamic>{
        'lyricsId': 'lyr-tr-ps',
        'trackId': 'trk-105',
        'source_language': 'ur',
        'display_language': 'ps',
        'is_translation': true,
        'translation_of': 'lyr-orig-105',
        'lyrics_source': 'ai_translation',
        'lyrics_type': 'translation',
        'cached': true,
        'sections': <Map<String, dynamic>>[
          <String, dynamic>{
            'section_type': 'verse',
            'title': 'Verse 1',
            'lines': <Map<String, dynamic>>[
              <String, dynamic>{'text': 'د شپې په سیوري کې سپوږمۍ مسکا کوي'},
            ],
          },
        ],
      });

      expect(model.isTranslation, isTrue);
      expect(model.translationOf, 'lyr-orig-105');
      expect(model.sourceLanguage, 'ur');
      expect(model.displayLanguage, 'ps');
      expect(model.language, MusicLanguage.pashto);
      expect(model.language.isRtl, isTrue);
      expect(model.fromPersistentStorage, isTrue);
      expect(model.lines.length, 2);
      expect(model.lines[0].text, '[Verse 1]');
    });

    test('provider translates eligible lyrics, switches back to original, and does not disturb playback', () async {
      final pashtoVariant = const LyricsModel(
        lyricsId: 'lyr-tr-ps',
        trackId: 'trk-105',
        language: MusicLanguage.pashto,
        sourceLanguage: 'ur',
        displayLanguage: 'ps',
        isTranslation: true,
        translationOf: 'lyr-orig-105',
        lyricsSource: 'ai_translation',
        lyricsType: 'translation',
        fromPersistentStorage: true,
        lines: <LyricsLineModel>[
          LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: '[Verse 1]'),
          LyricsLineModel(
            startTimeMs: 0,
            endTimeMs: 0,
            text: 'د شپې په سیوري کې سپوږمۍ مسکا کوي',
          ),
        ],
      );

      final repo = _Stage105FakeLyricsRepository(
        initialLyrics: _sampleAiRomanUrduLyrics(),
        translatedResponses: <String, LyricsModel>{'ps': pashtoVariant},
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      addTearDown(provider.dispose);

      await provider.loadLyrics('trk-105');
      provider.onPlaybackStatusChanged(PlaybackStatus.playing);
      provider.syncToPosition(const Duration(seconds: 42));

      expect(provider.canTranslateCurrentLyrics, isTrue);
      expect(provider.isShowingTranslatedVariant, isFalse);

      final translated = await provider.translateCurrentLyrics('ps');
      expect(translated, isNotNull);
      expect(repo.translateCallCount, 1);
      expect(repo.lastTranslatePayload?['track_id'], 'trk-105');
      expect(repo.lastTranslatePayload?['source_variant_id'], 'lyr-orig-105');
      expect(repo.lastTranslatePayload?['source_language'], 'ur');
      expect(repo.lastTranslatePayload?['target_language'], 'ps');
      expect((repo.lastTranslatePayload?['sections'] as List).length, 2);

      // Viewing Pashto translated variant (RTL) while playback continues uninterrupted
      expect(provider.isShowingTranslatedVariant, isTrue);
      expect(provider.lyrics?.language, MusicLanguage.pashto);
      expect(provider.lyrics?.language.isRtl, isTrue);
      expect(provider.lastLyricsFromPersistentStorage, isTrue);
      expect(provider.playbackStatus, PlaybackStatus.playing);

      // Switch back to original immediately without any extra network call
      provider.switchBackToOriginalLyrics();
      expect(repo.translateCallCount, 1);
      expect(provider.isShowingTranslatedVariant, isFalse);
      expect(provider.lyrics?.lyricsId, 'lyr-orig-105');
      expect(provider.lyrics?.language, MusicLanguage.romanUrdu);
      expect(provider.lyrics?.language.isRtl, isFalse);
    });

    test('ineligible LRCLIB lyrics cannot be translated and make zero API calls', () async {
      final repo = _Stage105FakeLyricsRepository(
        initialLyrics: const LyricsModel(
          lyricsId: 'lyr-lrclib',
          trackId: 'trk-lrclib',
          language: MusicLanguage.english,
          isAiGenerated: false,
          lyricsSource: 'lrclib',
          lyricsType: 'canonical',
          lines: <LyricsLineModel>[
            LyricsLineModel(
              startTimeMs: 0,
              endTimeMs: 3000,
              text: 'Licensed third-party line',
            ),
          ],
        ),
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      addTearDown(provider.dispose);

      await provider.loadLyrics('trk-lrclib');
      expect(provider.canTranslateCurrentLyrics, isFalse);

      final result = await provider.translateCurrentLyrics('es');
      expect(result, isNull);
      expect(repo.translateCallCount, 0);
      expect(provider.lyricsTranslationError, isNotNull);
    });

    test('translation failure preserves original lyrics unchanged', () async {
      final repo = _Stage105FakeLyricsRepository(
        initialLyrics: _sampleAiRomanUrduLyrics(),
        errorToThrow: const NetworkException(
          'Translation provider temporarily unavailable.',
          statusCode: 503,
        ),
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      addTearDown(provider.dispose);

      await provider.loadLyrics('trk-105');
      final result = await provider.translateCurrentLyrics('en');
      expect(result, isNull);
      expect(provider.lyrics?.lyricsId, 'lyr-orig-105');
      expect(provider.isShowingTranslatedVariant, isFalse);
      expect(
        provider.lyricsTranslationError,
        'Translation provider temporarily unavailable.',
      );
    });

    testWidgets('Translate button opens target-language picker, translates to Pashto (RTL), and switches back to Original', (
      WidgetTester tester,
    ) async {
      final pashtoVariant = const LyricsModel(
        lyricsId: 'lyr-tr-ps',
        trackId: 'trk-105',
        language: MusicLanguage.pashto,
        sourceLanguage: 'ur',
        displayLanguage: 'ps',
        isTranslation: true,
        translationOf: 'lyr-orig-105',
        lyricsSource: 'ai_translation',
        lyricsType: 'translation',
        lines: <LyricsLineModel>[
          LyricsLineModel(
            startTimeMs: 0,
            endTimeMs: 0,
            text: 'د شپې په سیوري کې سپوږمۍ مسکا کوي',
          ),
        ],
      );
      final repo = _Stage105FakeLyricsRepository(
        initialLyrics: _sampleAiRomanUrduLyrics(),
        translatedResponses: <String, LyricsModel>{'ps': pashtoVariant},
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: SynchronizedLyricsScreen(trackId: 'trk-105'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Translate button -> opens target-language picker sheet
      await tester.tap(find.byKey(const Key('lyrics_translate_toggle')));
      await tester.pumpAndSettle();
      expect(find.text('Translate Lyrics'), findsOneWidget);

      // Select Pashto
      final pashtoTile = find.byKey(const Key('translate_option_ps'));
      await tester.scrollUntilVisible(
        pashtoTile,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(pashtoTile);
      await tester.pumpAndSettle();
      await tester.tap(pashtoTile);
      await tester.pumpAndSettle();

      expect(find.text('د شپې په سیوري کې سپوږمۍ مسکا کوي'), findsOneWidget);
      final lineWidget = tester.widget<LyricsLineWidget>(
        find.byKey(const Key('lyrics_line_0')),
      );
      expect(lineWidget.textDirection, TextDirection.rtl);

      // Tap Original chip to restore original Roman Urdu (LTR)
      await tester.tap(find.byKey(const Key('lyrics_switch_original_button')));
      await tester.pumpAndSettle();

      expect(find.text('Raat ke saaye mein chaand chamke'), findsOneWidget);
      final restoredLine = tester.widget<LyricsLineWidget>(
        find.byKey(const Key('lyrics_line_0')),
      );
      expect(restoredLine.textDirection, TextDirection.ltr);
    });
  });
}
