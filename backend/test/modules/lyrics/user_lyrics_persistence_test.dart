import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryUserLyricsRepository implements UserLyricsRepository {
  final Map<String, UserLyricsRecord> _records = <String, UserLyricsRecord>{};
  bool simulateUnavailable = false;

  void _checkAvailable() {
    if (simulateUnavailable) {
      throw const ServiceUnavailableException(
        'Database service is temporarily unavailable.',
        'database_unavailable',
      );
    }
  }

  @override
  Future<UserLyricsRecord> create(UserLyricsRecord record) async {
    _checkAvailable();
    _records[record.lyricsId] = record;
    return record;
  }

  @override
  Future<UserLyricsPageResult> listByUser({
    required String userId,
    required int page,
    required int limit,
    String? search,
    String sort = 'updated_desc',
    bool favoritesOnly = false,
  }) async {
    _checkAvailable();
    var items = _records.values.where((r) => r.userId == userId).toList();
    if (favoritesOnly) {
      items = items.where((r) => r.isFavorite).toList();
    }
    final q = search?.trim().toLowerCase() ?? '';
    if (q.isNotEmpty) {
      items = items
          .where(
            (r) =>
                r.title.toLowerCase().contains(q) ||
                r.artist.toLowerCase().contains(q) ||
                r.album.toLowerCase().contains(q) ||
                r.tags.any((t) => t.toLowerCase().contains(q)),
          )
          .toList();
    }

    items.sort((a, b) {
      return switch (sort) {
        'created_asc' => a.createdAt.compareTo(b.createdAt),
        'created_desc' => b.createdAt.compareTo(a.createdAt),
        'title_asc' => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        'title_desc' => b.title.toLowerCase().compareTo(a.title.toLowerCase()),
        'updated_asc' => a.updatedAt.compareTo(b.updatedAt),
        _ => b.updatedAt.compareTo(a.updatedAt),
      };
    });

    final total = items.length;
    final start = (page - 1) * limit;
    final paged = start >= total
        ? const <UserLyricsRecord>[]
        : items.skip(start).take(limit).toList(growable: false);

    return UserLyricsPageResult(
      items: paged,
      page: page,
      limit: limit,
      total: total,
    );
  }

  @override
  Future<UserLyricsRecord?> findByIdForUser({
    required String lyricsId,
    required String userId,
  }) async {
    _checkAvailable();
    final record = _records[lyricsId];
    if (record == null || record.userId != userId) return null;
    return record;
  }

  @override
  Future<UserLyricsUpdateOutcome> updateForUser({
    required UserLyricsRecord updatedRecord,
    int? expectedVersion,
  }) async {
    _checkAvailable();
    final existing = _records[updatedRecord.lyricsId];
    if (existing == null || existing.userId != updatedRecord.userId) {
      return const UserLyricsUpdateOutcome(
        status: UserLyricsUpdateStatus.notFound,
      );
    }
    if (expectedVersion != null && existing.version != expectedVersion) {
      return UserLyricsUpdateOutcome(
        status: UserLyricsUpdateStatus.versionConflict,
        record: existing,
      );
    }
    _records[updatedRecord.lyricsId] = updatedRecord;
    return UserLyricsUpdateOutcome(
      status: UserLyricsUpdateStatus.updated,
      record: updatedRecord,
    );
  }

  @override
  Future<bool> deleteForUser({
    required String lyricsId,
    required String userId,
  }) async {
    _checkAvailable();
    final existing = _records[lyricsId];
    if (existing == null || existing.userId != userId) return false;
    _records.remove(lyricsId);
    return true;
  }

  @override
  Future<UserLyricsRecord?> updateFavoriteForUser({
    required String lyricsId,
    required String userId,
    required bool isFavorite,
    required DateTime updatedAt,
  }) async {
    _checkAvailable();
    final existing = _records[lyricsId];
    if (existing == null || existing.userId != userId) return null;
    final updated = existing.copyWith(
      isFavorite: isFavorite,
      updatedAt: updatedAt,
    );
    _records[lyricsId] = updated;
    return updated;
  }
}

class _StubLyricsAndSessionStore implements LyricsRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};

  @override
  Future<LyricsRecord?> findUserLyrics({
    required String trackId,
    required String userId,
  }) async => null;

  @override
  Future<LyricsRecord?> findCanonicalLyrics(String trackId) async => null;

  @override
  Future<LyricsRecord> saveLyricsVersion(LyricsRecord record) async => record;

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
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

class _StubHealthCheck extends DatabaseHealthCheck {
  _StubHealthCheck(super.connection);

  @override
  Future<DatabaseHealthStatus> check() async =>
      const DatabaseHealthStatus(healthy: true, latencyMs: 1);
}

void main() {
  const security = SecurityConfig(
    jwtSecret: 'test_stage6_user_lyrics_jwt_secret_at_least_32_chars',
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

  late _StubLyricsAndSessionStore authStore;
  late _InMemoryUserLyricsRepository userLyricsRepo;
  late JwtTokenService jwtService;
  late Handler handler;
  late String userAToken;
  late String userBToken;

  setUp(() {
    authStore = _StubLyricsAndSessionStore();
    userLyricsRepo = _InMemoryUserLyricsRepository();
    jwtService = JwtTokenService(security);

    final now = DateTime.now().toUtc();
    for (final uid in <String>['user_a', 'user_b']) {
      authStore.users[uid] = AuthUserRecord(
        userId: uid,
        email: '$uid@cadence.test',
        displayName: uid,
        role: 'listener',
        accountStatus: 'active',
      );
      authStore.sessions['sess_$uid'] = AuthSessionRecord(
        sessionId: 'sess_$uid',
        userId: uid,
        revoked: false,
        expiresAt: now.add(const Duration(hours: 2)),
      );
    }

    userAToken = jwtService.issueAccessToken(
      userId: 'user_a',
      sessionId: 'sess_user_a',
      role: 'listener',
    );
    userBToken = jwtService.issueAccessToken(
      userId: 'user_b',
      sessionId: 'sess_user_b',
      role: 'listener',
    );

    final sessionService = AuthSessionService(
      tokenService: jwtService,
      sessionRepository: authStore,
      verifyActiveSession: true,
    );
    final lyricsService = LyricsService(authStore);
    final userLyricsService = UserLyricsService(userLyricsRepo);
    final lyricsRoutes = LyricsRoutes(
      sessionService: sessionService,
      controller: LyricsController(
        service: lyricsService,
        sessionService: sessionService,
        userLyricsService: userLyricsService,
      ),
    );

    final healthController = HealthController(
      config: config,
      databaseHealthCheck: _StubHealthCheck(MongoConnection.fromConfig(config)),
    );
    final routeRegistry = RouteRegistry(
      healthRoutes: HealthRoutes(healthController),
      lyricsRouter: lyricsRoutes.router,
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: routeRegistry,
    ).buildHandler();
  });

  Future<Response> send(
    String method,
    String path, {
    String? token,
    Map<String, dynamic>? body,
  }) {
    final headers = <String, String>{
      'content-type': 'application/json; charset=utf-8',
      if (token != null) 'authorization': 'Bearer $token',
    };
    return Future<Response>.sync(
      () => handler(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: headers,
          body: body != null ? jsonEncode(body) : null,
        ),
      ),
    );
  }

  group('Stage 6: Personal Lyrics Editor & MongoDB Persistence APIs', () {
    test('creates, retrieves, updates, favorites, and deletes personal lyrics', () async {
      // Create
      final createRes = await send(
        'POST',
        '/api/v1/lyrics',
        token: userAToken,
        body: <String, dynamic>{
          'user_id': 'spoofed_attacker_id', // MUST be ignored in favor of JWT
          'title': 'Midnight Echoes',
          'artist': 'Aisha Khan',
          'album': 'City Lights',
          'lyrics_text': '[Verse 1]\nUnder neon rain we walk alone',
          'language_code': 'en',
          'script': 'Latin',
          'lyrics_source': 'ai_generated',
          'tags': <String>['Pop', 'Emotional'],
        },
      );
      expect(createRes.statusCode, 201);
      final createdBody =
          jsonDecode(await createRes.readAsString()) as Map<String, dynamic>;
      final created = createdBody['data'] as Map<String, dynamic>;
      final id = created['id'] as String;
      expect(id, startsWith('uly_'));
      expect(created['user_id'], 'user_a'); // JWT owner enforced
      expect(created['is_ai_generated'], isTrue);
      expect(created['is_edited'], isFalse);
      expect(created['version'], 1);

      // Get by ID
      final getRes = await send('GET', '/api/v1/lyrics/$id', token: userAToken);
      expect(getRes.statusCode, 200);
      final fetched =
          (jsonDecode(await getRes.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(fetched['title'], 'Midnight Echoes');

      // Update
      final updateRes = await send(
        'PUT',
        '/api/v1/lyrics/$id',
        token: userAToken,
        body: <String, dynamic>{
          'title': 'Midnight Echoes (Acoustic)',
          'lyrics_text': '[Verse 1]\nUnder soft starlight we walk together',
          'version': 1,
        },
      );
      expect(updateRes.statusCode, 200);
      final updated =
          (jsonDecode(await updateRes.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(updated['title'], 'Midnight Echoes (Acoustic)');
      expect(updated['is_edited'], isTrue);
      expect(updated['version'], 2);

      // Toggle favorite
      final favRes = await send(
        'PATCH',
        '/api/v1/lyrics/$id/favorite',
        token: userAToken,
        body: <String, dynamic>{'is_favorite': true},
      );
      expect(favRes.statusCode, 200);
      final favData =
          (jsonDecode(await favRes.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(favData['is_favorite'], isTrue);

      // Delete
      final delRes = await send(
        'DELETE',
        '/api/v1/lyrics/$id',
        token: userAToken,
      );
      expect(delRes.statusCode, 200);

      // Subsequent GET returns 404
      final afterDel = await send(
        'GET',
        '/api/v1/lyrics/$id',
        token: userAToken,
      );
      expect(afterDel.statusCode, 404);
    });

    test('supports pagination, search by title/artist, and favorites filter', () async {
      for (var i = 1; i <= 3; i++) {
        await send(
          'POST',
          '/api/v1/lyrics',
          token: userAToken,
          body: <String, dynamic>{
            'title': 'Song Number $i',
            'artist': i == 2 ? 'Special Artist' : 'Regular Band',
            'lyrics_text': 'Line $i',
            'is_favorite': i == 2,
          },
        );
      }

      // Page 1, limit 2
      final page1Res = await send(
        'GET',
        '/api/v1/lyrics?page=1&limit=2&sort=title_asc',
        token: userAToken,
      );
      expect(page1Res.statusCode, 200);
      final page1 =
          (jsonDecode(await page1Res.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(page1['total'], 3);
      expect((page1['items'] as List).length, 2);
      expect(page1['has_more'], isTrue);

      // Search by artist
      final searchRes = await send(
        'GET',
        '/api/v1/lyrics?search=Special',
        token: userAToken,
      );
      final searchData =
          (jsonDecode(await searchRes.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(searchData['total'], 1);
      expect(
        ((searchData['items'] as List).first as Map<String, dynamic>)['title'],
        'Song Number 2',
      );

      // Favorites filter
      final favFilterRes = await send(
        'GET',
        '/api/v1/lyrics?favorites=true',
        token: userAToken,
      );
      final favData =
          (jsonDecode(await favFilterRes.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(favData['total'], 1);
    });

    test('enforces strict user ownership isolation (User B gets 404 on User A docs)', () async {
      final createRes = await send(
        'POST',
        '/api/v1/lyrics',
        token: userAToken,
        body: <String, dynamic>{
          'title': 'Private Draft',
          'lyrics_text': 'Secret personal verse',
        },
      );
      final id =
          ((jsonDecode(await createRes.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id']
              as String;

      expect(
        (await send('GET', '/api/v1/lyrics/$id', token: userBToken)).statusCode,
        404,
      );
      expect(
        (await send(
          'PUT',
          '/api/v1/lyrics/$id',
          token: userBToken,
          body: <String, dynamic>{'title': 'Hijacked'},
        )).statusCode,
        404,
      );
      expect(
        (await send(
          'PATCH',
          '/api/v1/lyrics/$id/favorite',
          token: userBToken,
          body: <String, dynamic>{'is_favorite': true},
        )).statusCode,
        404,
      );
      expect(
        (await send(
          'DELETE',
          '/api/v1/lyrics/$id',
          token: userBToken,
        )).statusCode,
        404,
      );

      // User B list does not include User A docs
      final listB = await send('GET', '/api/v1/lyrics', token: userBToken);
      final listBData =
          (jsonDecode(await listB.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(listBData['total'], 0);
    });

    test('rejects unauthenticated and invalid JWT requests with 401', () async {
      expect((await send('GET', '/api/v1/lyrics')).statusCode, 401);
      expect(
        (await send(
          'POST',
          '/api/v1/lyrics',
          token: 'invalid.jwt.token',
          body: <String, dynamic>{'title': 'Test', 'lyrics_text': 'Line'},
        )).statusCode,
        401,
      );
    });

    test('validates inputs and invalid document IDs with 400', () async {
      final missingTitle = await send(
        'POST',
        '/api/v1/lyrics',
        token: userAToken,
        body: <String, dynamic>{'title': '   ', 'lyrics_text': 'Hello'},
      );
      expect(missingTitle.statusCode, 400);

      final unsupportedLang = await send(
        'POST',
        '/api/v1/lyrics',
        token: userAToken,
        body: <String, dynamic>{
          'title': 'Test',
          'lyrics_text': 'Hello',
          'language_code': 'xx',
        },
      );
      expect(unsupportedLang.statusCode, 400);

      final badId = await send(
        'GET',
        '/api/v1/lyrics/bad!id',
        token: userAToken,
      );
      expect(badId.statusCode, 400);
    });

    test('preserves Urdu Unicode & original Urdu text when editing Roman Urdu', () async {
      const originalUrdu = 'دل کی باتیں رات کی خاموشی میں 🌙';
      const initialRoman = 'dil ki baatein raat ki khamoshi mein 🌙';
      const editedRoman = 'dil ki baatein raat ke sannate mein 🌙';

      final createRes = await send(
        'POST',
        '/api/v1/lyrics',
        token: userAToken,
        body: <String, dynamic>{
          'title': 'رات کی خاموشی',
          'lyrics_text': originalUrdu,
          'transliterated_lyrics_text': initialRoman,
          'language_code': 'ur',
          'script': 'Urdu',
          'text_direction': 'rtl',
          'romanization': 'cadence_standard',
        },
      );
      expect(createRes.statusCode, 201);
      final created =
          (jsonDecode(await createRes.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      final id = created['id'] as String;
      expect(created['original_lyrics_text'], originalUrdu);
      expect(created['transliterated_lyrics_text'], initialRoman);
      expect(created['romanization'], 'cadence_standard');
      expect(created['text_direction'], 'rtl');

      // Edit ONLY Roman Urdu derived version
      final updateRes = await send(
        'PUT',
        '/api/v1/lyrics/$id',
        token: userAToken,
        body: <String, dynamic>{
          'transliterated_lyrics_text': editedRoman,
          'version': 1,
        },
      );
      expect(updateRes.statusCode, 200);
      final updated =
          (jsonDecode(await updateRes.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(updated['original_lyrics_text'], originalUrdu);
      expect(updated['lyrics_text'], originalUrdu);
      expect(updated['transliterated_lyrics_text'], editedRoman);
    });

    test('preserves LRC synchronized timestamps on create and update', () async {
      const lrcText = '[00:05.50]First synced line\n[00:12.00]Second synced line';
      final createRes = await send(
        'POST',
        '/api/v1/lyrics',
        token: userAToken,
        body: <String, dynamic>{
          'title': 'Synced Song',
          'lyrics_text': lrcText,
        },
      );
      expect(createRes.statusCode, 201);
      final created =
          (jsonDecode(await createRes.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(created['has_synced_timestamps'], isTrue);
      final lines = created['synced_lines'] as List<dynamic>;
      expect(lines.length, 2);
      expect((lines[0] as Map<String, dynamic>)['start_time_ms'], 5500);
      expect((lines[1] as Map<String, dynamic>)['start_time_ms'], 12000);
    });

    test('rejects persisting restricted third-party lyrics (LRCLIB / Musixmatch) with 403', () async {
      for (final body in <Map<String, dynamic>>[
        <String, dynamic>{
          'title': 'Provider Song',
          'lyrics_text': 'Copyrighted lyrics',
          'lyrics_source': 'lrclib',
        },
        <String, dynamic>{
          'title': 'Provider Song 2',
          'lyrics_text': 'Copyrighted lyrics',
          'lyrics_source': 'musixmatch',
        },
        <String, dynamic>{
          'title': 'Provider Song 3',
          'lyrics_text': 'Copyrighted lyrics',
          'allows_persistence': false,
        },
      ]) {
        final res = await send(
          'POST',
          '/api/v1/lyrics',
          token: userAToken,
          body: body,
        );
        expect(res.statusCode, 403);
        final decoded = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
        final error = decoded['error'] as Map<String, dynamic>;
        expect(error['code'], 'lyrics_persistence_not_permitted');
      }
    });

    test('returns 409 Conflict on optimistic concurrency version mismatch', () async {
      final createRes = await send(
        'POST',
        '/api/v1/lyrics',
        token: userAToken,
        body: <String, dynamic>{
          'title': 'Concurrent Song',
          'lyrics_text': 'Version 1 text',
        },
      );
      final id =
          ((jsonDecode(await createRes.readAsString())
              as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id']
              as String;

      // Session 1 updates to version 2
      final firstUpdate = await send(
        'PUT',
        '/api/v1/lyrics/$id',
        token: userAToken,
        body: <String, dynamic>{'title': 'Updated v2', 'version': 1},
      );
      expect(firstUpdate.statusCode, 200);

      // Session 2 tries to update with stale version 1
      final staleUpdate = await send(
        'PUT',
        '/api/v1/lyrics/$id',
        token: userAToken,
        body: <String, dynamic>{'title': 'Stale overwrite', 'version': 1},
      );
      expect(staleUpdate.statusCode, 409);
      final decoded =
          jsonDecode(await staleUpdate.readAsString()) as Map<String, dynamic>;
      expect((decoded['error'] as Map<String, dynamic>)['code'], 'version_conflict');
    });

    test('returns 503 Service Unavailable when MongoDB is unavailable', () async {
      userLyricsRepo.simulateUnavailable = true;
      final res = await send('GET', '/api/v1/lyrics', token: userAToken);
      expect(res.statusCode, 503);
      final decoded = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
      expect(
        (decoded['error'] as Map<String, dynamic>)['code'],
        'database_unavailable',
      );
    });
  });
}
