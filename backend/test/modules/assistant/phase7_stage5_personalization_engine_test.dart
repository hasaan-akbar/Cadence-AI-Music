import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _Phase75Store
    implements
        AssistantRepository,
        PersonalizationRepository,
        UserPreferencesRepository,
        SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, UserPreferencesModel> preferences =
      <String, UserPreferencesModel>{};
  final List<AssistantTrackRecord> catalogTracks = <AssistantTrackRecord>[];
  final List<ListeningInteractionEvent> events = <ListeningInteractionEvent>[];

  @override
  Future<int> insertEvents(List<ListeningInteractionEvent> batch) async {
    events.addAll(batch);
    return batch.length;
  }

  @override
  Future<List<ListeningInteractionEvent>> fetchEvents({
    required String userId,
    DateTime? sinceUtc,
    int limit = 500,
  }) async {
    final owned = events
        .where(
          (e) =>
              e.userId == userId &&
              (sinceUtc == null || !e.occurredAt.isBefore(sinceUtc)),
        )
        .toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return owned.take(limit).toList(growable: false);
  }

  @override
  Future<int> clearUserEvents(String userId) async {
    final before = events.length;
    events.removeWhere((e) => e.userId == userId);
    return before - events.length;
  }

  @override
  Future<List<AssistantMessageRecord>> fetchMessages({
    required String userId,
    int limit = 50,
    String? conversationId,
  }) async => const <AssistantMessageRecord>[];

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
  ) async => message;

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
  }) async => catalogTracks.take(limit).toList(growable: false);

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
  const testSecret = 'phase-7-5-personalization-engine-secret-32';
  late _Phase75Store store;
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
    const aiConfig = AiProviderConfig(
      provider: 'catalog_assistant',
      maxPromptLength: 500,
      rateLimitPerMinute: 60,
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

    store = _Phase75Store();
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
    store.preferences['usr_a'] = const UserPreferencesModel(
      userId: 'usr_a',
      personalizationEnabled: true,
      privateSession: false,
      saveListeningHistory: true,
    );
    store.preferences['usr_b'] = const UserPreferencesModel(
      userId: 'usr_b',
      personalizationEnabled: true,
      privateSession: true,
      saveListeningHistory: false,
    );

    store.catalogTracks.addAll(const <AssistantTrackRecord>[
      AssistantTrackRecord(
        trackId: 'trk_neutral',
        title: 'Neutral Track',
        artistId: 'art_neutral',
        artistName: 'Neutral Artist',
        audioUrl: 'https://cdn.cadence.local/neutral.mp3',
        durationSeconds: 200,
        bpm: 105,
        genres: <String>['Pop'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_fav_artist',
        title: 'Warm Horizon',
        artistId: 'art_nadia',
        artistName: 'Nadia Noor',
        audioUrl: 'https://cdn.cadence.local/warm.mp3',
        durationSeconds: 215,
        bpm: 96,
        genres: <String>['Lo-Fi', 'Ambient'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_disliked',
        title: 'Unwanted Noise',
        artistId: 'art_noise',
        artistName: 'Static Crew',
        audioUrl: 'https://cdn.cadence.local/noise.mp3',
        durationSeconds: 180,
        bpm: 150,
        genres: <String>['Hardstyle'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_skipped_often',
        title: 'Repeatedly Skipped',
        artistId: 'art_skip',
        artistName: 'Skip Artist',
        audioUrl: 'https://cdn.cadence.local/skip.mp3',
        durationSeconds: 190,
        bpm: 140,
        genres: <String>['Hardstyle'],
      ),
    ]);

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

    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
    );
    final engine = PersonalizationEngineService(
      repository: store,
      preferencesRepository: store,
    );
    final preferenceService = UserPreferenceContextService(
      preferencesRepository: store,
      personalizationEngine: engine,
      config: aiConfig,
    );
    final recommendationService = AiRecommendationService(
      repository: store,
      config: aiConfig,
    );
    final assistantService = AssistantService(
      repository: store,
      gateway: ConfiguredAssistantAiGateway(config: aiConfig),
      config: aiConfig,
      preferenceContextService: preferenceService,
      personalizationEngine: engine,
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

  test(
    'tracks batched events, updates profile & insights, adapts recommendations, enforces privacy & isolation, and clears history',
    () async {
      // 1. User A submits a batch covering all event types
      final now = DateTime.now().toUtc();
      final batchRes = await handler(
        Request(
          'POST',
          Uri.parse(
            'http://localhost/api/v1/assistant/personalization/events',
          ),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{
            'events': <Map<String, dynamic>>[
              <String, dynamic>{
                'eventType': ListeningEventType.songPlayed,
                'trackId': 'trk_fav_artist',
                'trackTitle': 'Warm Horizon',
                'artistId': 'art_nadia',
                'artistName': 'Nadia Noor',
                'genres': <String>['Lo-Fi', 'Ambient'],
                'category': 'focus',
                'listenedSeconds': 215,
                'occurredAt': now.toIso8601String(),
              },
              <String, dynamic>{
                'eventType': ListeningEventType.songCompleted,
                'trackId': 'trk_fav_artist',
                'trackTitle': 'Warm Horizon',
                'artistId': 'art_nadia',
                'artistName': 'Nadia Noor',
                'genres': <String>['Lo-Fi'],
                'occurredAt': now.toIso8601String(),
              },
              <String, dynamic>{
                'eventType': ListeningEventType.songLiked,
                'trackId': 'trk_fav_artist',
                'trackTitle': 'Warm Horizon',
                'artistId': 'art_nadia',
                'artistName': 'Nadia Noor',
                'genres': <String>['Lo-Fi'],
              },
              <String, dynamic>{
                'eventType': ListeningEventType.artistFollowed,
                'artistId': 'art_nadia',
                'artistName': 'Nadia Noor',
                'genres': <String>['Lo-Fi'],
              },
              <String, dynamic>{
                'eventType': ListeningEventType.songAddedToPlaylist,
                'trackId': 'trk_fav_artist',
                'trackTitle': 'Warm Horizon',
                'artistName': 'Nadia Noor',
                'genres': <String>['Lo-Fi'],
              },
              <String, dynamic>{
                'eventType': ListeningEventType.musicSearched,
                'searchQuery': 'warm lofi',
                'genres': <String>['Lo-Fi'],
              },
              <String, dynamic>{
                'eventType': ListeningEventType.songDisliked,
                'trackId': 'trk_disliked',
                'trackTitle': 'Unwanted Noise',
                'artistName': 'Static Crew',
                'genres': <String>['Hardstyle'],
              },
              <String, dynamic>{
                'eventType': ListeningEventType.songSkipped,
                'trackId': 'trk_skipped_often',
                'trackTitle': 'Repeatedly Skipped',
                'artistName': 'Skip Artist',
                'genres': <String>['Hardstyle'],
                'listenedSeconds': 5,
              },
              <String, dynamic>{
                'eventType': ListeningEventType.songSkipped,
                'trackId': 'trk_skipped_often',
                'trackTitle': 'Repeatedly Skipped',
                'artistName': 'Skip Artist',
                'genres': <String>['Hardstyle'],
                'listenedSeconds': 4,
              },
            ],
          }),
        ),
      );
      expect(batchRes.statusCode, 200);
      expect(
        ((jsonDecode(await batchRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['recordedCount'],
        9,
      );

      // 2. User B has privateSession=true -> 0 writes persisted
      final privateRes = await handler(
        Request(
          'POST',
          Uri.parse(
            'http://localhost/api/v1/assistant/personalization/events',
          ),
          headers: <String, String>{
            'authorization': 'Bearer $userBToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{
            'eventType': ListeningEventType.songPlayed,
            'trackId': 'trk_neutral',
          }),
        ),
      );
      expect(privateRes.statusCode, 200);
      final privData =
          (jsonDecode(await privateRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(privData['recordedCount'], 0);
      expect(privData['skippedReason'], 'privacy_disabled');

      // 3. Profile aggregation accuracy for User A
      final profileRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/personalization/profile',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(profileRes.statusCode, 200);
      final profile =
          (jsonDecode(await profileRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(profile['preferredGenres'], contains('Lo-Fi'));
      expect(
        ((profile['favoriteArtists'] as List).first as Map)['artistName'],
        'Nadia Noor',
      );
      expect(profile['dislikedTrackIds'], contains('trk_disliked'));
      expect(profile['repeatedlySkippedTrackIds'], contains('trk_skipped_often'));
      expect((profile['listeningPatterns'] as Map)['completionRate'], 1.0);

      // 4. Adaptive recommendations: Nadia Noor ranks #1, disliked track excluded,
      //    repeatedly skipped track ranks below Neutral Track.
      final recRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/recommendations'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{'limit': 6}),
        ),
      );
      expect(recRes.statusCode, 200);
      final recItems =
          ((jsonDecode(await recRes.readAsString())
                      as Map<String, dynamic>)['data']
                  as Map<String, dynamic>)['items']
              as List;
      final recIds = recItems
          .map((i) => ((i as Map)['track'] as Map)['trackId'] as String)
          .toList();
      expect(recIds.first, 'trk_fav_artist');
      expect(recIds, isNot(contains('trk_disliked')));
      expect(
        recIds.indexOf('trk_neutral') < recIds.indexOf('trk_skipped_often'),
        isTrue,
      );

      // 5. Insights aggregation accuracy + strict user isolation (User B sees hasData=false)
      final insightsA = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/personalization/insights?days=30',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(insightsA.statusCode, 200);
      final insDataA =
          (jsonDecode(await insightsA.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(insDataA['hasData'], isTrue);
      expect(insDataA['mostPlayedArtists'], isNotEmpty);
      expect(insDataA['listeningActivityOverTime'], isNotEmpty);
      expect(insDataA['recentlyDiscoveredMusic'], isNotEmpty);

      final insightsB = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/personalization/insights',
          ),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(insightsB.statusCode, 200);
      expect(
        ((jsonDecode(await insightsB.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['hasData'],
        isFalse,
      );

      // 6. Clear history removes User A's events cleanly
      final clearRes = await handler(
        Request(
          'DELETE',
          Uri.parse(
            'http://localhost/api/v1/assistant/personalization/history',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(clearRes.statusCode, 200);
      expect(
        ((jsonDecode(await clearRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['deletedCount'],
        9,
      );
      expect(store.events, isEmpty);
    },
  );

  test('validates invalid eventType (400) and rejects unauthenticated requests (401)', () async {
    final unauth = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/api/v1/assistant/personalization/profile'),
      ),
    );
    expect(unauth.statusCode, 401);

    final badEvent = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/personalization/events'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{'eventType': 'unsupported_action'}),
      ),
    );
    expect(badEvent.statusCode, 400);
  });
}
