import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryHomeStore implements HomeDiscoveryRepository, SessionRepository {
  final Map<String, CatalogTrackRecord> tracks = <String, CatalogTrackRecord>{};
  final Map<String, List<String>> favoriteGenresByUser =
      <String, List<String>>{};
  final Map<String, List<String>> historyByUser = <String, List<String>>{};
  final Map<String, Set<String>> likesByUser = <String, Set<String>>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};

  @override
  Future<List<CatalogTrackRecord>> fetchCatalogTracks({
    String? category,
    int limit = 40,
  }) async {
    final all = tracks.values.where((t) {
      if (category == null ||
          category.isEmpty ||
          category.toLowerCase() == 'all') {
        return true;
      }
      return t.categories.any((c) => c.toLowerCase() == category.toLowerCase());
    }).toList()..sort((a, b) => b.trendingScore.compareTo(a.trendingScore));
    return all.take(limit).toList(growable: false);
  }

  @override
  Future<CatalogTrackRecord?> findTrackById(String trackId) async =>
      tracks[trackId];

  @override
  Future<List<String>> fetchUserFavoriteGenres(String userId) async =>
      favoriteGenresByUser[userId] ?? const <String>[];

  @override
  Future<List<CatalogTrackRecord>> fetchRecentlyPlayedTracks(
    String userId, {
    int limit = 10,
  }) async {
    final ids = historyByUser[userId] ?? const <String>[];
    final seen = <String>{};
    final result = <CatalogTrackRecord>[];
    for (final id in ids) {
      if (seen.add(id) && tracks.containsKey(id)) {
        result.add(tracks[id]!);
        if (result.length >= limit) break;
      }
    }
    return result;
  }

  @override
  Future<Set<String>> fetchLikedTrackIds(String userId) async =>
      Set<String>.from(likesByUser[userId] ?? const <String>{});

  @override
  Future<void> recordListeningHistory({
    required String userId,
    required String trackId,
    required int listenedSeconds,
    required String source,
  }) async {
    final list = historyByUser.putIfAbsent(userId, () => <String>[]);
    list.insert(0, trackId);
    final existing = tracks[trackId];
    if (existing != null) {
      tracks[trackId] = CatalogTrackRecord(
        trackId: existing.trackId,
        title: existing.title,
        artistId: existing.artistId,
        artistName: existing.artistName,
        albumId: existing.albumId,
        albumTitle: existing.albumTitle,
        audioUrl: existing.audioUrl,
        artworkUrl: existing.artworkUrl,
        durationSeconds: existing.durationSeconds,
        language: existing.language,
        genres: existing.genres,
        categories: existing.categories,
        tags: existing.tags,
        subtitle: existing.subtitle,
        bpm: existing.bpm,
        isFeatured: existing.isFeatured,
        isAiSynthesized: existing.isAiSynthesized,
        trendingScore: existing.trendingScore,
        playCount: existing.playCount + 1,
      );
    }
  }

  @override
  Future<bool> toggleTrackLike({
    required String userId,
    required String trackId,
  }) async {
    final set = likesByUser.putIfAbsent(userId, () => <String>{});
    if (set.contains(trackId)) {
      set.remove(trackId);
      return false;
    }
    set.add(trackId);
    return true;
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-home-discovery-tests';
  late _InMemoryHomeStore store;
  late String validToken;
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

    store = _InMemoryHomeStore();
    store.users['usr_1'] = const AuthUserRecord(
      userId: 'usr_1',
      email: 'listener@cadence.ai',
      displayName: 'Elena Vance',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses_1'] = AuthSessionRecord(
      sessionId: 'ses_1',
      userId: 'usr_1',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    store.favoriteGenresByUser['usr_1'] = <String>['Tape Lo-Fi'];

    store.tracks['trk_feat'] = const CatalogTrackRecord(
      trackId: 'trk_feat',
      title: 'Hyperfocus Pulse 04',
      artistId: 'art_1',
      artistName: 'Cadence Neural',
      audioUrl: '/api/v1/media/trk_feat/stream',
      durationSeconds: 2520,
      genres: <String>['Ambient & Lo-Fi'],
      categories: <String>['AI Synthesized', 'Focus & Flow'],
      tags: <String>['Carbon Drift', 'Neon Static'],
      subtitle: 'Curated focus soundscape.',
      bpm: 128,
      isFeatured: true,
      isAiSynthesized: true,
      trendingScore: 950,
      playCount: 12000,
    );
    store.tracks['trk_lofi'] = const CatalogTrackRecord(
      trackId: 'trk_lofi',
      title: 'Analog Memories',
      artistId: 'art_2',
      artistName: 'Static Reverie',
      audioUrl: '/api/v1/media/trk_lofi/stream',
      durationSeconds: 198,
      genres: <String>['Tape Lo-Fi'],
      categories: <String>['Late Night', 'Focus & Flow'],
      isAiSynthesized: true,
      trendingScore: 700,
      playCount: 5400,
    );
    store.tracks['trk_trend'] = const CatalogTrackRecord(
      trackId: 'trk_trend',
      title: 'Vector Horizon',
      artistId: 'art_3',
      artistName: 'Lyra Collective',
      audioUrl: '/api/v1/media/trk_trend/stream',
      durationSeconds: 228,
      genres: <String>['Glitch Ambient'],
      categories: <String>['AI Synthesized'],
      isAiSynthesized: true,
      trendingScore: 990,
      playCount: 248000,
    );

    final jwtService = JwtTokenService(security);
    validToken = jwtService.issueAccessToken(
      userId: 'usr_1',
      sessionId: 'ses_1',
      role: 'listener',
      expiresIn: const Duration(minutes: 15),
    );

    final sessionService = AuthSessionService(
      tokenService: jwtService,
      sessionRepository: store,
    );
    final homeRoutes = HomeRoutes(
      sessionService: sessionService,
      controller: HomeController(
        discoveryService: HomeDiscoveryService(store),
        sessionService: sessionService,
      ),
    );

    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        homeRouter: homeRoutes.router,
        discoveryRouter: homeRoutes.discoveryRouter,
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  group('/api/v1/home endpoints', () {
    test('GET /feed serves guest catalogue and filters by category', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/home/feed?category=Late%20Night',
          ),
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(data['activeCategory'], 'Late Night');
      expect(data['recentlyPlayed'], isEmpty);
      final trending = data['trending'] as List<Object?>;
      expect(trending, hasLength(1));
      expect((trending.first as Map<String, Object?>)['id'], 'trk_lofi');
    });

    test('authenticated flow personalizes recommendations, records recently played, and toggles likes', () async {
      final authHeaders = <String, String>{
        'authorization': 'Bearer $validToken',
        'content-type': 'application/json',
      };

      // 1. Record recently played track.
      final playRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/home/recently-played'),
          headers: authHeaders,
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_trend',
            'listenedSeconds': 45,
          }),
        ),
      );
      expect(playRes.statusCode, 201);
      expect(store.tracks['trk_trend']!.playCount, 248001);

      // 2. Toggle like on trk_trend -> true.
      final likeRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/home/tracks/trk_trend/like'),
          headers: authHeaders,
        ),
      );
      expect(likeRes.statusCode, 200);
      final likeData =
          (jsonDecode(await likeRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(likeData['isLiked'], isTrue);

      // 3. Fetch personalized feed.
      final feedRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/home/feed'),
          headers: <String, String>{'authorization': 'Bearer $validToken'},
        ),
      );
      expect(feedRes.statusCode, 200);
      final data =
          (jsonDecode(await feedRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;

      final featured = data['featured'] as Map<String, Object?>;
      expect(featured['id'], 'trk_feat');

      final recent = data['recentlyPlayed'] as List<Object?>;
      expect(recent, hasLength(1));
      expect((recent.first as Map<String, Object?>)['id'], 'trk_trend');
      expect((recent.first as Map<String, Object?>)['isLiked'], isTrue);

      // Preference-matched Tape Lo-Fi track ranks first in recommendations.
      final recommended = data['recommended'] as List<Object?>;
      final topRec = recommended.first as Map<String, Object?>;
      expect(topRec['id'], 'trk_lofi');
      expect(topRec['recommendationReason'], 'Matches Tape Lo-Fi');

      // Trending is ranked by trendingScore descending.
      final trending = data['trending'] as List<Object?>;
      expect((trending.first as Map<String, Object?>)['id'], 'trk_trend');
      expect((trending.first as Map<String, Object?>)['rank'], 1);

      // Toggle like again -> false.
      final unlikeRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/home/tracks/trk_trend/like'),
          headers: authHeaders,
        ),
      );
      expect(unlikeRes.statusCode, 200);
      final unlikeData =
          (jsonDecode(await unlikeRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(unlikeData['isLiked'], isFalse);
    });

    test('rejects unauthenticated write endpoints with 401 and unknown tracks with 404', () async {
      final unauthPlay = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/home/recently-played'),
          body: jsonEncode(<String, Object?>{'trackId': 'trk_trend'}),
        ),
      );
      expect(unauthPlay.statusCode, 401);

      final missingTrack = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/home/tracks/missing_id/like'),
          headers: <String, String>{'authorization': 'Bearer $validToken'},
        ),
      );
      expect(missingTrack.statusCode, 404);
    });

    test('GET /api/v1/discovery/recommendations returns preference-ranked tracks with explanations and supports category aliases', () async {
      final authedRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/discovery/recommendations?category=AI%20Curated',
          ),
          headers: <String, String>{'authorization': 'Bearer $validToken'},
        ),
      );
      expect(authedRes.statusCode, 200);
      final data =
          (jsonDecode(await authedRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;

      expect(data['activeCategory'], 'AI Curated');
      expect(data['favoriteGenres'], <String>['Tape Lo-Fi']);

      final recs = data['recommendations'] as List<Object?>;
      expect(recs, isNotEmpty);
      final first = recs.first as Map<String, Object?>;
      expect(first['trackId'], 'trk_lofi');
      expect(first['reason'], 'Because you like Tape Lo-Fi');

      // Invalid bearer token returns 401.
      final badTokenRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/discovery/recommendations'),
          headers: const <String, String>{
            'authorization': 'Bearer invalid.jwt.token',
          },
        ),
      );
      expect(badTokenRes.statusCode, 401);
    });

    test('GET /api/v1/discovery/recommendations returns preference-ranked tracks with explanations and supports category aliases', () async {
      final authedRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/discovery/recommendations?category=AI%20Curated',
          ),
          headers: <String, String>{'authorization': 'Bearer $validToken'},
        ),
      );
      expect(authedRes.statusCode, 200);
      final data =
          (jsonDecode(await authedRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;

      expect(data['activeCategory'], 'AI Curated');
      expect(data['favoriteGenres'], <String>['Tape Lo-Fi']);

      final recs = data['recommendations'] as List<Object?>;
      expect(recs, isNotEmpty);
      final first = recs.first as Map<String, Object?>;
      expect(first['trackId'], 'trk_lofi');
      expect(first['reason'], 'Because you like Tape Lo-Fi');

      // Invalid bearer token returns 401.
      final badTokenRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/discovery/recommendations'),
          headers: const <String, String>{
            'authorization': 'Bearer invalid.jwt.token',
          },
        ),
      );
      expect(badTokenRes.statusCode, 401);
    });

    test('GET /api/v1/discovery/recommendations returns flowSummary, dailyArchetypes, similarArtists, and supports mood filtering', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/discovery/recommendations'),
          headers: <String, String>{'authorization': 'Bearer $validToken'},
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;

      final flow = data['flowSummary'] as Map<String, Object?>;
      expect(flow['trackCount'], greaterThan(0));
      expect(flow['totalDurationSeconds'], greaterThan(0));

      final artists = data['similarArtists'] as List<Object?>;
      expect(artists, isNotEmpty);
      final archetypes = data['dailyArchetypes'] as List<Object?>;
      expect(archetypes, isNotEmpty);

      // Mood filter narrows results and updates reason cleanly.
      final moodRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/discovery/recommendations?mood=Tape%20Lo-Fi',
          ),
          headers: <String, String>{'authorization': 'Bearer $validToken'},
        ),
      );
      expect(moodRes.statusCode, 200);
      final moodData =
          (jsonDecode(await moodRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(moodData['activeMood'], 'Tape Lo-Fi');
      final moodRecs = (moodData['recommendations'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(moodRecs, hasLength(1));
      expect(moodRecs.first['reason'], 'Matches Tape Lo-Fi mood');
    });

    test(
      'GET /api/v1/discovery/recommendations returns flowSummary, dailyArchetypes, similarArtists, and supports mood filtering',
      () async {
        final res = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/discovery/recommendations'),
            headers: <String, String>{'authorization': 'Bearer $validToken'},
          ),
        );
        expect(res.statusCode, 200);
        final data =
            (jsonDecode(await res.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;

        final flow = data['flowSummary'] as Map<String, Object?>;
        expect(flow['trackCount'], greaterThan(0));
        expect(flow['totalDurationSeconds'], greaterThan(0));

        final artists = data['similarArtists'] as List<Object?>;
        expect(artists, isNotEmpty);
        final archetypes = data['dailyArchetypes'] as List<Object?>;
        expect(archetypes, isNotEmpty);

        // Mood filter narrows results and updates reason cleanly.
        final moodRes = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/discovery/recommendations?mood=Tape%20Lo-Fi',
            ),
            headers: <String, String>{'authorization': 'Bearer $validToken'},
          ),
        );
        expect(moodRes.statusCode, 200);
        final moodData =
            (jsonDecode(await moodRes.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        expect(moodData['activeMood'], 'Tape Lo-Fi');
        final moodRecs = (moodData['recommendations'] as List<Object?>)
            .cast<Map<String, Object?>>();
        expect(moodRecs, hasLength(1));
        expect(moodRecs.first['reason'], 'Matches Tape Lo-Fi mood');
      },
    );
  });
}
