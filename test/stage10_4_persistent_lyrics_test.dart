import 'dart:io';

import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_language_preferences_service.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:flutter_test/flutter_test.dart';

class _PersistentFakeLyricsRepository extends LyricsRepository {
  final Map<String, LyricsModel> persistedByKey = <String, LyricsModel>{};
  int generateCalls = 0;
  int fetchCalls = 0;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    fetchCalls++;
    for (final entry in persistedByKey.entries) {
      if (entry.key.startsWith('$trackId|')) {
        return entry.value;
      }
    }
    return null;
  }

  @override
  Future<LyricsModel?> getLyricsVariantForTrack({
    required String trackId,
    required String displayLanguage,
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    fetchCalls++;
    return persistedByKey['$trackId|$displayLanguage'];
  }

  @override
  Future<LyricsGenerationResultModel> generateOriginalLyrics({
    required LyricsGenerationRequestModel request,
    required String accessToken,
  }) async {
    generateCalls++;
    final trackId = request.trackContext?.trackId ?? 'trk_unknown';
    final displayLang = request.displayLanguage ?? request.language;
    final sourceLang = request.sourceLanguage ?? displayLang;
    final result = LyricsGenerationResultModel(
      status: LyricsGenerationStatus.generated,
      title: 'Saved Song',
      sourceLanguage: sourceLang,
      displayLanguage: displayLang,
      lyricsSource: 'ai_generated',
      lyricsType: 'original',
      fromPersistentStorage: false,
      genre: 'Indie',
      mood: 'Nostalgic',
      language: displayLang,
      languageCode: displayLang,
      sections: <GeneratedLyricsSectionModel>[
        GeneratedLyricsSectionModel(
          sectionType: 'verse',
          title: 'Verse 1',
          lines: <GeneratedLyricsLineModel>[
            GeneratedLyricsLineModel(text: 'Persisted line in $displayLang'),
          ],
        ),
      ],
    );
    // Simulate backend saving into MongoDB so subsequent loads hit persistence.
    final saved = LyricsModel(
      lyricsId: 'lyr_saved_$displayLang',
      trackId: trackId,
      language: MusicLanguage.fromCode(displayLang),
      sourceLanguage: sourceLang,
      displayLanguage: displayLang,
      isAiGenerated: true,
      sourceLabel: 'Cadence AI Original',
      lyricsSource: 'ai_generated',
      lyricsType: 'original',
      fromPersistentStorage: true,
      lines: <LyricsLineModel>[
        const LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: '[Verse 1]'),
        LyricsLineModel(
          startTimeMs: 0,
          endTimeMs: 0,
          text: 'Persisted line in $displayLang',
        ),
      ],
    );
    persistedByKey['$trackId|$displayLang'] = saved;
    return result;
  }
}

void main() {
  group('Stage 10.4 — Flutter Persistent Lyrics & Restart Continuity', () {
    test('parses persistent storage metadata on LyricsModel and LyricsGenerationResultModel', () {
      final model = LyricsModel.fromMap(<String, dynamic>{
        'lyricsId': 'lyr_10_4',
        'trackId': 'trk_1',
        'language': 'roman_ur',
        'sourceLanguage': 'hi',
        'displayLanguage': 'roman_ur',
        'lyricsSource': 'ai_generated',
        'lyricsType': 'original',
        'isAiGenerated': true,
        'fromPersistentStorage': true,
        'lines': <Map<String, dynamic>>[
          <String, dynamic>{
            'startTimeMs': 0,
            'endTimeMs': 0,
            'text': 'Dil ki baat sun le',
          },
        ],
      });

      expect(model.sourceLanguage, equals('hi'));
      expect(model.displayLanguage, equals('roman_ur'));
      expect(model.lyricsSource, equals('ai_generated'));
      expect(model.lyricsType, equals('original'));
      expect(model.fromPersistentStorage, isTrue);
      expect(model.language, equals(MusicLanguage.romanUrdu));
    });

    test('reloads saved lyrics after simulated app restart without calling Groq again', () async {
      final tempDir = await Directory.systemTemp.createTemp('cadence_10_4_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final prefsFile = '${tempDir.path}${Platform.pathSeparator}prefs.json';
      final sharedRepo = _PersistentFakeLyricsRepository();

      const track = TrackModel(
        id: 'trk_restart_1',
        title: 'रात की खामोशी',
        artistId: 'a1',
        artistName: 'Singer',
        audioUrl: 'https://cdn.example.com/hi.mp3',
        language: MusicLanguage.hindi,
      );

      // Session 1: Generate lyrics once and persist language override.
      final provider1 = LyricsProvider(
        repository: sharedRepo,
        languagePreferencesService: LyricsLanguagePreferencesService(
          explicitStorageFilePath: prefsFile,
        ),
        readAccessToken: () async => 'jwt-token',
      );
      await provider1.setDisplayLanguageOverride(
        trackId: track.id,
        languageCode: 'roman_ur',
      );
      final generated = await provider1.generateLyricsForTrack(track);
      expect(generated, isNotNull);
      expect(sharedRepo.generateCalls, equals(1));
      expect(provider1.lastLyricsFromPersistentStorage, isFalse);

      // Session 2 (simulated app restart): New LyricsProvider loads saved lyrics directly!
      final provider2 = LyricsProvider(
        repository: sharedRepo,
        languagePreferencesService: LyricsLanguagePreferencesService(
          explicitStorageFilePath: prefsFile,
        ),
        readAccessToken: () async => 'jwt-token',
      );
      await provider2.loadLyricsForTrack(track);

      expect(provider2.hasLyrics, isTrue);
      expect(provider2.lastLyricsFromPersistentStorage, isTrue);
      expect(provider2.lyrics?.displayLanguage, equals('roman_ur'));
      expect(provider2.lyrics?.sourceLanguage, equals('hi'));
      // Zero additional AI generation requests on restart!
      expect(sharedRepo.generateCalls, equals(1));
    });
  });
}
