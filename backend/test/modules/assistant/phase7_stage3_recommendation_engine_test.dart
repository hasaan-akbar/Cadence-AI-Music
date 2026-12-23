import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _Phase73Store
    implements
        AssistantRepository,
        AssistantUserSignalsRepository,
        RecommendationSnapshotRepository,
        UserPreferencesRepository,
        SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, UserPreferencesModel> preferences =
      <String, UserPreferencesModel>{};
  final Map<String, UserListeningSignals> signalsByUser =
      <String, UserListeningSignals>{};
  final List<AssistantMessageRecord> messages = <AssistantMessageRecord>[];
  final List<AssistantTrackRecord> catalogTracks = <AssistantTrackRecord>[];
  final List<Map<String, Object?>> savedSnapshots = <Map<String, Object?>>[];

  @override
  Future<List<AssistantMessageRecord>> fetchMessages({
    required String userId,
    int limit = 50,
    String? conversationId,
  }) async {
    return messages
        .where(
          (m) =>
              m.userId == userId &&
              (conversationId == null || m.conversationId == conversationId),
        )
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<List<AssistantMessageRecord>> findByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  }) async => const <AssistantMessageRecord>[];

  @override
  Future<AssistantMessageRecord?> findMessageById(String messageId) async =>
      null;

  @override
  Future<AssistantMessageRecord> saveMessage(
    AssistantMessageRecord message,
  ) async {
    messages.add(message);
    return message;
  }

  @override
  Future<bool> deleteMessage({
    required String userId,
    required String messageId,
  }) async => false;

  @override
  Future<int> clearUserMessages(String userId, {String? conversationId}) async =>
      0;

  @override
  Future<List<AssistantTrackRecord>> searchCatalogTracks({
    List<String> keywords = const <String>[],
    int? minBpm,
    int? maxBpm,
    String? language,
    int limit = 6,
  }) async {
    final matches = catalogTracks.where((track) {
      if (language != null &&
          language.isNotEmpty &&
          track.language.toLowerCase() != language.toLowerCase()) {
        return false;
      }
      if (minBpm != null && (track.bpm == null || track.bpm! < minBpm)) {
        return false;
      }
      if (maxBpm != null && (track.bpm == null || track.bpm! > maxBpm)) {
        return false;
      }
      if (keywords.isEmpty) return true;
      final haystack = [
        track.title,
        track.artistName,
        track.albumTitle ?? '',
        ...track.genres,
      ].join(' ').toLowerCase();
      return keywords.any((k) => haystack.contains(k.toLowerCase()));
    }).toList();

    final selected = matches.isNotEmpty ? matches : catalogTracks;
    return selected.take(limit).toList(growable: false);
  }

  @override
  Future<List<String>> fetchLikedTrackIds(String userId, {int limit = 50}) async =>
      signalsByUser[userId]?.likedTrackIds ?? const <String>[];

  @override
  Future<List<String>> fetchRecentArtistNames(
    String userId, {
    int limit = 10,
  }) async => signalsByUser[userId]?.recentArtistNames ?? const <String>[];

  @override
  Future<UserListeningSignals> fetchUserListeningSignals(
    String userId, {
    bool includeListeningHistory = true,
  }) async {
    return signalsByUser[userId] ?? const UserListeningSignals();
  }

  @override
  Future<void> saveSnapshot({
    required String userId,
    required String category,
    required List<String> trackIds,
    required String strategy,
    required DateTime generatedAt,
  }) async {
    savedSnapshots.add(<String, Object?>{
      'userId': userId,
      'category': category,
      'trackIds': trackIds,
      'strategy': strategy,
    });
  }

  @override
  Future<UserPreferencesModel?> findPreferencesByUserId(String userId) async =>
      preferences[userId];

  @override
  Future<UserPreferencesModel?> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  }) async => preferences[userId];

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'phase-7-3-recommendation-engine-secret-32';
  late _Phase73Store store;
  late String activeUserToken;
  late String coldUserToken;
  late Handler handler;

  setUp(() {
    const security = SecurityConfig(
      jwtSecret: testSecret,
      accessTokenExpiry: '15m',
      refreshTokenExpiry: '30d',
      corsAllowedOrigins: <String>['*'],
    );
    const aiConfig = AiProviderConfig(
      provider: 'catalog_assistant',
      maxPromptLength: 500,
      rateLimitPerMinute: 40,
      recommendationLimit: 6,
      personalizationEnabled: true,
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
      ai: aiConfig,
    );

    store = _Phase73Store();
    store.users['usr_active'] = const AuthUserRecord(
      userId: 'usr_active',
      email: 'active@cadence.ai',
      displayName: 'Active Listener',
      role: 'listener',
      accountStatus: 'active',
    );
    store.users['usr_cold'] = const AuthUserRecord(
      userId: 'usr_cold',
      email: 'cold@cadence.ai',
      displayName: 'New User',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses_active'] = AuthSessionRecord(
      sessionId: 'ses_active',
      userId: 'usr_active',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    store.sessions['ses_cold'] = AuthSessionRecord(
      sessionId: 'ses_cold',
      userId: 'usr_cold',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );

    store.preferences['usr_active'] = const UserPreferencesModel(
      userId: 'usr_active',
      favoriteGenres: <String>['Ambient', 'Lo-Fi'],
      preferredLanguage: 'en',
      personalizationEnabled: true,
      privateSession: false,
    );
    store.preferences['usr_cold'] = const UserPreferencesModel(
      userId: 'usr_cold',
      favoriteGenres: <String>[],
      preferredLanguage: 'en',
      personalizationEnabled: true,
      privateSession: false,
    );

    store.signalsByUser['usr_active'] = const UserListeningSignals(
      likedTrackIds: <String>['trk_fav_1'],
      followedArtistIds: <String>['art_1'],
      followedArtistNames: <String>['Kaelen Vance'],
      recentTrackIds: <String>['trk_fav_1'],
      recentArtistNames: <String>['Kaelen Vance'],
      completedTrackIds: <String>['trk_fav_1'],
      skippedTrackIds: <String>['trk_skipped'],
      playlistTrackIds: <String>['trk_pl_1'],
    );
    store.signalsByUser['usr_cold'] = const UserListeningSignals();

    // Includes duplicates, an unavailable track (empty audioUrl), skipped track,
    // regional Pakistani/Urdu artist, and diverse artists for pagination.
    store.catalogTracks.addAll(const <AssistantTrackRecord>[
      AssistantTrackRecord(
        trackId: 'trk_fav_1',
        title: 'Silicon Dusk',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        audioUrl: 'https://cdn.cadence.local/silicon.mp3',
        durationSeconds: 240,
        language: 'en',
        bpm: 118,
        genres: <String>['Ambient', 'Electronic'],
      ),
      // Duplicate trackId should be deduplicated
      AssistantTrackRecord(
        trackId: 'trk_fav_1',
        title: 'Silicon Dusk (Duplicate)',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        audioUrl: 'https://cdn.cadence.local/silicon.mp3',
        durationSeconds: 240,
        language: 'en',
        bpm: 118,
        genres: <String>['Ambient'],
      ),
      // Unavailable track (empty audioUrl) must be excluded
      AssistantTrackRecord(
        trackId: 'trk_unavailable',
        title: 'Broken Stream',
        artistId: 'art_99',
        artistName: 'Ghost Artist',
        audioUrl: '',
        durationSeconds: 180,
        language: 'en',
        bpm: 118,
        genres: <String>['Ambient'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_similar_1',
        title: 'Drift Horizon',
        artistId: 'art_2',
        artistName: 'Nadia Noor',
        audioUrl: 'https://cdn.cadence.local/drift.mp3',
        durationSeconds: 210,
        language: 'en',
        bpm: 112,
        genres: <String>['Ambient', 'Lo-Fi'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_pl_1',
        title: 'Midnight Analog',
        artistId: 'art_3',
        artistName: 'Sora Takahashi',
        audioUrl: 'https://cdn.cadence.local/midnight.mp3',
        durationSeconds: 225,
        language: 'en',
        bpm: 98,
        genres: <String>['Lo-Fi', 'Chill'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_pk_1',
        title: 'Sham-e-Sukun',
        artistId: 'art_pk',
        artistName: 'Zainab Tariq',
        audioUrl: 'https://cdn.cadence.local/sham.mp3',
        durationSeconds: 235,
        language: 'ur',
        bpm: 90,
        genres: <String>['Sufi', 'Acoustic'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_skipped',
        title: 'Harsh Static',
        artistId: 'art_4',
        artistName: 'Noise Lab',
        audioUrl: 'https://cdn.cadence.local/harsh.mp3',
        durationSeconds: 190,
        language: 'en',
        bpm: 165,
        genres: <String>['Ambient'],
      ),
    ]);

    final jwt = JwtTokenService(security);
    activeUserToken = jwt.issueAccessToken(
      userId: 'usr_active',
      sessionId: 'ses_active',
      role: 'listener',
    );
    coldUserToken = jwt.issueAccessToken(
      userId: 'usr_cold',
      sessionId: 'ses_cold',
      role: 'listener',
    );

    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
    );
    final preferenceService = UserPreferenceContextService(
      preferencesRepository: store,
      signalsRepository: store,
      config: aiConfig,
    );
    final recommendationService = AiRecommendationService(
      repository: store,
      snapshotRepository: store,
      config: aiConfig,
    );
    final assistantService = AssistantService(
      repository: store,
      gateway: ConfiguredAssistantAiGateway(config: aiConfig),
      config: aiConfig,
      preferenceContextService: preferenceService,
      recommendationService: recommendationService,
    );

    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(
          HealthController(
            config: config,
            databaseHealthCheck: DatabaseHealthCheck(
              MongoConnection.fromConfig(config),
            ),
          ),
        ),
        assistantRouter: AssistantRoutes(
          sessionService: sessionService,
          controller: AssistantController(service: assistantService),
        ).router,
      ),
    ).buildHandler();
  });

  group('Phase 7.3 Discovery Categories, Duplicate & Availability Filtering', () {
    test(
      'returns all 6 discovery categories, filters unavailable/duplicate tracks, penalizes skipped, and persists snapshot',
      () async {
        final res = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost/api/v1/assistant/recommendations/feed'),
            headers: <String, String>{'authorization': 'Bearer $activeUserToken'},
          ),
        );
        expect(res.statusCode, 200);
        final data =
            (jsonDecode(await res.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(data['personalizationApplied'], isTrue);
        expect(data['isFallback'], isFalse);

        final sections = (data['sections'] as List).cast<Map<String, dynamic>>();
        expect(sections.length, 6);
        final ids = sections.map((s) => s['id']).toList();
        expect(ids, RecommendationCategoryId.all);

        // Snapshot persisted in MongoDB repository
        expect(store.savedSnapshots, isNotEmpty);

        // No section contains unavailable track or duplicate trackIds
        for (final section in sections) {
          final items = (section['items'] as List).cast<Map<String, dynamic>>();
          final trackIds = items
              .map((i) => (i['track'] as Map)['trackId'] as String)
              .toList();
          expect(trackIds, isNot(contains('trk_unavailable')));
          expect(trackIds.toSet().length, trackIds.length);
        }

        // Discover New Artists excludes known artist Kaelen Vance
        final discoverNew = sections.firstWhere(
          (s) => s['id'] == RecommendationCategoryId.discoverNewArtists,
        );
        final newArtists = (discoverNew['items'] as List)
            .map((i) => ((i as Map)['track'] as Map)['artistName'])
            .toList();
        expect(newArtists, isNot(contains('Kaelen Vance')));

        // Similar To Your Favorites excludes already-liked trk_fav_1
        final similarFavs = sections.firstWhere(
          (s) => s['id'] == RecommendationCategoryId.similarToYourFavorites,
        );
        final simFavIds = (similarFavs['items'] as List)
            .map((i) => ((i as Map)['track'] as Map)['trackId'])
            .toList();
        expect(simFavIds, isNot(contains('trk_fav_1')));

        // Skipped track is ranked below non-skipped Ambient/Lo-Fi tracks
        final recForYou = sections.firstWhere(
          (s) => s['id'] == RecommendationCategoryId.recommendedForYou,
        );
        final topTrackId =
            (((recForYou['items'] as List).first as Map)['track']
                as Map)['trackId'];
        expect(topTrackId, isNot('trk_skipped'));
      },
    );

    test('provides honest fallback recommendations for users with empty listening history', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/assistant/recommendations/feed'),
          headers: <String, String>{'authorization': 'Bearer $coldUserToken'},
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(data['isFallback'], isTrue);
      expect(data['personalizationApplied'], isFalse);
      final sections = (data['sections'] as List).cast<Map<String, dynamic>>();
      expect(sections.first['items'], isNotEmpty);
      expect(sections.first['strategy'], 'fallback_trending');
    });

    test('supports pagination across category recommendations and validates invalid params', () async {
      final page1 = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/feed?category=recommended_for_you&limit=2&page=1',
          ),
          headers: <String, String>{'authorization': 'Bearer $activeUserToken'},
        ),
      );
      expect(page1.statusCode, 200);
      final sec1 =
          (((jsonDecode(await page1.readAsString())
                      as Map<String, dynamic>)['data']
                  as Map<String, dynamic>)['sections']
              as List).first as Map<String, dynamic>;
      expect((sec1['items'] as List).length, 2);
      expect(sec1['hasMore'], isTrue);

      final page2 = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/feed?category=recommended_for_you&limit=2&page=2',
          ),
          headers: <String, String>{'authorization': 'Bearer $activeUserToken'},
        ),
      );
      expect(page2.statusCode, 200);
      final sec2 =
          (((jsonDecode(await page2.readAsString())
                      as Map<String, dynamic>)['data']
                  as Map<String, dynamic>)['sections']
              as List).first as Map<String, dynamic>;
      expect((sec2['items'] as List), isNotEmpty);

      // Invalid category -> 400
      final badCat = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/feed?category=unknown_bucket',
          ),
          headers: <String, String>{'authorization': 'Bearer $activeUserToken'},
        ),
      );
      expect(badCat.statusCode, 400);

      // Unauthenticated -> 401
      final unauth = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/assistant/recommendations/feed'),
        ),
      );
      expect(unauth.statusCode, 401);
    });
  });

  group('Phase 7.3 Similar Tracks & AI Assistant Natural-Language Integration', () {
    test('returns similar tracks by genre & tempo, excludes seed track, and returns 404 for unknown seed', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/similar/trk_fav_1?limit=3&page=1',
          ),
          headers: <String, String>{'authorization': 'Bearer $activeUserToken'},
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect((data['seedTrack'] as Map)['trackId'], 'trk_fav_1');
      final items = (data['items'] as List).cast<Map<String, dynamic>>();
      expect(items, isNotEmpty);
      expect(
        items.map((i) => (i['track'] as Map)['trackId']),
        isNot(contains('trk_fav_1')),
      );
      // Drift Horizon shares Ambient genre and close BPM (112 vs 118) -> #1
      expect((items.first['track'] as Map)['trackId'], 'trk_similar_1');

      final missing = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/similar/nonexistent_id',
          ),
          headers: <String, String>{'authorization': 'Bearer $activeUserToken'},
        ),
      );
      expect(missing.statusCode, 404);
    });

    test('AI Assistant handles natural-language recommendation prompts', () async {
      // 1. "Find new Pakistani artists" -> returns Urdu/Pakistani track trk_pk_1
      final pkRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/messages'),
          headers: <String, String>{
            'authorization': 'Bearer $activeUserToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{
            'prompt': 'Find new Pakistani artists',
          }),
        ),
      );
      expect(pkRes.statusCode, 201);
      final pkData =
          (jsonDecode(await pkRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(pkData['recommendedTrackIds'], contains('trk_pk_1'));

      // 2. "Recommend songs like my favorites" -> returns similar non-liked tracks
      final favRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/messages'),
          headers: <String, String>{
            'authorization': 'Bearer $activeUserToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{
            'prompt': 'Recommend songs like my favorites',
          }),
        ),
      );
      expect(favRes.statusCode, 201);
      final favData =
          (jsonDecode(await favRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(favData['proposal'], isNotNull);
      expect(favData['recommendedTrackIds'], isNot(contains('trk_fav_1')));

      // 3. "Suggest something similar to my current song" -> excludes active track
      final simRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/messages'),
          headers: <String, String>{
            'authorization': 'Bearer $activeUserToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{
            'prompt': 'Suggest something similar to my current song',
            'context': <String, dynamic>{
              'activeTrackId': 'trk_fav_1',
              'activeTrackTitle': 'Silicon Dusk',
              'activeArtistName': 'Kaelen Vance',
            },
          }),
        ),
      );
      expect(simRes.statusCode, 201);
      final simData =
          (jsonDecode(await simRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(simData['proposal'], isNotNull);
      expect(simData['recommendedTrackIds'], isNot(contains('trk_fav_1')));
    });
  });
}
