import 'dart:async';
import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryVariantStore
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
      final existing = docs[idx];
      final updated = LyricsRecord(
        lyricsId: existing.lyricsId,
        trackId: record.trackId,
        ownerId: null,
        variantKey: record.variantKey,
        trackFingerprint: record.trackFingerprint,
        trackTitle: record.trackTitle,
        artist: record.artist,
        album: record.album,
        language: record.effectiveDisplayLanguage,
        sourceLanguage: record.effectiveSourceLanguage,
        displayLanguage: record.effectiveDisplayLanguage,
        isAiGenerated: record.isAiGenerated,
        sourceLabel: record.sourceLabel,
        lyricsSource: record.effectiveLyricsSource,
        lyricsType: record.effectiveLyricsType,
        generationProvider: record.generationProvider,
        generationModel: record.generationModel,
        genre: record.genre,
        mood: record.mood,
        script: record.script,
        textDirection: record.textDirection,
        sections: record.sections,
        lyricsText: record.lyricsText,
        structure: record.structure,
        status: record.status,
        lines: record.lines,
        versionNumber: existing.versionNumber + 1,
        createdAt: existing.createdAt,
        updatedAt: record.updatedAt,
      );
      docs[idx] = updated;
      return updated;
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

class _CountingFakeGateway implements PythonLyricsGateway {
  _CountingFakeGateway({required this.onGenerate});

  final Future<Map<String, dynamic>> Function(
    PythonLyricsGenerationRequest request,
  )
  onGenerate;
  int generateCalls = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<Map<String, dynamic>> generateLyrics(
    PythonLyricsGenerationRequest request,
  ) {
    generateCalls++;
    return onGenerate(request);
  }

  @override
  Future<Map<String, dynamic>> identifyLyrics(PythonLyricsRequest request) async {
    return <String, dynamic>{
      'track_id': request.trackId,
      'status': 'found',
      'lyrics_text': 'LRCLIB lyrics line',
    };
  }

  @override
  Future<Map<String, dynamic>> translateLyrics(
    PythonLyricsTranslationRequest request,
  ) async => <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> transliterateLyrics(
    PythonTransliterationRequest request,
  ) async => <String, dynamic>{};
}

void main() {
  const security = SecurityConfig(
    jwtSecret: 'stage_10_4_persistent_lyrics_test_jwt_secret_32chars',
    accessTokenExpiry: '15m',
    refreshTokenExpiry: '30d',
    corsAllowedOrigins: <String>['*'],
  );

  late _InMemoryVariantStore store;
  late String token;

  Handler buildHandler(PythonLyricsGateway gateway) {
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
    return ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        lyricsRouter: routes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  }

  setUp(() {
    store = _InMemoryVariantStore();
    store.users['usr_1'] = const AuthUserRecord(
      userId: 'usr_1',
      email: 'listener@cadence.ai',
      displayName: 'Listener',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses_1'] = AuthSessionRecord(
      sessionId: 'ses_1',
      userId: 'usr_1',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    token = JwtTokenService(security).issueAccessToken(
      userId: 'usr_1',
      sessionId: 'ses_1',
      role: 'listener',
    );
  });

  group('Stage 10.4 — Track Fingerprinting & Identity', () {
    test('produces deterministic fingerprints and rejects title-only or temp IDs', () {
      expect(TrackIdentityHelper.isStableTrackId('trk_123'), isTrue);
      expect(TrackIdentityHelper.isStableTrackId('temp_999'), isFalse);
      expect(TrackIdentityHelper.isStableTrackId('session_abc'), isFalse);

      // Title alone must NOT produce a fingerprint.
      expect(
        TrackIdentityHelper.computeFingerprint(title: 'Midnight Rain'),
        isNull,
      );

      final fp1 = TrackIdentityHelper.computeFingerprint(
        title: 'Midnight Rain!',
        artist: 'Nova  Pulse',
        durationSeconds: 192,
      );
      final fp2 = TrackIdentityHelper.computeFingerprint(
        title: 'midnight rain',
        artist: 'nova pulse',
        durationSeconds: 191,
      );
      final fpOtherArtist = TrackIdentityHelper.computeFingerprint(
        title: 'Midnight Rain',
        artist: 'Different Artist',
        durationSeconds: 192,
      );

      expect(fp1, isNotNull);
      expect(fp1, equals(fp2));
      expect(fp1, isNot(equals(fpOtherArtist)));
    });
  });

  group('Stage 10.4 — Persistent Cache Hit/Miss, Multi-Variant & Concurrency', () {
    test('persists on cache miss and serves cache hit without calling Groq again', () async {
      final gateway = _CountingFakeGateway(
        onGenerate: (req) async => <String, dynamic>{
          'status': 'generated',
          'title': 'Raat Ki Khamoshi',
          'source_language': req.sourceLanguage ?? 'ur',
          'display_language': req.displayLanguage ?? 'roman_ur',
          'lyrics_type': 'original',
          'language_code': req.displayLanguage ?? 'roman_ur',
          'language': 'Roman Urdu',
          'script': 'Roman Urdu',
          'text_direction': 'ltr',
          'provider': 'groq',
          'model': 'openai/gpt-oss-120b',
          'sections': <Map<String, dynamic>>[
            <String, dynamic>{
              'section_type': 'verse',
              'title': 'Verse 1',
              'lines': <Map<String, dynamic>>[
                <String, dynamic>{'text': 'Raat ki khamoshi mein teri yaad aayi hai'},
              ],
            },
          ],
          'lyrics': '[Verse 1]\nRaat ki khamoshi mein teri yaad aayi hai',
          'structure': <String>['Verse 1'],
        },
      );
      final handler = buildHandler(gateway);

      // 1. First request (cache miss) -> calls Groq once and persists to MongoDB.
      final firstRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/generate'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $token',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_song_1',
            'sourceLanguage': 'ur',
            'displayLanguage': 'roman_ur',
            'autoAnalyze': true,
            'trackContext': <String, Object?>{
              'trackId': 'trk_song_1',
              'title': 'Raat Ki Khamoshi',
              'artist': 'Artist A',
              'durationSeconds': 200,
            },
          }),
        ),
      );
      expect(firstRes.statusCode, equals(200));
      final firstBody =
          jsonDecode(await firstRes.readAsString()) as Map<String, dynamic>;
      expect(firstBody['data']['cached'], isFalse);
      expect(firstBody['data']['source_language'], equals('ur'));
      expect(firstBody['data']['display_language'], equals('roman_ur'));
      expect(gateway.generateCalls, equals(1));
      expect(store.docs.length, equals(1));

      // 2. Second request (cache hit / replay / app restart) -> 0 Groq calls!
      final secondRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/generate'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $token',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_song_1',
            'sourceLanguage': 'ur',
            'displayLanguage': 'roman_ur',
            'autoAnalyze': true,
            'trackContext': <String, Object?>{
              'trackId': 'trk_song_1',
              'title': 'Raat Ki Khamoshi',
              'artist': 'Artist A',
            },
          }),
        ),
      );
      expect(secondRes.statusCode, equals(200));
      final secondBody =
          jsonDecode(await secondRes.readAsString()) as Map<String, dynamic>;
      expect(secondBody['data']['cached'], isTrue);
      expect(secondBody['data']['fromPersistentStorage'], isTrue);
      expect(gateway.generateCalls, equals(1));

      // 3. Direct GET /tracks/<id>?displayLanguage=roman_ur retrieves saved variant.
      final getRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/lyrics/tracks/trk_song_1?displayLanguage=roman_ur',
          ),
        ),
      );
      expect(getRes.statusCode, equals(200));
      final getBody =
          jsonDecode(await getRes.readAsString()) as Map<String, dynamic>;
      expect(getBody['data']['displayLanguage'], equals('roman_ur'));
      expect(getBody['data']['sourceLanguage'], equals('ur'));
      expect(getBody['data']['fromPersistentStorage'], isTrue);
    });

    test('stores multiple independent language variants without overwriting and hides private user lyrics', () async {
      // Seed a private personal lyrics version owned by usr_1.
      store.docs.add(
        LyricsRecord(
          lyricsId: 'lyr_private_1',
          trackId: 'trk_multi',
          ownerId: 'usr_1',
          language: 'en',
          lines: const <LyricsLineRecord>[
            LyricsLineRecord(
              startTimeMs: 0,
              endTimeMs: 0,
              text: 'Private personal lyric line',
            ),
          ],
          createdAt: DateTime.now().toUtc(),
          updatedAt: DateTime.now().toUtc(),
        ),
      );

      final gateway = _CountingFakeGateway(
        onGenerate: (req) async => <String, dynamic>{
          'status': 'generated',
          'title': 'Multi Variant Song',
          'source_language': req.sourceLanguage ?? 'ur',
          'display_language': req.displayLanguage ?? 'en',
          'lyrics_type': 'original',
          'language_code': req.displayLanguage ?? 'en',
          'provider': 'groq',
          'sections': <Map<String, dynamic>>[
            <String, dynamic>{
              'section_type': 'chorus',
              'title': 'Chorus',
              'lines': <Map<String, dynamic>>[
                <String, dynamic>{'text': 'Lyrics for ${req.displayLanguage}'},
              ],
            },
          ],
          'lyrics': '[Chorus]\nLyrics for ${req.displayLanguage}',
        },
      );
      final handler = buildHandler(gateway);

      for (final lang in const <String>['roman_ur', 'en', 'ps']) {
        final res = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/lyrics/generate'),
            headers: <String, String>{
              'content-type': 'application/json',
              'authorization': 'Bearer $token',
            },
            body: jsonEncode(<String, Object?>{
              'trackId': 'trk_multi',
              'sourceLanguage': 'ur',
              'displayLanguage': lang,
              'autoAnalyze': true,
              'trackContext': <String, Object?>{'trackId': 'trk_multi'},
            }),
          ),
        );
        expect(res.statusCode, equals(200));
      }

      // List variants: must contain all 3 shared variants and NEVER the private user record.
      final listRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_multi/variants'),
        ),
      );
      expect(listRes.statusCode, equals(200));
      final listBody =
          jsonDecode(await listRes.readAsString()) as Map<String, dynamic>;
      final variants = (listBody['data']['variants'] as List)
          .cast<Map<String, dynamic>>();
      expect(variants.length, equals(3));
      expect(
        variants.map((v) => v['displayLanguage']).toSet(),
        equals(<String>{'roman_ur', 'en', 'ps'}),
      );
      expect(variants.every((v) => v['sourceLanguage'] == 'ur'), isTrue);
      expect(variants.any((v) => v['lyricsId'] == 'lyr_private_1'), isFalse);
    });

    test('deduplicates concurrent generation requests and never saves failed/empty output', () async {
      final completer = Completer<Map<String, dynamic>>();
      final gateway = _CountingFakeGateway(onGenerate: (_) => completer.future);
      final handler = buildHandler(gateway);

      Request makeReq(String trackId) => Request(
        'POST',
        Uri.parse('http://localhost/api/v1/lyrics/generate'),
        headers: <String, String>{
          'content-type': 'application/json',
          'authorization': 'Bearer $token',
        },
        body: jsonEncode(<String, Object?>{
          'trackId': trackId,
          'sourceLanguage': 'en',
          'displayLanguage': 'en',
          'autoAnalyze': true,
          'trackContext': <String, Object?>{'trackId': trackId},
        }),
      );

      final f1 = handler(makeReq('trk_concurrent'));
      final f2 = handler(makeReq('trk_concurrent'));

      completer.complete(<String, dynamic>{
        'status': 'generated',
        'title': 'Concurrent Track',
        'source_language': 'en',
        'display_language': 'en',
        'lyrics_type': 'original',
        'sections': <Map<String, dynamic>>[
          <String, dynamic>{
            'section_type': 'verse',
            'title': 'Verse 1',
            'lines': <Map<String, dynamic>>[
              <String, dynamic>{'text': 'Single shared generation call'},
            ],
          },
        ],
        'lyrics': '[Verse 1]\nSingle shared generation call',
      });

      final responses = await Future.wait(<Future<Response>>[
        Future<Response>.value(f1),
        Future<Response>.value(f2),
      ]);
      expect(responses[0].statusCode, equals(200));
      expect(responses[1].statusCode, equals(200));
      expect(gateway.generateCalls, equals(1));
      expect(store.docs.length, equals(1));

      // Failed / empty generation must NOT be saved to MongoDB.
      final failGateway = _CountingFakeGateway(
        onGenerate: (_) async => <String, dynamic>{
          'status': 'generation_failed',
          'lyrics': null,
          'sections': <Object?>[],
          'message': 'Provider failed.',
        },
      );
      final failHandler = buildHandler(failGateway);
      final failRes = await failHandler(makeReq('trk_fail_no_save'));
      expect(failRes.statusCode, equals(200));
      expect(
        store.docs.any((d) => d.trackId == 'trk_fail_no_save'),
        isFalse,
      );
    });
  });
}
