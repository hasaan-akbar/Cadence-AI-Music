import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _Stage106InMemoryStore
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
  }) async => null;

  @override
  Future<LyricsRecord?> findCanonicalLyrics(String trackId) async {
    for (final d in docs) {
      if (d.trackId == trackId && !d.isPersonalVersion) return d;
    }
    return null;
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

class _Stage106TimestampGateway implements PythonLyricsGateway {
  int translateCalls = 0;
  PythonLyricsTranslationRequest? lastRequest;
  bool returnCorruptTimestamps = false;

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
    lastRequest = request;
    final target = request.targetLanguage;
    var hasTimed = false;

    final translatedSections = request.sections.map((s) {
      final lines = ((s['lines'] as List?) ?? const <dynamic>[]).map((raw) {
        final m = raw as Map;
        final start = m['start_time_ms'];
        final end = m['end_time_ms'];
        if (returnCorruptTimestamps) {
          return <String, dynamic>{
            'text': '[$target] ${m['text']}',
            'start_time_ms': -500,
            'end_time_ms': -100,
            'timestamp_source': 'estimated_from_original',
          };
        }
        if (start is num && start > 0) {
          hasTimed = true;
          return <String, dynamic>{
            'text': '[$target] ${m['text']}',
            'start_time_ms': start.toInt(),
            if (end is num && end > 0) 'end_time_ms': end.toInt(),
            'timestamp_source': 'estimated_from_original',
          };
        }
        return <String, dynamic>{
          'text': '[$target] ${m['text']}',
          'timestamp_source': 'unavailable',
        };
      }).toList(growable: false);
      return <String, dynamic>{
        'section_type': s['section_type'] ?? 'verse',
        'title': s['title'] ?? 'Verse 1',
        'lines': lines,
      };
    }).toList(growable: false);

    return <String, dynamic>{
      'status': 'translated',
      'source_language': request.sourceLanguage,
      'display_language': target,
      'is_translation': true,
      'translation_of': request.sourceVariantId,
      'lyrics_type': 'translation',
      'lyrics_source': 'ai_translation',
      'is_synchronized': hasTimed || returnCorruptTimestamps,
      'timing_status': (hasTimed || returnCorruptTimestamps)
          ? 'estimated_from_original'
          : 'unavailable',
      'timestamp_provenance': (hasTimed || returnCorruptTimestamps)
          ? 'estimated_from_original'
          : 'unavailable',
      'sections': translatedSections,
      'lyrics': 'Translated lyrics body',
      'structure': translatedSections
          .map((s) => s['title'] as String)
          .toList(growable: false),
      'language': target,
      'script': 'Latin',
      'text_direction': 'ltr',
      'provider': 'groq',
      'model': 'openai/gpt-oss-120b',
    };
  }
}

void main() {
  const security = SecurityConfig(
    jwtSecret: 'stage_10_6_timestamp_test_jwt_secret_32chars_min',
    accessTokenExpiry: '15m',
    refreshTokenExpiry: '30d',
    corsAllowedOrigins: <String>['*'],
  );

  late _Stage106InMemoryStore store;
  late _Stage106TimestampGateway gateway;
  late Handler handler;
  late String token;

  void seedTimedOriginalRecord() {
    final now = DateTime.utc(2026, 6, 10);
    store.docs.add(
      LyricsRecord(
        lyricsId: 'lyr-timed-orig',
        trackId: 'trk-106',
        variantKey: TrackIdentityHelper.buildVariantKey(
          trackIdentity: 'trk-106',
          displayLanguage: 'roman_ur',
          lyricsType: 'original',
          lyricsSource: 'ai_generated',
        ),
        language: 'roman_ur',
        sourceLanguage: 'ur',
        displayLanguage: 'roman_ur',
        isSynchronized: true,
        timingStatus: 'synced',
        timestampProvenance: 'original',
        isAiGenerated: true,
        lyricsSource: 'ai_generated',
        lyricsType: 'original',
        // Sections intentionally omit timestamps so we also verify enrichment from record.lines
        sections: const <LyricsSectionRecord>[
          LyricsSectionRecord(
            sectionType: 'verse',
            title: 'Verse 1',
            lines: <LyricsSectionLineRecord>[
              LyricsSectionLineRecord(text: 'Raat ke saaye mein chaand chamke'),
              LyricsSectionLineRecord(text: 'Dil mein teri yaad har pal dhadke'),
            ],
          ),
        ],
        lines: const <LyricsLineRecord>[
          LyricsLineRecord(startTimeMs: 0, endTimeMs: 0, text: '[Verse 1]'),
          LyricsLineRecord(
            startTimeMs: 10000,
            endTimeMs: 14500,
            text: 'Raat ke saaye mein chaand chamke',
          ),
          LyricsLineRecord(
            startTimeMs: 15000,
            endTimeMs: 19500,
            text: 'Dil mein teri yaad har pal dhadke',
          ),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  setUp(() {
    store = _Stage106InMemoryStore();
    gateway = _Stage106TimestampGateway();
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
    store.users['usr-1'] = const AuthUserRecord(
      userId: 'usr-1',
      email: 'u1@cadence.ai',
      displayName: 'User 1',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses-1'] = AuthSessionRecord(
      sessionId: 'ses-1',
      userId: 'usr-1',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    token = jwt.issueAccessToken(
      userId: 'usr-1',
      sessionId: 'ses-1',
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

  Future<Response> postTranslate(Map<String, dynamic> body) async {
    return handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/lyrics/translate'),
        headers: <String, String>{
          'content-type': 'application/json',
          'authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      ),
    );
  }

  test('persists estimated timestamps from timed original and serves them on cache hit', () async {
    seedTimedOriginalRecord();

    // Cache miss -> enriches sections from record.lines, calls Python, persists timestamps
    final firstRes = await postTranslate(<String, dynamic>{
      'track_id': 'trk-106',
      'source_variant_id': 'lyr-timed-orig',
      'target_language': 'en',
    });
    expect(firstRes.statusCode, 200);
    final firstData =
        (jsonDecode(await firstRes.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(firstData['cached'], isFalse);
    expect(firstData['isSynchronized'], isTrue);
    expect(firstData['timingStatus'], 'estimated_from_original');
    expect(firstData['timestampProvenance'], 'estimated_from_original');

    final lines = firstData['lines'] as List<dynamic>;
    // Header line is untimed (0, 0); lyric lines carry projected timestamps
    expect((lines[0] as Map)['startTimeMs'], 0);
    expect((lines[1] as Map)['startTimeMs'], 10000);
    expect((lines[1] as Map)['endTimeMs'], 14500);
    expect((lines[1] as Map)['timestampSource'], 'estimated_from_original');
    expect((lines[2] as Map)['startTimeMs'], 15000);
    expect(gateway.translateCalls, 1);

    // Cache hit -> returns persisted estimated timestamps with zero Python calls
    final secondRes = await postTranslate(<String, dynamic>{
      'track_id': 'trk-106',
      'source_variant_id': 'lyr-timed-orig',
      'target_language': 'en',
    });
    expect(secondRes.statusCode, 200);
    final secondData =
        (jsonDecode(await secondRes.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(secondData['cached'], isTrue);
    expect(secondData['isSynchronized'], isTrue);
    expect(secondData['timestampProvenance'], 'estimated_from_original');
    expect(gateway.translateCalls, 1);

    // Original record remains completely unmodified
    final orig = await store.findByLyricsId('lyr-timed-orig');
    expect(orig!.timestampProvenance, 'original');
    expect(orig.isTranslation, isFalse);
  });

  test('rejects invalid negative or inverted client-supplied timestamps with 400', () async {
    final negRes = await postTranslate(<String, dynamic>{
      'track_id': 'trk-supplied',
      'source_language': 'en',
      'target_language': 'es',
      'lyrics_source': 'user_supplied',
      'sections': <Map<String, dynamic>>[
        <String, dynamic>{
          'section_type': 'verse',
          'title': 'Verse 1',
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{'text': 'Line 1', 'start_time_ms': -50},
          ],
        },
      ],
    });
    expect(negRes.statusCode, 400);

    final invRes = await postTranslate(<String, dynamic>{
      'track_id': 'trk-supplied',
      'source_language': 'en',
      'target_language': 'es',
      'lyrics_source': 'user_supplied',
      'sections': <Map<String, dynamic>>[
        <String, dynamic>{
          'section_type': 'verse',
          'title': 'Verse 1',
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'text': 'Line 1',
              'start_time_ms': 9000,
              'end_time_ms': 4000,
            },
          ],
        },
      ],
    });
    expect(invRes.statusCode, 400);
    expect(gateway.translateCalls, 0);
  });

  test('sanitizes corrupt upstream timestamps to unavailable rather than persisting invalid timing', () async {
    seedTimedOriginalRecord();
    gateway.returnCorruptTimestamps = true;

    final res = await postTranslate(<String, dynamic>{
      'track_id': 'trk-106',
      'source_variant_id': 'lyr-timed-orig',
      'target_language': 'fr',
    });
    expect(res.statusCode, 200);
    final data =
        (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(data['isSynchronized'], isFalse);
    expect(data['timingStatus'], 'unavailable');
    expect(data['timestampProvenance'], 'unavailable');
    final lines = data['lines'] as List<dynamic>;
    expect((lines[1] as Map)['startTimeMs'], 0);
  });
}
