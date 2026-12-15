import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryLyricsStore implements LyricsRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final List<LyricsRecord> records = <LyricsRecord>[];

  @override
  Future<LyricsRecord?> findUserLyrics({
    required String trackId,
    required String userId,
  }) async {
    final matches =
        records
            .where((r) => r.trackId == trackId && r.ownerId == userId)
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return matches.isEmpty ? null : matches.first;
  }

  @override
  Future<LyricsRecord?> findCanonicalLyrics(String trackId) async {
    final matches =
        records.where((r) => r.trackId == trackId && r.ownerId == null).toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return matches.isEmpty ? null : matches.first;
  }

  @override
  Future<LyricsRecord> saveLyricsVersion(LyricsRecord record) async {
    records.add(record);
    return record;
  }

  @override
  Future<List<LyricsRecord>> listUserVersions({
    required String trackId,
    required String userId,
  }) async {
    final matches =
        records
            .where((r) => r.trackId == trackId && r.ownerId == userId)
            .toList()
          ..sort((a, b) => b.versionNumber.compareTo(a.versionNumber));
    return matches;
  }

  @override
  Future<LyricsRecord?> findByLyricsId(String lyricsId) async {
    for (final r in records) {
      if (r.lyricsId == lyricsId) return r;
    }
    return null;
  }

  @override
  Future<LyricsRecord?> updatePersonalVersion(LyricsRecord record) async {
    final idx = records.indexWhere(
      (r) => r.lyricsId == record.lyricsId && r.ownerId == record.ownerId,
    );
    if (idx == -1) return null;
    records[idx] = record;
    return record;
  }

  @override
  Future<LyricsRecord?> renamePersonalVersion({
    required String lyricsId,
    required String ownerId,
    required String versionName,
    required DateTime updatedAt,
  }) async {
    final idx = records.indexWhere(
      (r) => r.lyricsId == lyricsId && r.ownerId == ownerId,
    );
    if (idx == -1) return null;
    final old = records[idx];
    final updated = LyricsRecord(
      lyricsId: old.lyricsId,
      trackId: old.trackId,
      ownerId: old.ownerId,
      versionName: versionName,
      language: old.language,
      outputMode: old.outputMode,
      isSynchronized: old.isSynchronized,
      isAiGenerated: old.isAiGenerated,
      sourceLabel: old.sourceLabel,
      translationLanguage: old.translationLanguage,
      narrativeSummary: old.narrativeSummary,
      lines: old.lines,
      versionNumber: old.versionNumber,
      createdAt: old.createdAt,
      updatedAt: updatedAt,
    );
    records[idx] = updated;
    return updated;
  }

  @override
  Future<bool> deletePersonalVersion({
    required String lyricsId,
    required String ownerId,
  }) async {
    final before = records.length;
    records.removeWhere((r) => r.lyricsId == lyricsId && r.ownerId == ownerId);
    return records.length < before;
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-lyrics-module';
  late _InMemoryLyricsStore store;
  late String userAToken;
  late String userBToken;
  late Handler handler;

  setUp(() {
    const security = SecurityConfig(
      jwtSecret: testSecret,
      accessTokenExpiry: '15m',
      refreshTokenExpiry: '30d',
      corsAllowedOrigins: <String>['*'],
    );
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

    store = _InMemoryLyricsStore();
    store.users['usr_a'] = const AuthUserRecord(
      userId: 'usr_a',
      email: 'alice@cadence.ai',
      displayName: 'Alice',
      role: 'listener',
      accountStatus: 'active',
    );
    store.users['usr_b'] = const AuthUserRecord(
      userId: 'usr_b',
      email: 'bob@cadence.ai',
      displayName: 'Bob',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses_a'] = AuthSessionRecord(
      sessionId: 'ses_a',
      userId: 'usr_a',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    store.sessions['ses_b'] = AuthSessionRecord(
      sessionId: 'ses_b',
      userId: 'usr_b',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );

    final jwt = JwtTokenService(security);
    userAToken = jwt.issueAccessToken(
      userId: 'usr_a',
      sessionId: 'ses_a',
      role: 'listener',
    );
    userBToken = jwt.issueAccessToken(
      userId: 'usr_b',
      sessionId: 'ses_b',
      role: 'listener',
    );

    final now = DateTime.now().toUtc();
    store.records.add(
      LyricsRecord(
        lyricsId: 'lyr_canon_1',
        trackId: 'trk_1',
        ownerId: null,
        language: 'ur',
        outputMode: 'roman',
        isSynchronized: true,
        isAiGenerated: true,
        sourceLabel: 'Cadence AI Lyrics',
        translationLanguage: 'en',
        narrativeSummary: 'Canonical synchronized track lyrics.',
        lines: const <LyricsLineRecord>[
          LyricsLineRecord(
            startTimeMs: 0,
            endTimeMs: 12000,
            text: 'Raat ke saaye mein',
            romanText: 'Raat ke saaye mein',
            translation: 'In the shadows of the night',
            confidence: 0.94,
          ),
          LyricsLineRecord(
            startTimeMs: 12000,
            endTimeMs: 24000,
            text: 'Sitaray bol uthay',
            romanText: 'Sitaray bol uthay',
            translation: 'The stars began to speak',
            confidence: 0.62,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );

    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
    );
    final lyricsRoutes = LyricsRoutes(
      sessionService: sessionService,
      controller: LyricsController(
        service: LyricsService(store),
        sessionService: sessionService,
      ),
    );
    final healthRoutes = HealthRoutes(
      HealthController(
        config: config,
        databaseHealthCheck: DatabaseHealthCheck(
          MongoConnection.fromConfig(config),
        ),
      ),
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: healthRoutes,
        lyricsRouter: lyricsRoutes.router,
      ),
    ).buildHandler();
  });

  test(
    'GET /api/v1/lyrics/tracks/<id> returns canonical lyrics for guests',
    () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1'),
        ),
      );
      expect(res.statusCode, 200);
      final body = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      expect(data['trackId'], 'trk_1');
      expect(data['isSynchronized'], isTrue);
      expect(data['isAiGenerated'], isTrue);
      expect(data['hasPersonalVersion'], isFalse);
      expect((data['lines'] as List).length, 2);
    },
  );

  test('GET /api/v1/lyrics/tracks/<missing> returns 404 Not Found', () async {
    final res = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_missing'),
      ),
    );
    expect(res.statusCode, 404);
  });

  test(
    'GET /api/v1/lyrics/tracks/<id> rejects invalid Bearer JWT with 401',
    () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1'),
          headers: <String, String>{
            'authorization': 'Bearer invalid.jwt.token',
          },
        ),
      );
      expect(res.statusCode, 401);
    },
  );

  test('POST /api/v1/lyrics/tracks/<id>/versions saves owner-scoped personal version without leaking to other users or overwriting canonical lyrics', () async {
    final unauth = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1/versions'),
        body: jsonEncode(<String, dynamic>{
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 0,
              'endTimeMs': 5000,
              'text': 'Edited',
            },
          ],
        }),
      ),
    );
    expect(unauth.statusCode, 401);

    final createRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1/versions'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'language': 'ur',
          'outputMode': 'roman',
          'isSynchronized': true,
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 0,
              'endTimeMs': 10000,
              'text': 'Alice personal corrected line',
            },
          ],
        }),
      ),
    );
    expect(createRes.statusCode, 201);
    final created =
        (jsonDecode(await createRes.readAsString())
                as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(created['hasPersonalVersion'], isTrue);
    expect(created['versionNumber'], 1);

    // User A receives their personal version.
    final resA = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1'),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    final dataA =
        (jsonDecode(await resA.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(dataA['hasPersonalVersion'], isTrue);
    expect(
      ((dataA['lines'] as List).first as Map<String, dynamic>)['text'],
      'Alice personal corrected line',
    );

    // User B still receives canonical lyrics (strict owner isolation!).
    final resB = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1'),
        headers: <String, String>{'authorization': 'Bearer $userBToken'},
      ),
    );
    final dataB =
        (jsonDecode(await resB.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(dataB['hasPersonalVersion'], isFalse);
    expect(
      ((dataB['lines'] as List).first as Map<String, dynamic>)['text'],
      'Raat ke saaye mein',
    );
  });

  test('GET/PATCH/DELETE /api/v1/lyrics/tracks/<id>/versions enforce strict ownership and protect canonical lyrics', () async {
    final createRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1/versions'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'versionName': 'Initial Roman Pass',
          'language': 'ur',
          'outputMode': 'roman',
          'isSynchronized': true,
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 0,
              'endTimeMs': 8000,
              'text': 'Raat ke saaye mein (clean)',
            },
          ],
        }),
      ),
    );
    expect(createRes.statusCode, 201);
    final createdId =
        ((jsonDecode(await createRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['lyricsId']
            as String;

    final listA = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1/versions'),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    expect(listA.statusCode, 200);
    final versionsA =
        ((jsonDecode(await listA.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['versions']
            as List;
    expect(versionsA, hasLength(1));
    expect(
      (versionsA.first as Map<String, dynamic>)['versionName'],
      'Initial Roman Pass',
    );

    final forbiddenRename = await handler(
      Request(
        'PATCH',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$createdId',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userBToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{'versionName': 'Hijacked'}),
      ),
    );
    expect(forbiddenRename.statusCode, 403);

    final forbiddenCanonDelete = await handler(
      Request(
        'DELETE',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/lyr_canon_1',
        ),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    expect(forbiddenCanonDelete.statusCode, 403);

    final renameRes = await handler(
      Request(
        'PATCH',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$createdId',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'versionName': 'Acoustic Concert Singalong',
        }),
      ),
    );
    expect(renameRes.statusCode, 200);
    final renamed =
        (jsonDecode(await renameRes.readAsString())
                as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(renamed['versionName'], 'Acoustic Concert Singalong');

    final delRes = await handler(
      Request(
        'DELETE',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$createdId',
        ),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    expect(delRes.statusCode, 200);

    final afterDelete = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1'),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    expect(afterDelete.statusCode, 200);
    final afterData =
        (jsonDecode(await afterDelete.readAsString())
                as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(afterData['hasPersonalVersion'], isFalse);
    expect(afterData['lyricsId'], 'lyr_canon_1');
  });

  test('GET/PATCH/DELETE /api/v1/lyrics/tracks/<id>/versions enforce strict ownership and protect canonical lyrics', () async {
    final createRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1/versions'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'versionName': 'Initial Roman Pass',
          'language': 'ur',
          'outputMode': 'roman',
          'isSynchronized': true,
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 0,
              'endTimeMs': 8000,
              'text': 'Raat ke saaye mein (clean)',
            },
          ],
        }),
      ),
    );
    expect(createRes.statusCode, 201);
    final createdId =
        ((jsonDecode(await createRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['lyricsId']
            as String;

    final listA = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1/versions'),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    expect(listA.statusCode, 200);
    final versionsA =
        ((jsonDecode(await listA.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['versions']
            as List;
    expect(versionsA, hasLength(1));
    expect(
      (versionsA.first as Map<String, dynamic>)['versionName'],
      'Initial Roman Pass',
    );

    final forbiddenRename = await handler(
      Request(
        'PATCH',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$createdId',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userBToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{'versionName': 'Hijacked'}),
      ),
    );
    expect(forbiddenRename.statusCode, 403);

    final forbiddenCanonDelete = await handler(
      Request(
        'DELETE',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/lyr_canon_1',
        ),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    expect(forbiddenCanonDelete.statusCode, 403);

    final renameRes = await handler(
      Request(
        'PATCH',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$createdId',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'versionName': 'Acoustic Concert Singalong',
        }),
      ),
    );
    expect(renameRes.statusCode, 200);
    final renamed =
        (jsonDecode(await renameRes.readAsString())
                as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(renamed['versionName'], 'Acoustic Concert Singalong');

    final delRes = await handler(
      Request(
        'DELETE',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$createdId',
        ),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    expect(delRes.statusCode, 200);

    final afterDelete = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1'),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    expect(afterDelete.statusCode, 200);
    final afterData =
        (jsonDecode(await afterDelete.readAsString())
                as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(afterData['hasPersonalVersion'], isFalse);
    expect(afterData['lyricsId'], 'lyr_canon_1');
  });

  test('PUT /api/v1/lyrics/tracks/<id>/versions/<lyricsId> updates owner personal edits, validates timestamps, and rejects canonical/non-owner edits (403)', () async {
    // Create User A personal version first.
    final createdRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1/versions'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'versionName': 'Draft One',
          'parentVersionId': 'lyr_canon_1',
          'language': 'ur',
          'outputMode': 'roman',
          'isSynchronized': true,
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 0,
              'endTimeMs': 10000,
              'text': 'Line one',
            },
          ],
        }),
      ),
    );
    expect(createdRes.statusCode, 201);
    final lyricsId =
        ((jsonDecode(await createdRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['lyricsId']
            as String;

    // Reject canonical lyrics modification with 403 Forbidden.
    final canonPut = await handler(
      Request(
        'PUT',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/lyr_canon_1',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 0,
              'endTimeMs': 5000,
              'text': 'Hack',
            },
          ],
        }),
      ),
    );
    expect(canonPut.statusCode, 403);

    // Reject cross-user modification with 403 Forbidden.
    final otherUserPut = await handler(
      Request(
        'PUT',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$lyricsId',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userBToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 0,
              'endTimeMs': 5000,
              'text': 'Bob',
            },
          ],
        }),
      ),
    );
    expect(otherUserPut.statusCode, 403);

    // Reject invalid endTimeMs < startTimeMs with 400 Bad Request.
    final badTimestampPut = await handler(
      Request(
        'PUT',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$lyricsId',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 12000,
              'endTimeMs': 5000,
              'text': 'Invalid range',
            },
          ],
        }),
      ),
    );
    expect(badTimestampPut.statusCode, 400);

    // Owner successfully updates personal version with stale timing status.
    final okPut = await handler(
      Request(
        'PUT',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$lyricsId',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'versionName': 'Draft Refined',
          'isSynchronized': true,
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 1000,
              'endTimeMs': 9000,
              'text': 'Refined lyric line',
              'timingStale': true,
            },
          ],
        }),
      ),
    );
    expect(okPut.statusCode, 200);
    final updated =
        (jsonDecode(await okPut.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(updated['versionName'], 'Draft Refined');
    expect(updated['timingStatus'], 'stale');
    expect(
      ((updated['lines'] as List).first as Map<String, dynamic>)['text'],
      'Refined lyric line',
    );
  });

  test('PUT /api/v1/lyrics/tracks/<id>/versions/<lyricsId> updates owner personal edits, validates timestamps, and rejects canonical/non-owner edits (403)', () async {
    // Create User A personal version first.
    final createdRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/lyrics/tracks/trk_1/versions'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'versionName': 'Draft One',
          'parentVersionId': 'lyr_canon_1',
          'language': 'ur',
          'outputMode': 'roman',
          'isSynchronized': true,
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 0,
              'endTimeMs': 10000,
              'text': 'Line one',
            },
          ],
        }),
      ),
    );
    expect(createdRes.statusCode, 201);
    final lyricsId =
        ((jsonDecode(await createdRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['lyricsId']
            as String;

    // Reject canonical lyrics modification with 403 Forbidden.
    final canonPut = await handler(
      Request(
        'PUT',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/lyr_canon_1',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 0,
              'endTimeMs': 5000,
              'text': 'Hack',
            },
          ],
        }),
      ),
    );
    expect(canonPut.statusCode, 403);

    // Reject cross-user modification with 403 Forbidden.
    final otherUserPut = await handler(
      Request(
        'PUT',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$lyricsId',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userBToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 0,
              'endTimeMs': 5000,
              'text': 'Bob',
            },
          ],
        }),
      ),
    );
    expect(otherUserPut.statusCode, 403);

    // Reject invalid endTimeMs < startTimeMs with 400 Bad Request.
    final badTimestampPut = await handler(
      Request(
        'PUT',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$lyricsId',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 12000,
              'endTimeMs': 5000,
              'text': 'Invalid range',
            },
          ],
        }),
      ),
    );
    expect(badTimestampPut.statusCode, 400);

    // Owner successfully updates personal version with stale timing status.
    final okPut = await handler(
      Request(
        'PUT',
        Uri.parse(
          'http://localhost/api/v1/lyrics/tracks/trk_1/versions/$lyricsId',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'versionName': 'Draft Refined',
          'isSynchronized': true,
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'startTimeMs': 1000,
              'endTimeMs': 9000,
              'text': 'Refined lyric line',
              'timingStale': true,
            },
          ],
        }),
      ),
    );
    expect(okPut.statusCode, 200);
    final updated =
        (jsonDecode(await okPut.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(updated['versionName'], 'Draft Refined');
    expect(updated['timingStatus'], 'stale');
    expect(
      ((updated['lines'] as List).first as Map<String, dynamic>)['text'],
      'Refined lyric line',
    );
  });
}
