import 'dart:async';
import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryTranslationStore
    implements
        LyricsRepository,
        LyricsVariantPersistenceRepository,
        SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final List<LyricsRecord> docs = <LyricsRecord>[];

  @override
  Future<LyricsRecord?> findUserLyrics({
    required String trackId,
    required String userId,
  }) async {
    final matches = docs
        .where((d) => d.trackId == trackId && d.ownerId == userId)
        .toList();
    if (matches.isEmpty) return null;
    matches.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return matches.first;
  }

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
  }) async => docs
      .where((d) => d.trackId == trackId && d.ownerId == userId)
      .toList(growable: false);

  @override
  Future<LyricsRecord?> findByLyricsId(String lyricsId) async {
    for (final d in docs) {
      if (d.lyricsId == lyricsId) return d;
    }
    return null;
  }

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
      final idMatches =
          d.trackId == trackId ||
          (trackFingerprint != null &&
              trackFingerprint.isNotEmpty &&
              d.trackFingerprint == trackFingerprint);
      if (idMatches &&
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
  }) async {
    return docs
        .where(
          (d) =>
              !d.isPersonalVersion &&
              (d.trackId == trackId ||
                  (trackFingerprint != null &&
                      trackFingerprint.isNotEmpty &&
                      d.trackFingerprint == trackFingerprint)),
        )
        .toList(growable: false);
  }

  @override
  Future<LyricsRecord> upsertPersistentVariant(LyricsRecord record) async {
    final idx = docs.indexWhere(
      (d) => !d.isPersonalVersion && d.variantKey == record.variantKey,
    );
    if (idx >= 0) {
      docs[idx] = record;
      return record;
    }
    docs.add(record);
    return record;
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

class _CountingTranslationGateway implements PythonLyricsGateway {
  int translateCalls = 0;
  Duration delay = Duration.zero;
  bool shouldFail = false;

  @override
  bool get isConfigured => true;

  @override
  Future<Map<String, dynamic>> identifyLyrics(
    PythonLyricsRequest request,
  ) async => <String, dynamic>{'status': 'not_found'};

  @override
  Future<Map<String, dynamic>> generateLyrics(
    PythonLyricsGenerationRequest request,
  ) async => <String, dynamic>{'status': 'provider_unavailable'};

  @override
  Future<Map<String, dynamic>> transliterateLyrics(
    PythonTransliterationRequest request,
  ) async => <String, dynamic>{'status': 'transliterated'};

  @override
  Future<Map<String, dynamic>> translateLyrics(
    PythonLyricsTranslationRequest request,
  ) async {
    translateCalls++;
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (shouldFail) {
      return <String, dynamic>{
        'status': 'provider_unavailable',
        'message': 'Groq translation provider temporarily unavailable.',
      };
    }

    final target = request.targetLanguage;
    final translatedSections = request.sections
        .map(
          (s) => <String, dynamic>{
            'section_type': s['section_type'] ?? 'verse',
            'title': s['title'] ?? 'Verse 1',
            'lines': ((s['lines'] as List?) ?? const <dynamic>[])
                .map(
                  (line) => <String, dynamic>{
                    'text': '[$target] ${(line as Map)['text']}',
                  },
                )
                .toList(growable: false),
          },
        )
        .toList(growable: false);

    return <String, dynamic>{
      'status': 'translated',
      'source_language': request.sourceLanguage,
      'display_language': target,
      'is_translation': true,
      'translation_of': request.sourceVariantId,
      'lyrics_type': 'translation',
      'lyrics_source': request.lyricsSource,
      'sections': translatedSections,
      'lyrics': translatedSections
          .map(
            (s) =>
                '[${s['title']}]\n${(s['lines'] as List).map((l) => (l as Map)['text']).join('\n')}',
          )
          .join('\n\n'),
      'structure': translatedSections
          .map((s) => s['title'] as String)
          .toList(growable: false),
      'language': target,
      'script': target == 'ps' || target == 'ur' ? 'Arabic' : 'Latin',
      'text_direction': target == 'ps' || target == 'ur' ? 'rtl' : 'ltr',
      'provider': 'groq',
      'model': 'openai/gpt-oss-120b',
    };
  }
}

void main() {
  const security = SecurityConfig(
    jwtSecret: 'stage_10_5_translation_test_jwt_secret_32chars_min',
    accessTokenExpiry: '15m',
    refreshTokenExpiry: '30d',
    corsAllowedOrigins: <String>['*'],
  );

  late _InMemoryTranslationStore store;
  late _CountingTranslationGateway gateway;
  late Handler handler;
  late String userAToken;
  late String userBToken;

  LyricsRecord seedOriginalAiRecord() {
    final now = DateTime.utc(2026, 6, 1);
    final fp = TrackIdentityHelper.computeFingerprint(
      title: 'Chaand Raat',
      artist: 'Cadence Studio',
    );
    final variantKey = TrackIdentityHelper.buildVariantKey(
      trackIdentity: 'trk-song-105',
      displayLanguage: 'roman_ur',
      lyricsType: 'original',
      lyricsSource: 'ai_generated',
    );
    final record = LyricsRecord(
      lyricsId: 'lyr-orig-roman-ur',
      trackId: 'trk-song-105',
      variantKey: variantKey,
      trackFingerprint: fp,
      trackTitle: 'Chaand Raat',
      artist: 'Cadence Studio',
      language: 'roman_ur',
      sourceLanguage: 'ur',
      displayLanguage: 'roman_ur',
      isAiGenerated: true,
      lyricsSource: 'ai_generated',
      lyricsType: 'original',
      sections: const <LyricsSectionRecord>[
        LyricsSectionRecord(
          sectionType: 'verse',
          title: 'Verse 1',
          lines: <LyricsSectionLineRecord>[
            LyricsSectionLineRecord(text: 'Raat ke saaye mein chaand chamke'),
            LyricsSectionLineRecord(text: 'Dil mein teri yaad har pal dhadke'),
          ],
        ),
        LyricsSectionRecord(
          sectionType: 'chorus',
          title: 'Chorus',
          lines: <LyricsSectionLineRecord>[
            LyricsSectionLineRecord(text: 'Chalo saath mere is raat mein'),
          ],
        ),
      ],
      lines: const <LyricsLineRecord>[
        LyricsLineRecord(startTimeMs: 0, endTimeMs: 0, text: '[Verse 1]'),
        LyricsLineRecord(
          startTimeMs: 0,
          endTimeMs: 0,
          text: 'Raat ke saaye mein chaand chamke',
        ),
        LyricsLineRecord(
          startTimeMs: 0,
          endTimeMs: 0,
          text: 'Dil mein teri yaad har pal dhadke',
        ),
        LyricsLineRecord(startTimeMs: 0, endTimeMs: 0, text: '[Chorus]'),
        LyricsLineRecord(
          startTimeMs: 0,
          endTimeMs: 0,
          text: 'Chalo saath mere is raat mein',
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
    store.docs.add(record);
    return record;
  }

  setUp(() {
    store = _InMemoryTranslationStore();
    gateway = _CountingTranslationGateway();
    const config = AppConfig(
      environment: 'test',
      host: '127.0.0.1',
      port: 8080,
      mongodbUri: 'mongodb://127.0.0.1:27017',
      mongodbDatabase: 'cadence_ai_test',
      gridFsBucketName: 'cadence_media_test',
      security: security,
      email: EmailConfig(
        host: '',
        port: 587,
        username: '',
        password: '',
        fromAddress: '',
      ),
    );
    final jwt = JwtTokenService(security);
    final now = DateTime.now().toUtc();
    for (final entry in <String, String>{
      'user-a': 'sess-a',
      'user-b': 'sess-b',
    }.entries) {
      store.users[entry.key] = AuthUserRecord(
        userId: entry.key,
        email: '${entry.key}@cadence.ai',
        displayName: entry.key,
        role: 'listener',
        accountStatus: 'active',
      );
      store.sessions[entry.value] = AuthSessionRecord(
        sessionId: entry.value,
        userId: entry.key,
        revoked: false,
        expiresAt: now.add(const Duration(hours: 1)),
      );
    }
    userAToken = jwt.issueAccessToken(
      userId: 'user-a',
      sessionId: 'sess-a',
      role: 'listener',
    );
    userBToken = jwt.issueAccessToken(
      userId: 'user-b',
      sessionId: 'sess-b',
      role: 'listener',
    );

    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
      verifyActiveSession: true,
    );
    final service = LyricsService(store, pythonLyricsGateway: gateway);
    final routes = LyricsRoutes(
      sessionService: sessionService,
      controller: LyricsController(
        service: service,
        sessionService: sessionService,
      ),
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        lyricsRouter: routes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  Future<Response> postTranslate(
    Map<String, dynamic> body, {
    String? token,
  }) async {
    return handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/lyrics/translate'),
        headers: <String, String>{
          'content-type': 'application/json',
          if (token != null) 'authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      ),
    );
  }

  test('cache miss translates, persists independently, and cache hit makes zero Python calls', () async {
    seedOriginalAiRecord();

    // First call: cache miss -> calls Python and persists
    final firstRes = await postTranslate(
      <String, dynamic>{
        'track_id': 'trk-song-105',
        'source_variant_id': 'lyr-orig-roman-ur',
        'target_language': 'en',
      },
      token: userAToken,
    );
    expect(firstRes.statusCode, 200);
    final firstData =
        (jsonDecode(await firstRes.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(firstData['status'], 'translated');
    expect(firstData['cached'], isFalse);
    expect(firstData['is_translation'], isTrue);
    expect(firstData['translation_of'], 'lyr-orig-roman-ur');
    expect(firstData['source_language'], 'ur');
    expect(firstData['display_language'], 'en');
    expect(gateway.translateCalls, 1);

    // Second call: cache hit -> zero Python calls
    final secondRes = await postTranslate(
      <String, dynamic>{
        'track_id': 'trk-song-105',
        'source_variant_id': 'lyr-orig-roman-ur',
        'target_language': 'en',
      },
      token: userAToken,
    );
    expect(secondRes.statusCode, 200);
    final secondData =
        (jsonDecode(await secondRes.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(secondData['cached'], isTrue);
    expect(secondData['fromPersistentStorage'], isTrue);
    expect(gateway.translateCalls, 1);

    // Original record remains completely intact in MongoDB
    final original = await store.findByLyricsId('lyr-orig-roman-ur');
    expect(original, isNotNull);
    expect(original!.effectiveDisplayLanguage, 'roman_ur');
    expect(original.isTranslation, isFalse);
  });

  test('multiple target languages coexist independently without overwriting each other', () async {
    seedOriginalAiRecord();

    for (final lang in <String>['en', 'ps', 'ur']) {
      final res = await postTranslate(
        <String, dynamic>{
          'track_id': 'trk-song-105',
          'source_variant_id': 'lyr-orig-roman-ur',
          'target_language': lang,
        },
        token: userAToken,
      );
      expect(res.statusCode, 200);
    }

    expect(gateway.translateCalls, 3);
    final variants = await store.listTrackVariants(trackId: 'trk-song-105');
    // 1 original + 3 independent translations
    expect(variants.length, 4);
    expect(
      variants.map((v) => v.effectiveDisplayLanguage).toSet(),
      equals(<String>{'roman_ur', 'en', 'ps', 'ur'}),
    );
  });

  test('copyrighted LRCLIB lyrics are rejected with 403 and zero Python calls', () async {
    final now = DateTime.utc(2026, 6, 1);
    store.docs.add(
      LyricsRecord(
        lyricsId: 'lyr-lrclib-1',
        trackId: 'trk-commercial',
        language: 'en',
        sourceLanguage: 'en',
        displayLanguage: 'en',
        isAiGenerated: false,
        lyricsSource: 'lrclib',
        lyricsType: 'canonical',
        lines: const <LyricsLineRecord>[
          LyricsLineRecord(startTimeMs: 0, endTimeMs: 3000, text: 'Commercial lyric'),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );

    final res = await postTranslate(
      <String, dynamic>{
        'track_id': 'trk-commercial',
        'source_variant_id': 'lyr-lrclib-1',
        'target_language': 'es',
      },
      token: userAToken,
    );
    expect(res.statusCode, 403);
    expect(gateway.translateCalls, 0);
  });

  test('private personal lyrics owned by user A cannot be translated by user B', () async {
    final now = DateTime.utc(2026, 6, 1);
    store.docs.add(
      LyricsRecord(
        lyricsId: 'lyr-private-a',
        trackId: 'trk-private',
        ownerId: 'user-a',
        language: 'en',
        sourceLanguage: 'en',
        displayLanguage: 'en',
        lyricsSource: 'user_created',
        lyricsType: 'personal',
        lines: const <LyricsLineRecord>[
          LyricsLineRecord(startTimeMs: 0, endTimeMs: 0, text: 'My private verse'),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );

    final res = await postTranslate(
      <String, dynamic>{
        'track_id': 'trk-private',
        'source_variant_id': 'lyr-private-a',
        'target_language': 'fr',
      },
      token: userBToken,
    );
    expect(res.statusCode, 403);
    expect(gateway.translateCalls, 0);
  });

  test('concurrent translation requests for the same track & language deduplicate into one Python call', () async {
    seedOriginalAiRecord();
    gateway.delay = const Duration(milliseconds: 60);

    final results = await Future.wait<Response>(<Future<Response>>[
      postTranslate(
        <String, dynamic>{
          'track_id': 'trk-song-105',
          'source_variant_id': 'lyr-orig-roman-ur',
          'target_language': 'es',
        },
        token: userAToken,
      ),
      postTranslate(
        <String, dynamic>{
          'track_id': 'trk-song-105',
          'source_variant_id': 'lyr-orig-roman-ur',
          'target_language': 'es',
        },
        token: userAToken,
      ),
    ]);

    expect(results[0].statusCode, 200);
    expect(results[1].statusCode, 200);
    expect(gateway.translateCalls, 1);
    final esVariants = store.docs
        .where((d) => d.isTranslation && d.effectiveDisplayLanguage == 'es')
        .toList();
    expect(esVariants.length, 1);
  });

  test('translation failure preserves original lyrics and saves nothing incomplete', () async {
    seedOriginalAiRecord();
    gateway.shouldFail = true;

    final res = await postTranslate(
      <String, dynamic>{
        'track_id': 'trk-song-105',
        'source_variant_id': 'lyr-orig-roman-ur',
        'target_language': 'de',
      },
      token: userAToken,
    );
    expect(res.statusCode, 200);
    final data =
        (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(data['status'], 'provider_unavailable');
    expect(store.docs.length, 1);
    expect(store.docs.first.lyricsId, 'lyr-orig-roman-ur');
  });

  test('unsupported or same target language returns 400 without calling Python', () async {
    seedOriginalAiRecord();

    final invalidRes = await postTranslate(
      <String, dynamic>{
        'track_id': 'trk-song-105',
        'source_variant_id': 'lyr-orig-roman-ur',
        'target_language': 'klingon',
      },
      token: userAToken,
    );
    expect(invalidRes.statusCode, 400);

    final sameRes = await postTranslate(
      <String, dynamic>{
        'track_id': 'trk-song-105',
        'source_variant_id': 'lyr-orig-roman-ur',
        'target_language': 'roman_ur',
      },
      token: userAToken,
    );
    expect(sameRes.statusCode, 400);
    expect(gateway.translateCalls, 0);
  });
}
