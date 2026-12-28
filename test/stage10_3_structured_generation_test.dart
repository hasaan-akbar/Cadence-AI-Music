import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/services/track_lyrics_context_analyzer.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Stage 10.3 — Flutter Structured Multilingual Generation Models', () {
    test('serializes sourceLanguage, displayLanguage, and generationType accurately', () {
      const hindiTrack = TrackModel(
        id: 'trk_hi_10_3',
        title: 'रात की खामोशी',
        artistId: 'a1',
        artistName: 'Vocalist',
        audioUrl: 'https://cdn.example.com/hi.mp3',
        durationSeconds: 195,
        language: MusicLanguage.hindi,
      );

      final request = TrackLyricsContextAnalyzer.buildRequest(hindiTrack);
      final payload = request.toApiPayload();

      expect(payload['sourceLanguage'], equals('hi'));
      expect(payload['displayLanguage'], equals('roman_ur'));
      expect(payload['generationType'], equals('original'));
      expect(payload['autoAnalyze'], isTrue);
      expect(payload['trackContext'], isA<Map<String, dynamic>>());
    });

    test('parses structured multilingual sections and converts to LyricsModel cleanly', () {
      final result = LyricsGenerationResultModel.fromMap(<String, dynamic>{
        'status': 'generated',
        'title': 'Yaadon Ka Safar',
        'source_language': 'hi',
        'display_language': 'roman_ur',
        'lyrics_type': 'original',
        'genre': 'Indie',
        'mood': 'Nostalgic',
        'language_code': 'roman_ur',
        'language': 'Roman Urdu',
        'script': 'Roman Urdu',
        'text_direction': 'ltr',
        'provider': 'groq',
        'model': 'openai/gpt-oss-120b',
        'sections': <Map<String, dynamic>>[
          <String, dynamic>{
            'section_type': 'intro',
            'title': 'Intro',
            'lines': <Map<String, dynamic>>[
              <String, dynamic>{'text': 'Halki si hawa mein teri yaad hai'},
            ],
          },
          <String, dynamic>{
            'section_type': 'verse',
            'title': 'Verse 1',
            'lines': <Map<String, dynamic>>[
              <String, dynamic>{'text': 'Raat ki khamoshi mein sitare bolte hain'},
              <String, dynamic>{'text': 'Dil ke sab raaz haule se kholte hain'},
            ],
          },
          <String, dynamic>{
            'section_type': 'chorus',
            'title': 'Chorus',
            'lines': <Map<String, dynamic>>[
              <String, dynamic>{'text': 'Faaslon ke paar bhi tera saath hai'},
            ],
          },
        ],
      });

      expect(result.hasGeneratedLyrics, isTrue);
      expect(result.hasStructuredSections, isTrue);
      expect(result.effectiveSourceLanguage, equals('hi'));
      expect(result.effectiveDisplayLanguage, equals('roman_ur'));
      expect(result.lyricsType, equals('original'));
      expect(result.sections.length, equals(3));
      expect(result.sections[0].sectionType, equals('intro'));
      expect(result.sections[1].lines.length, equals(2));
      expect(result.lyrics, contains('[Verse 1]'));

      final model = result.toLyricsModel(trackId: 'trk_hi_10_3');
      expect(model, isNotNull);
      expect(model!.trackId, equals('trk_hi_10_3'));
      expect(model.isAiGenerated, isTrue);
      expect(model.language, equals(MusicLanguage.romanUrdu));
      expect(model.lines.first.text, equals('[Intro]'));
    });

    test('handles backward-compatible flat lyrics and rejects invalid/empty sections safely', () {
      final legacy = LyricsGenerationResultModel.fromMap(<String, dynamic>{
        'status': 'generated',
        'title': 'Legacy Song',
        'lyrics': '[Verse 1]\nLine one\n\n[Chorus]\nLine two',
        'genre': 'Pop',
        'mood': 'Emotional',
        'language_code': 'en',
        'language': 'English',
      });
      expect(legacy.hasGeneratedLyrics, isTrue);
      expect(legacy.hasStructuredSections, isFalse);
      expect(legacy.effectiveDisplayLanguage, equals('en'));

      final invalid = LyricsGenerationResultModel.fromMap(<String, dynamic>{
        'status': 'generated',
        'title': 'Broken',
        'sections': <Map<String, dynamic>>[
          <String, dynamic>{
            'section_type': 'verse',
            'title': 'Verse 1',
            'lines': <Map<String, dynamic>>[
              <String, dynamic>{'text': '   '},
            ],
          },
        ],
      });
      expect(invalid.sections, isEmpty);
      expect(invalid.hasGeneratedLyrics, isFalse);
      expect(invalid.toLyricsModel(trackId: 'trk_bad'), isNull);
    });
  });
}
