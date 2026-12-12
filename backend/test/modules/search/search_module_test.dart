import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemorySearchStore
    implements SearchRepositoryContract, SessionRepository {
  final List<SearchItemModel> tracks = <SearchItemModel>[];
  final List<SearchItemModel> artists = <SearchItemModel>[];
  final List<SearchItemModel> albums = <SearchItemModel>[];
  final List<({SearchItemModel item, String ownerId, String visibility})>
  playlists = <({SearchItemModel item, String ownerId, String visibility})>[];
  final List<RecentSearchRecord> recentSearches = <RecentSearchRecord>[];

  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};

  static bool _matches(SearchItemModel item, String query) {
    final q = query.toLowerCase();
    return item.title.toLowerCase().contains(q) ||
        item.subtitle.toLowerCase().contains(q) ||
        item.genres.any((g) => g.toLowerCase().contains(q));
  }

  static bool _matchesTimeline(int? year, String? timeline) {
    if (timeline == null || timeline == 'anytime') return true;
    final currentYear = DateTime.now().toUtc().year;
    return switch (timeline) {
      'this_year' || 'last_30d' => year == currentYear,
      '2020_2023' => year != null && year >= 2020 && year <= 2023,
      _ => true,
    };
  }

  @override
  Future<List<SearchItemModel>> searchTracks(
    String query, {
    SearchTrackCriteria criteria = const SearchTrackCriteria(),
    int limit = 15,
  }) async => tracks
      .where(
        (t) =>
            (query.isEmpty || _matches(t, query)) &&
            (criteria.genre == null ||
                t.genres.any(
                  (g) =>
                      g.toLowerCase().contains(criteria.genre!.toLowerCase()),
                )) &&
            (criteria.minBpm == null ||
                (t.bpm != null && t.bpm! >= criteria.minBpm!)) &&
            (criteria.maxBpm == null ||
                (t.bpm != null && t.bpm! <= criteria.maxBpm!)) &&
            (criteria.tuningHz == null || t.tuningHz == criteria.tuningHz) &&
            (!criteria.aiOnly || t.isAiSynthesized) &&
            (!criteria.losslessOnly || t.isLossless) &&
            (!criteria.instrumentalOnly || t.isInstrumental) &&
            (criteria.moods.isEmpty ||
                criteria.moods.any(
                  (m) =>
                      t.moods.any(
                        (tm) => tm.toLowerCase().contains(m.toLowerCase()),
                      ) ||
                      t.tags.any(
                        (tt) => tt.toLowerCase().contains(m.toLowerCase()),
                      ) ||
                      t.genres.any(
                        (tg) => tg.toLowerCase().contains(m.toLowerCase()),
                      ),
                )) &&
            (criteria.requiredTags.isEmpty ||
                criteria.requiredTags.any(
                  (rt) => t.tags.any(
                    (tt) => tt.toLowerCase().contains(rt.toLowerCase()),
                  ),
                )) &&
            _matchesTimeline(t.releaseYear, criteria.timeline),
      )
      .take(limit)
      .toList();

  @override
  Future<List<SearchItemModel>> searchArtists(
    String query, {
    String? genre,
    List<String> moods = const <String>[],
    int limit = 10,
  }) async => artists
      .where(
        (a) =>
            (query.isEmpty || _matches(a, query)) &&
            (genre == null ||
                a.genres.any(
                  (g) => g.toLowerCase().contains(genre.toLowerCase()),
                )) &&
            (moods.isEmpty ||
                moods.any(
                  (m) => a.genres.any(
                    (g) => g.toLowerCase().contains(m.toLowerCase()),
                  ),
                )),
      )
      .take(limit)
      .toList();

  @override
  Future<List<SearchItemModel>> searchAlbums(
    String query, {
    String? genre,
    List<String> moods = const <String>[],
    String? timeline,
    int limit = 10,
  }) async => albums
      .where(
        (a) =>
            (query.isEmpty || _matches(a, query)) &&
            (genre == null ||
                a.genres.any(
                  (g) => g.toLowerCase().contains(genre.toLowerCase()),
                )) &&
            (moods.isEmpty ||
                moods.any(
                  (m) => a.genres.any(
                    (g) => g.toLowerCase().contains(m.toLowerCase()),
                  ),
                )) &&
            _matchesTimeline(a.releaseYear, timeline),
      )
      .take(limit)
      .toList();

  @override
  Future<List<SearchItemModel>> searchPlaylists(
    String query, {
    String? userId,
    int limit = 10,
  }) async {
    return playlists
        .where(
          (p) =>
              (p.visibility == 'public' ||
                  (userId != null && p.ownerId == userId)) &&
              _matches(p.item, query),
        )
        .map((p) => p.item)
        .take(limit)
        .toList();
  }

  @override
  Future<List<RecentSearchRecord>> fetchRecentSearches(
    String userId, {
    int limit = 10,
  }) async {
    final list = recentSearches.where((r) => r.userId == userId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list.take(limit).toList();
  }

  @override
  Future<RecentSearchRecord> upsertRecentSearch({
    required String searchId,
    required String userId,
    required String query,
    required String category,
  }) async {
    final cleaned = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    final normalized = cleaned.toLowerCase();
    final idx = recentSearches.indexWhere(
      (r) => r.userId == userId && r.query.toLowerCase() == normalized,
    );
    final now = DateTime.now().toUtc();
    final record = RecentSearchRecord(
      searchId: idx >= 0 ? recentSearches[idx].searchId : searchId,
      userId: userId,
      query: cleaned,
      category: category,
      createdAt: now,
    );
    if (idx >= 0) {
      recentSearches[idx] = record;
    } else {
      recentSearches.add(record);
    }
    return record;
  }

  @override
  Future<bool> deleteRecentSearch({
    required String userId,
    required String searchId,
  }) async {
    final before = recentSearches.length;
    recentSearches.removeWhere(
      (r) => r.userId == userId && r.searchId == searchId,
    );
    return recentSearches.length < before;
  }

  @override
  Future<void> clearRecentSearches(String userId) async {
    recentSearches.removeWhere((r) => r.userId == userId);
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-search-module-tests';
  late _InMemorySearchStore store;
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

    store = _InMemorySearchStore();
    store.users['usr_a'] = const AuthUserRecord(
      userId: 'usr_a',
      email: 'a@cadence.ai',
      displayName: 'User A',
      role: 'listener',
      accountStatus: 'active',
    );
    store.users['usr_b'] = const AuthUserRecord(
      userId: 'usr_b',
      email: 'b@cadence.ai',
      displayName: 'User B',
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

    store.tracks.addAll(<SearchItemModel>[
      SearchItemModel(
        id: 'trk_synth',
        title: 'Midnight Synthwave',
        subtitle: 'Kaelen Vance • Neon City',
        type: 'track',
        artistId: 'art_kv',
        artistName: 'Kaelen Vance',
        audioUrl: '/api/v1/media/trk_synth/stream',
        durationSeconds: 230,
        genres: const <String>['Synthwave', 'Cyberpunk'],
        tags: const <String>['AI Stems', '432Hz'],
        moods: const <String>['Dark / Gritty', 'High Energy', 'Aggressive'],
        bpm: 124,
        tuningHz: 432,
        releaseYear: DateTime.now().toUtc().year,
        isAiSynthesized: true,
        isLossless: true,
        isInstrumental: true,
        popularityScore: 95,
      ),
      const SearchItemModel(
        id: 'trk_acoustic',
        title: 'Acoustic Drift',
        subtitle: 'Aria Solis • Quiet Mornings',
        type: 'track',
        artistId: 'art_as',
        artistName: 'Aria Solis',
        audioUrl: '/api/v1/media/trk_acoustic/stream',
        durationSeconds: 198,
        genres: <String>['Acoustic', 'Lo-Fi'],
        tags: <String>['Live Sets'],
        moods: <String>['Ambient', 'Melancholic'],
        bpm: 78,
        tuningHz: 440,
        releaseYear: 2022,
        isAiSynthesized: false,
        isLossless: false,
        isInstrumental: false,
        popularityScore: 42,
      ),
    ]);
    store.artists.add(
      const SearchItemModel(
        id: 'art_kv',
        title: 'Kaelen Vance',
        subtitle: 'Synthwave • Electronic',
        type: 'artist',
        genres: <String>['Synthwave'],
      ),
    );
    store.albums.add(
      const SearchItemModel(
        id: 'alb_synth',
        title: 'Synthwave Horizons',
        subtitle: 'Kaelen Vance • 2026',
        type: 'album',
        artistId: 'art_kv',
        artistName: 'Kaelen Vance',
        genres: <String>['Synthwave'],
      ),
    );
    store.playlists.addAll([
      (
        item: const SearchItemModel(
          id: 'pl_public',
          title: 'Public Synthwave Mix',
          subtitle: '12 tracks',
          type: 'playlist',
        ),
        ownerId: 'usr_b',
        visibility: 'public',
      ),
      (
        item: const SearchItemModel(
          id: 'pl_private_b',
          title: 'Secret Synthwave Vault',
          subtitle: '4 tracks',
          type: 'playlist',
        ),
        ownerId: 'usr_b',
        visibility: 'private',
      ),
      (
        item: const SearchItemModel(
          id: 'pl_private_a',
          title: 'My Synthwave Drafts',
          subtitle: '6 tracks',
          type: 'playlist',
        ),
        ownerId: 'usr_a',
        visibility: 'private',
      ),
    ]);

    final jwtService = JwtTokenService(security);
    userAToken = jwtService.issueAccessToken(
      userId: 'usr_a',
      sessionId: 'ses_a',
      role: 'listener',
      expiresIn: const Duration(minutes: 15),
    );
    userBToken = jwtService.issueAccessToken(
      userId: 'usr_b',
      sessionId: 'ses_b',
      role: 'listener',
      expiresIn: const Duration(minutes: 15),
    );

    final sessionService = AuthSessionService(
      tokenService: jwtService,
      sessionRepository: store,
    );
    final searchService = SearchService(
      repository: store,
      tokenService: jwtService,
    );
    final searchRoutes = SearchRoutes(
      sessionService: sessionService,
      controller: SearchController(
        searchService: searchService,
        sessionService: sessionService,
      ),
    );

    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        searchRouter: searchRoutes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  group('/api/v1/search endpoints', () {
    test('searches tracks, artists, albums, and authorized playlists without leaking other users private playlists', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/search?q=Synthwave&save=true',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;

      final results = (data['results'] as List<Object?>)
          .cast<Map<String, Object?>>();
      final ids = results.map((r) => r['id']).toList();

      expect(
        ids,
        containsAll(<String>[
          'trk_synth',
          'art_kv',
          'alb_synth',
          'pl_public',
          'pl_private_a',
        ]),
      );
      expect(ids, isNot(contains('pl_private_b')));

      final counts = data['counts'] as Map<String, Object?>;
      expect(counts['tracks'], 1);
      expect(counts['artists'], 1);
      expect(counts['albums'], 1);
      expect(counts['playlists'], 2);

      // Saving history persisted one recent search for usr_a.
      expect(store.recentSearches, hasLength(1));
      expect(store.recentSearches.first.query, 'Synthwave');
    });

    test('filters search results by type (tracks only)', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/search?q=Synthwave&type=tracks',
          ),
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final results = (data['results'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(results, hasLength(1));
      expect(results.first['type'], 'track');
    });

    test('supports genre, aiOnly, and sort filters (FR-SEARCH-03)', () async {
      final aiRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/search?aiOnly=true&sort=popular',
          ),
        ),
      );
      expect(aiRes.statusCode, 200);
      final aiData =
          (jsonDecode(await aiRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(aiData['aiOnly'], isTrue);
      expect(aiData['sort'], 'popular');
      final aiResults = (aiData['results'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(aiResults, hasLength(1));
      expect(aiResults.first['id'], 'trk_synth');
      expect(aiResults.first['isAiSynthesized'], isTrue);

      final genreRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/search?genre=Lo-Fi&sort=title',
          ),
        ),
      );
      expect(genreRes.statusCode, 200);
      final genreData =
          (jsonDecode(await genreRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(genreData['genre'], 'Lo-Fi');
      expect(genreData['sort'], 'title');
      final genreResults = (genreData['results'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(genreResults, hasLength(1));
      expect(genreResults.first['id'], 'trk_acoustic');
    });

    test('supports multi-type, BPM, tuningHz, fidelity, moods, timeline filters without DB writes', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/search'
            '?types=track,ai_stems&minBpm=100&maxBpm=140&tuningHz=432'
            '&aiOnly=true&losslessOnly=true&instrumentalOnly=true'
            '&moods=Dark%20%2F%20Gritty,Aggressive&timeline=this_year',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(data['tuningHz'], 432);
      expect(data['losslessOnly'], isTrue);
      expect(data['instrumentalOnly'], isTrue);
      expect(data['timeline'], 'this_year');
      final results = (data['results'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(results, hasLength(1));
      expect(results.first['id'], 'trk_synth');
      // No recent search DB write occurred for temporary filter selection.
      expect(store.recentSearches, isEmpty);

      // Timeline 2020-23 matches trk_acoustic (2022) only.
      final archiveRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/search?types=track&timeline=2020_2023',
          ),
        ),
      );
      expect(archiveRes.statusCode, 200);
      final archiveData =
          (jsonDecode(await archiveRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final archiveResults = (archiveData['results'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(archiveResults, hasLength(1));
      expect(archiveResults.first['id'], 'trk_acoustic');

      // Invalid BPM range rejected with 400.
      final badBpm = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/search?minBpm=160&maxBpm=90'),
        ),
      );
      expect(badBpm.statusCode, 400);
    });

    test('paginates search results cleanly with page and limit', () async {
      final page1Res = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/search?q=Synthwave&page=1&limit=2',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(page1Res.statusCode, 200);
      final p1Data =
          (jsonDecode(await page1Res.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final p1Results = (p1Data['results'] as List<Object?>)
          .cast<Map<String, Object?>>();
      final p1Pagination = p1Data['pagination'] as Map<String, Object?>;
      expect(p1Results, hasLength(2));
      expect(p1Pagination['page'], 1);
      expect(p1Pagination['limit'], 2);
      expect(p1Pagination['totalItems'], 5);
      expect(p1Pagination['totalPages'], 3);
      expect(p1Pagination['hasMore'], isTrue);

      final page3Res = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/search?q=Synthwave&page=3&limit=2',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(page3Res.statusCode, 200);
      final p3Data =
          (jsonDecode(await page3Res.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final p3Results = (p3Data['results'] as List<Object?>)
          .cast<Map<String, Object?>>();
      final p3Pagination = p3Data['pagination'] as Map<String, Object?>;
      expect(p3Results, hasLength(1));
      expect(p3Pagination['hasMore'], isFalse);
      expect(
        p1Results.map((r) => r['id']),
        isNot(contains(p3Results.first['id'])),
      );
    });

    test('enforces strict user ownership isolation and whitespace/case deduplication on recent searches', () async {
      final headersA = <String, String>{
        'authorization': 'Bearer $userAToken',
        'content-type': 'application/json',
      };
      final headersB = <String, String>{
        'authorization': 'Bearer $userBToken',
        'content-type': 'application/json',
      };

      // User A saves via search query (`save=true`) and receives canonical savedRecentSearch ID.
      final searchSaveRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/search?q=Kaelen%20%20%20Vance&save=true',
          ),
          headers: headersA,
        ),
      );
      expect(searchSaveRes.statusCode, 200);
      final searchData =
          (jsonDecode(await searchSaveRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final savedRecord =
          searchData['savedRecentSearch'] as Map<String, Object?>;
      final userASearchId = savedRecord['id'] as String;
      expect(savedRecord['query'], 'Kaelen Vance');

      // Duplicate with different case & spacing upserts without creating duplicate entry.
      await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: headersA,
          body: jsonEncode(<String, Object?>{'query': '  kaelen   vance  '}),
        ),
      );
      expect(
        store.recentSearches.where((r) => r.userId == 'usr_a'),
        hasLength(1),
      );

      // User B saves their own entry.
      await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: headersB,
          body: jsonEncode(<String, Object?>{'query': 'Lo-Fi Study'}),
        ),
      );

      // User B GET /recent sees ONLY User B's history.
      final listB = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: headersB,
        ),
      );
      expect(listB.statusCode, 200);
      final itemsB =
          ((jsonDecode(await listB.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['recentSearches']
              as List<Object?>;
      expect(itemsB, hasLength(1));
      expect((itemsB.first as Map<String, Object?>)['query'], 'Lo-Fi Study');

      // User B cannot delete User A's search entry -> 404.
      final crossDelete = await handler(
        Request(
          'DELETE',
          Uri.parse(
            'http://localhost:8080/api/v1/search/recent/$userASearchId',
          ),
          headers: headersB,
        ),
      );
      expect(crossDelete.statusCode, 404);
      expect(
        store.recentSearches.any((r) => r.searchId == userASearchId),
        isTrue,
      );

      // User B Clear All clears ONLY User B's history, leaving User A intact.
      final clearB = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: headersB,
        ),
      );
      expect(clearB.statusCode, 200);
      expect(store.recentSearches.where((r) => r.userId == 'usr_b'), isEmpty);
      expect(
        store.recentSearches.where((r) => r.userId == 'usr_a'),
        hasLength(1),
      );
    });

    test('enforces strict user ownership isolation and whitespace/case deduplication on recent searches', () async {
      final headersA = <String, String>{
        'authorization': 'Bearer $userAToken',
        'content-type': 'application/json',
      };
      final headersB = <String, String>{
        'authorization': 'Bearer $userBToken',
        'content-type': 'application/json',
      };

      // User A saves via search query (`save=true`) and receives canonical savedRecentSearch ID.
      final searchSaveRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/search?q=Kaelen%20%20%20Vance&save=true',
          ),
          headers: headersA,
        ),
      );
      expect(searchSaveRes.statusCode, 200);
      final searchData =
          (jsonDecode(await searchSaveRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final savedRecord =
          searchData['savedRecentSearch'] as Map<String, Object?>;
      final userASearchId = savedRecord['id'] as String;
      expect(savedRecord['query'], 'Kaelen Vance');

      // Duplicate with different case & spacing upserts without creating duplicate entry.
      await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: headersA,
          body: jsonEncode(<String, Object?>{'query': '  kaelen   vance  '}),
        ),
      );
      expect(
        store.recentSearches.where((r) => r.userId == 'usr_a'),
        hasLength(1),
      );

      // User B saves their own entry.
      await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: headersB,
          body: jsonEncode(<String, Object?>{'query': 'Lo-Fi Study'}),
        ),
      );

      // User B GET /recent sees ONLY User B's history.
      final listB = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: headersB,
        ),
      );
      expect(listB.statusCode, 200);
      final itemsB =
          ((jsonDecode(await listB.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['recentSearches']
              as List<Object?>;
      expect(itemsB, hasLength(1));
      expect((itemsB.first as Map<String, Object?>)['query'], 'Lo-Fi Study');

      // User B cannot delete User A's search entry -> 404.
      final crossDelete = await handler(
        Request(
          'DELETE',
          Uri.parse(
            'http://localhost:8080/api/v1/search/recent/$userASearchId',
          ),
          headers: headersB,
        ),
      );
      expect(crossDelete.statusCode, 404);
      expect(
        store.recentSearches.any((r) => r.searchId == userASearchId),
        isTrue,
      );

      // User B Clear All clears ONLY User B's history, leaving User A intact.
      final clearB = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: headersB,
        ),
      );
      expect(clearB.statusCode, 200);
      expect(store.recentSearches.where((r) => r.userId == 'usr_b'), isEmpty);
      expect(
        store.recentSearches.where((r) => r.userId == 'usr_a'),
        hasLength(1),
      );
    });

    test('supports recent searches lifecycle (explore, save/dedupe, delete one, clear all) and enforces auth', () async {
      final unauth = await handler(
        Request('GET', Uri.parse('http://localhost:8080/api/v1/search/recent')),
      );
      expect(unauth.statusCode, 401);

      final authHeaders = <String, String>{
        'authorization': 'Bearer $userAToken',
        'content-type': 'application/json',
      };

      final save1 = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: authHeaders,
          body: jsonEncode(<String, Object?>{'query': 'Kaelen Vance'}),
        ),
      );
      expect(save1.statusCode, 201);
      final saved1 =
          (jsonDecode(await save1.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final id1 = saved1['id'] as String;

      // Deduplicate same query case-insensitively.
      await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: authHeaders,
          body: jsonEncode(<String, Object?>{'query': 'kaelen vance'}),
        ),
      );
      await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: authHeaders,
          body: jsonEncode(<String, Object?>{'query': '432Hz Study Waves'}),
        ),
      );

      final exploreRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/search/explore'),
          headers: authHeaders,
        ),
      );
      expect(exploreRes.statusCode, 200);
      final exploreData =
          (jsonDecode(await exploreRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(exploreData['promptGenerators'], isNotEmpty);
      expect(exploreData['archetypes'], hasLength(6));
      expect(exploreData['recentSearches'], hasLength(2));

      // Delete one item.
      final delOne = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/search/recent/$id1'),
          headers: authHeaders,
        ),
      );
      expect(delOne.statusCode, 200);
      expect(store.recentSearches, hasLength(1));

      // Clear all.
      final clearAll = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/search/recent'),
          headers: authHeaders,
        ),
      );
      expect(clearAll.statusCode, 200);
      expect(store.recentSearches, isEmpty);
    });
  });
}
