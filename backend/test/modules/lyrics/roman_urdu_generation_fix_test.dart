import 'dart:async';

import 'package:cadence_ai_backend/backend.dart';
import 'package:test/test.dart';

class _InMemoryLyricsVariantStore
    implements LyricsRepository, LyricsVariantPersistenceRepository {
  final List<LyricsRecord> docs = <LyricsRecord>[];

  @override
  Future<LyricsRecord?> findUserLyrics({
    required String trackId,
    required String userId,
  }) async => null;

  @override
  Future<LyricsRecord?> findCanonicalLyrics(String trackId) async {
    final matches = docs
        .where((d) => d.trackId == trackId && !d.isPersonalVersion)
        .toList();
    if (matches.isEmpty) return null;
    matches.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return matches.first;
  }

  @override
  Future<LyricsRecord> saveLyricsVersion(LyricsRecord record) async {
    docs.add(record);
    return record;
  }

  @override
  Future<List<LyricsRecord>> listUserVersions({
    required String trackId,
    required String userId,
  }) async => const <LyricsRecord>[];

  @override
  Future<LyricsRecord?> findByLyricsId(String lyricsId) async => null;

  @override
  Future<LyricsRecord?> updatePersonalVersion(LyricsRecord record) async =>
      null;

  @override
  Future<LyricsRecord?> renamePersonalVersion({
    required String lyricsId,
    required String ownerId,
    required String versionName,
    required DateTime updatedAt,
  }) async => null;

  @override
  Future<bool> deletePersonalVersion({
    required String lyricsId,
    required String ownerId,
  }) async => false;

  @override
  Future<LyricsRecord?> findPersistentVariant({
    required String trackId,
    String? trackFingerprint,
    required String displayLanguage,
    String lyricsType = 'original',
    String lyricsSource = 'ai_generated',
  }) async {
    final normLang = displayLanguage.trim().toLowerCase();
    for (final d in docs) {
      if (d.isPersonalVersion) continue;
      if (d.trackId == trackId &&
          d.effectiveDisplayLanguage == normLang &&
          d.effectiveLyricsType == lyricsType &&
          d.effectiveLyricsSource == lyricsSource) {
        return d;
      }
    }
    return null;
  }

  @override
  Future<List<LyricsRecord>> listTrackVariants({
    required String trackId,
    String? trackFingerprint,
  }) async => docs
      .where((d) => !d.isPersonalVersion && d.trackId == trackId)
      .toList(growable: false);

  @override
  Future<LyricsRecord> upsertPersistentVariant(LyricsRecord record) async {
    docs.removeWhere((d) => d.variantKey == record.variantKey);
    docs.add(record);
    return record;
  }
}

class _CapturingPythonGateway implements PythonLyricsGateway {
  _CapturingPythonGateway(this._handler);

  final Future<Map<String, dynamic>> Function(
    PythonLyricsGenerationRequest req,
  )
  _handler;
  final List<PythonLyricsGenerationRequest> captured =
      <PythonLyricsGenerationRequest>[];

  @override
  bool get isConfigured => true;

  @override
  Future<Map<String, dynamic>> generateLyrics(
    PythonLyricsGenerationRequest request,
  ) async {
    captured.add(request);
    return _handler(request);
  }

  @override
  Future<Map<String, dynamic>> identifyLyrics(PythonLyricsRequest request) =>
      throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> translateLyrics(
    PythonLyricsTranslationRequest request,
  ) => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> transliterateLyrics(
    PythonTransliterationRequest request,
  ) => throw UnimplementedError();
}

void main() {
  group('Roman Urdu AI Lyrics Backend Integrity', () {
    test(
      'preserves roman_ur through Python payload and keeps en and roman_ur variants separate',
      () async {
        final store = _InMemoryLyricsVariantStore();
        final gateway = _CapturingPythonGateway((req) async {
          final lang = req.displayLanguage ?? req.language ?? 'en';
          if (lang == 'roman_ur') {
            return <String, dynamic>{
              'status': 'generated',
              'title': 'Raat Ki Roshni',
              'lyrics': '[Verse 1]\nRaat ki khamoshi mein dil ki baat sun',
              'sections': <Map<String, dynamic>>[
                <String, dynamic>{
                  'section_type': 'verse',
                  'title': 'Verse 1',
                  'lines': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'text': 'Raat ki khamoshi mein dil ki baat sun',
                    },
                  ],
                },
              ],
              'display_language': 'roman_ur',
              'source_language': 'roman_ur',
              'language_code': 'roman_ur',
              'language': 'Roman Urdu',
              'script': 'Roman Urdu',
              'text_direction': 'ltr',
              'genre': 'Pop',
              'mood': 'Energetic',
              'provider': 'groq',
              'model': 'openai/gpt-oss-120b',
            };
          }
          return <String, dynamic>{
            'status': 'generated',
            'title': 'Midnight Lights',
            'lyrics': '[Verse 1]\nWalking through the neon city lights',
            'sections': <Map<String, dynamic>>[
              <String, dynamic>{
                'section_type': 'verse',
                'title': 'Verse 1',
                'lines': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'text': 'Walking through the neon city lights',
                  },
                ],
              },
            ],
            'display_language': 'en',
            'source_language': 'en',
            'language_code': 'en',
            'language': 'English',
            'script': 'Latin',
            'text_direction': 'ltr',
            'genre': 'Pop',
            'mood': 'Energetic',
            'provider': 'groq',
            'model': 'openai/gpt-oss-120b',
          };
        });

        final service = LyricsService(
          store,
          pythonLyricsGateway: gateway,
          variantRepository: store,
        );

        // 1. Generate English first.
        final enRes = await service.generateLyrics(
          body: <String, dynamic>{
            'trackId': 'trk_amp',
            'displayLanguage': 'en',
            'language': 'en',
            'trackContext': <String, dynamic>{
              'trackId': 'trk_amp',
              'title': '01 Amplifier',
              'artist': 'Imran Khan',
            },
            'autoAnalyze': true,
          },
        );
        expect(enRes['display_language'], equals('en'));

        // 2. Generate Roman Urdu for the exact same track.
        final urRes = await service.generateLyrics(
          body: <String, dynamic>{
            'trackId': 'trk_amp',
            'displayLanguage': 'roman_ur',
            'language': 'roman_ur',
            'trackContext': <String, dynamic>{
              'trackId': 'trk_amp',
              'title': '01 Amplifier',
              'artist': 'Imran Khan',
            },
            'autoAnalyze': true,
          },
        );
        expect(urRes['display_language'], equals('roman_ur'));
        expect(urRes['lyrics'], contains('Raat ki khamoshi'));
        expect(gateway.captured.length, equals(2));
        expect(
          gateway.captured[1].toPythonPayload()['display_language'],
          equals('roman_ur'),
        );
        expect(
          gateway.captured[1].toPythonPayload()['language'],
          equals('roman_ur'),
        );

        // 3. Both variants coexist in MongoDB without overwriting each other.
        expect(store.docs.length, equals(2));
        final fetchedRoman = await service.getTrackLyrics(
          trackId: 'trk_amp',
          displayLanguage: 'roman_ur',
        );
        expect(fetchedRoman['displayLanguage'], equals('roman_ur'));
        final fetchedEn = await service.getTrackLyrics(
          trackId: 'trk_amp',
          displayLanguage: 'en',
        );
        expect(fetchedEn['displayLanguage'], equals('en'));
      },
    );

    test(
      'rejects and does NOT persist English output returned for a roman_ur request',
      () async {
        final store = _InMemoryLyricsVariantStore();
        final gateway = _CapturingPythonGateway((req) async {
          return <String, dynamic>{
            'status': 'generated',
            'title': 'Wrong English',
            'lyrics': '[Verse 1]\nGeneric English pop verse',
            'sections': <Map<String, dynamic>>[
              <String, dynamic>{
                'section_type': 'verse',
                'title': 'Verse 1',
                'lines': <Map<String, dynamic>>[
                  <String, dynamic>{'text': 'Generic English pop verse'},
                ],
              },
            ],
            'display_language': 'en',
            'language_code': 'en',
            'language': 'English',
          };
        });

        final service = LyricsService(
          store,
          pythonLyricsGateway: gateway,
          variantRepository: store,
        );

        final res = await service.generateLyrics(
          body: <String, dynamic>{
            'trackId': 'trk_amp_mismatch',
            'displayLanguage': 'roman_ur',
            'trackContext': <String, dynamic>{
              'trackId': 'trk_amp_mismatch',
              'title': '01 Amplifier',
              'artist': 'Imran Khan',
            },
            'autoAnalyze': true,
          },
        );

        expect(res['status'], equals('generation_failed'));
        expect(res['lyrics'], isNull);
        expect(res['display_language'], equals('roman_ur'));
        expect(store.docs, isEmpty);
      },
    );

    test(
      'getTrackLyrics with displayLanguage=roman_ur does NOT silently return saved English variant',
      () async {
        final store = _InMemoryLyricsVariantStore();
        final now = DateTime.now().toUtc();
        store.docs.add(
          LyricsRecord(
            lyricsId: 'lyr_en_1',
            trackId: 'trk_only_en',
            variantKey: 'trk_only_en|en|original|ai_generated',
            language: 'en',
            sourceLanguage: 'en',
            displayLanguage: 'en',
            isAiGenerated: true,
            lyricsSource: 'ai_generated',
            lyricsType: 'original',
            lines: const <LyricsLineRecord>[
              LyricsLineRecord(
                startTimeMs: 0,
                endTimeMs: 0,
                text: 'English only line',
              ),
            ],
            createdAt: now,
            updatedAt: now,
          ),
        );

        final service = LyricsService(store, variantRepository: store);

        await expectLater(
          () => service.getTrackLyrics(
            trackId: 'trk_only_en',
            displayLanguage: 'roman_ur',
          ),
          throwsA(isA<NotFoundException>()),
        );
      },
    );

    test(
      'concurrent requests for different languages do not share responses',
      () async {
        final store = _InMemoryLyricsVariantStore();
        final enEnteredGateway = Completer<void>();
        final romanEnteredGateway = Completer<void>();
        final enCompleter = Completer<Map<String, dynamic>>();
        final romanCompleter = Completer<Map<String, dynamic>>();

        final gateway = _CapturingPythonGateway((req) {
          final lang = req.displayLanguage ?? req.language;
          if (lang == 'roman_ur') {
            if (!romanEnteredGateway.isCompleted) {
              romanEnteredGateway.complete();
            }
            return romanCompleter.future;
          }
          if (!enEnteredGateway.isCompleted) {
            enEnteredGateway.complete();
          }
          return enCompleter.future;
        });

        final service = LyricsService(
          store,
          pythonLyricsGateway: gateway,
          variantRepository: store,
        );

        final fEn = service.generateLyrics(
          body: <String, dynamic>{
            'trackId': 'trk_concurrent',
            'displayLanguage': 'en',
            'trackContext': <String, dynamic>{
              'trackId': 'trk_concurrent',
              'title': '01 Amplifier',
              'artist': 'Imran Khan',
            },
            'autoAnalyze': true,
          },
        );
        final fRoman = service.generateLyrics(
          body: <String, dynamic>{
            'trackId': 'trk_concurrent',
            'displayLanguage': 'roman_ur',
            'trackContext': <String, dynamic>{
              'trackId': 'trk_concurrent',
              'title': '01 Amplifier',
              'artist': 'Imran Khan',
            },
            'autoAnalyze': true,
          },
        );

        // Deterministically wait until both independent language requests have
        // entered the Python gateway concurrently before completing them.
        await Future.wait<void>(<Future<void>>[
          enEnteredGateway.future,
          romanEnteredGateway.future,
        ]);

        expect(gateway.captured.length, equals(2));

        romanCompleter.complete(<String, dynamic>{
          'status': 'generated',
          'title': 'Dil Ka Safar',
          'lyrics': '[Verse 1]\nRaat ki khamoshi mein dil ki baat hai',
          'sections': <Map<String, dynamic>>[
            <String, dynamic>{
              'section_type': 'verse',
              'title': 'Verse 1',
              'lines': <Map<String, dynamic>>[
                <String, dynamic>{
                  'text': 'Raat ki khamoshi mein dil ki baat hai',
                },
              ],
            },
          ],
          'display_language': 'roman_ur',
          'language_code': 'roman_ur',
          'language': 'Roman Urdu',
        });
        enCompleter.complete(<String, dynamic>{
          'status': 'generated',
          'title': 'Midnight Road',
          'lyrics': '[Verse 1]\nNeon lights glowing on the midnight road',
          'sections': <Map<String, dynamic>>[
            <String, dynamic>{
              'section_type': 'verse',
              'title': 'Verse 1',
              'lines': <Map<String, dynamic>>[
                <String, dynamic>{
                  'text': 'Neon lights glowing on the midnight road',
                },
              ],
            },
          ],
          'display_language': 'en',
          'language_code': 'en',
          'language': 'English',
        });

        final results = await Future.wait<Map<String, dynamic>>([fEn, fRoman]);
        expect(results[0]['display_language'], equals('en'));
        expect(results[0]['lyrics'], contains('Neon lights glowing'));
        expect(results[1]['display_language'], equals('roman_ur'));
        expect(results[1]['lyrics'], contains('Raat ki khamoshi'));
      },
    );
  });
}
