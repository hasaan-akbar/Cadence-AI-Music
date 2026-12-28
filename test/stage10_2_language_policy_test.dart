import 'dart:io';

import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_language_preferences_service.dart';
import 'package:cadence_ai/features/lyrics/services/track_lyrics_context_analyzer.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Stage 10.2 — Language Registry & RTL/LTR Direction', () {
    test('supports all 12 required languages with accurate codes and RTL/LTR flags', () {
      const requiredCodes = <String>[
        'en',
        'ur',
        'roman_ur',
        'hi',
        'pa',
        'ps',
        'ar',
        'es',
        'fr',
        'de',
        'tr',
        'pt',
      ];
      for (final code in requiredCodes) {
        final lang = MusicLanguage.tryFromCode(code);
        expect(lang, isNotNull, reason: 'Expected $code to be supported');
        expect(lang!.code, equals(code));
      }

      // Pashto, Urdu, Arabic are RTL; Roman Urdu and English are LTR.
      expect(MusicLanguage.pashto.isRtl, isTrue);
      expect(MusicLanguage.urdu.isRtl, isTrue);
      expect(MusicLanguage.arabic.isRtl, isTrue);
      expect(MusicLanguage.romanUrdu.isRtl, isFalse);
      expect(MusicLanguage.english.isRtl, isFalse);
      expect(MusicLanguage.hindi.isRtl, isFalse);

      // Unknown code returns null in tryFromCode, while fromCode stays backward-compatible.
      expect(MusicLanguage.tryFromCode('xx_unknown'), isNull);
      expect(MusicLanguage.fromCode('xx_unknown'), equals(MusicLanguage.english));
    });
  });

  group('Stage 10.2 — Display-Language Policy & Automatic Detection', () {
    test('maps source languages to default display languages deterministically', () {
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('en'), equals('en'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('hi'), equals('roman_ur'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('pa'), equals('roman_ur'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('ur'), equals('roman_ur'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('ps'), equals('ps'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('ar'), equals('ar'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('es'), equals('es'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('fr'), equals('fr'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('de'), equals('de'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('tr'), equals('tr'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('pt'), equals('pt'));
      expect(TrackLyricsContextAnalyzer.defaultDisplayLanguageFor('invalid'), isNull);
    });

    test('detects English, Hindi, Punjabi, Urdu, Pashto, and Roman Urdu accurately', () {
      const hindiTrack = TrackModel(
        id: 'trk_hi',
        title: 'रात की खामोशी',
        artistId: 'a1',
        artistName: 'Singer',
        audioUrl: 'https://cdn.example.com/hi.mp3',
      );
      final hiRes = TrackLyricsContextAnalyzer.detectLanguage(hindiTrack);
      expect(hiRes.sourceLanguage, equals('hi'));
      expect(hiRes.displayLanguage, equals('roman_ur'));
      expect(hiRes.isDisplayRtl, isFalse);

      const punjabiTrack = TrackModel(
        id: 'trk_pa',
        title: 'ਰਾਤ ਦੀ ਚੁੱਪ',
        artistId: 'a2',
        artistName: 'Singer',
        audioUrl: 'https://cdn.example.com/pa.mp3',
      );
      final paRes = TrackLyricsContextAnalyzer.detectLanguage(punjabiTrack);
      expect(paRes.sourceLanguage, equals('pa'));
      expect(paRes.displayLanguage, equals('roman_ur'));

      const pashtoTrack = TrackModel(
        id: 'trk_ps',
        title: 'د شپې په خاموشۍ کې ستا یادونه',
        artistId: 'a3',
        artistName: 'Singer',
        audioUrl: 'https://cdn.example.com/ps.mp3',
      );
      final psRes = TrackLyricsContextAnalyzer.detectLanguage(pashtoTrack);
      expect(psRes.sourceLanguage, equals('ps'));
      expect(psRes.displayLanguage, equals('ps'));
      expect(psRes.isDisplayRtl, isTrue);

      const urduTrack = TrackModel(
        id: 'trk_ur',
        title: 'رات کی خاموشی',
        artistId: 'a4',
        artistName: 'Singer',
        audioUrl: 'https://cdn.example.com/ur.mp3',
      );
      final urRes = TrackLyricsContextAnalyzer.detectLanguage(urduTrack);
      expect(urRes.sourceLanguage, equals('ur'));
      expect(urRes.displayLanguage, equals('roman_ur'));
      expect(urRes.isDisplayRtl, isFalse);

      const englishTrack = TrackModel(
        id: 'trk_en',
        title: 'Midnight Rain',
        artistId: 'a5',
        artistName: 'Band',
        audioUrl: 'https://cdn.example.com/en.mp3',
      );
      final enRes = TrackLyricsContextAnalyzer.detectLanguage(englishTrack);
      expect(enRes.sourceLanguage, equals('en'));
      expect(enRes.displayLanguage, equals('en'));
      expect(enRes.isDisplayRtl, isFalse);
    });

    test('returns uncertain instead of silently falling back to English & ignores artist-only clues', () {
      // Artist name has Urdu script, but title is ambiguous Latin — must NOT rely on artist alone.
      const artistOnlyTrack = TrackModel(
        id: 'trk_ambig',
        title: 'Zara',
        artistId: 'a6',
        artistName: 'عاطف اسلم',
        audioUrl: 'https://cdn.example.com/zara.mp3',
      );
      final res = TrackLyricsContextAnalyzer.detectLanguage(artistOnlyTrack);
      expect(res.status, equals(LanguageDetectionStatus.uncertain));
      expect(res.needsUserSelection, isTrue);
      expect(res.displayLanguage, isNull);
    });
  });

  group('Stage 10.2 — User Override Priority & Persistence Across Restarts', () {
    test('preserves source/display separation, persists overrides across restarts, and avoids redundant rebuilds', () async {
      final tempDir = await Directory.systemTemp.createTemp('cadence_lang_prefs_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final prefsFile = '${tempDir.path}${Platform.pathSeparator}prefs.json';

      const hindiTrack = TrackModel(
        id: 'trk_persist_hi',
        title: 'रात की खामोशी',
        artistId: 'a1',
        artistName: 'Artist',
        audioUrl: 'https://cdn.example.com/hi.mp3',
        language: MusicLanguage.hindi,
      );

      final provider1 = LyricsProvider(
        languagePreferencesService: LyricsLanguagePreferencesService(
          explicitStorageFilePath: prefsFile,
        ),
      );
      var notifyCount = 0;
      provider1.addListener(() => notifyCount++);

      // First resolve: hi -> roman_ur.
      final initial = provider1.resolveLanguageForTrack(hindiTrack);
      expect(initial.sourceLanguage, equals('hi'));
      expect(initial.displayLanguage, equals('roman_ur'));
      expect(notifyCount, equals(1));

      // Resolving the exact same track again must NOT trigger redundant rebuilds.
      provider1.resolveLanguageForTrack(hindiTrack);
      expect(notifyCount, equals(1));

      // User overrides display language to 'hi' (Devanagari) without overwriting sourceLanguage.
      await provider1.setDisplayLanguageOverride(
        trackId: hindiTrack.id,
        languageCode: 'hi',
      );
      expect(provider1.sourceLanguageCode, equals('hi'));
      expect(provider1.displayLanguageCode, equals('hi'));
      expect(provider1.languageResolution?.isUserOverride, isTrue);

      // Simulate app restart with a brand-new LyricsProvider reading the same storage file.
      final provider2 = LyricsProvider(
        languagePreferencesService: LyricsLanguagePreferencesService(
          explicitStorageFilePath: prefsFile,
        ),
      );
      await provider2.loadLanguagePreferences();
      final restored = provider2.resolveLanguageForTrack(hindiTrack);
      expect(restored.sourceLanguage, equals('hi'));
      expect(restored.displayLanguage, equals('hi'));
      expect(restored.isUserOverride, isTrue);

      // Clearing override reverts back to automatic default (hi -> roman_ur).
      await provider2.clearDisplayLanguageOverride(hindiTrack.id);
      expect(provider2.sourceLanguageCode, equals('hi'));
      expect(provider2.displayLanguageCode, equals('roman_ur'));
      expect(provider2.languageResolution?.isUserOverride, isFalse);
    });
  });
}
