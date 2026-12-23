import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _Phase74Store implements AssistantRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final List<AssistantMessageRecord> messages = <AssistantMessageRecord>[];
  final List<AssistantTrackRecord> catalogTracks = <AssistantTrackRecord>[];

  @override
  Future<List<AssistantMessageRecord>> fetchMessages({
    required String userId,
    int limit = 50,
    String? conversationId,
  }) async => messages.where((m) => m.userId == userId).take(limit).toList();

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
        ...track.genres,
      ].join(' ').toLowerCase();
      return keywords.any((k) => haystack.contains(k.toLowerCase()));
    }).toList();
    final selected = matches.isNotEmpty ? matches : catalogTracks;
    return selected.take(limit).toList(growable: false);
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'phase-7-4-mood-activity-secret-32-chars';
  late _Phase74Store store;
  late String userToken;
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

    store = _Phase74Store();
    store.users['usr_1'] = const AuthUserRecord(
      userId: 'usr_1',
      email: 'mood@cadence.ai',
      displayName: 'Mood User',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses_1'] = AuthSessionRecord(
      sessionId: 'ses_1',
      userId: 'usr_1',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    store.catalogTracks.addAll(const <AssistantTrackRecord>[
      AssistantTrackRecord(
        trackId: 'trk_calm',
        title: 'Still Water',
        artistId: 'art_1',
        artistName: 'Lina Sol',
        audioUrl: 'https://cdn.cadence.local/still.mp3',
        durationSeconds: 210,
        bpm: 72,
        genres: <String>['Ambient', 'Acoustic', 'Chill'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_focus',
        title: 'Modular Focus',
        artistId: 'art_2',
        artistName: 'Kaelen Vance',
        audioUrl: 'https://cdn.cadence.local/focus.mp3',
        durationSeconds: 240,
        bpm: 96,
        genres: <String>['Lo-Fi', 'Ambient', 'Instrumental'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_energy',
        title: 'Kinetic Pulse',
        artistId: 'art_3',
        artistName: 'Nova Drive',
        audioUrl: 'https://cdn.cadence.local/pulse.mp3',
        durationSeconds: 195,
        bpm: 134,
        genres: <String>['Electronic', 'Techno', 'Pop'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_broken',
        title: 'Unavailable Track',
        artistId: 'art_4',
        artistName: 'Ghost',
        audioUrl: '',
        durationSeconds: 180,
        bpm: 90,
        genres: <String>['Ambient'],
      ),
    ]);

    final jwt = JwtTokenService(security);
    userToken = jwt.issueAccessToken(
      userId: 'usr_1',
      sessionId: 'ses_1',
      role: 'listener',
    );
    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
    );
    final assistantService = AssistantService(
      repository: store,
      gateway: ConfiguredAssistantAiGateway(config: aiConfig),
      config: aiConfig,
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

  group('Phase 7.4 All Mood & Activity Categories', () {
    test('supports all 8 canonical moods and excludes unavailable tracks', () async {
      const expectedMoods = <String>[
        'happy',
        'sad',
        'relaxed',
        'energetic',
        'romantic',
        'focused',
        'motivated',
        'calm',
      ];
      for (final mood in expectedMoods) {
        final res = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost/api/v1/assistant/recommendations/mood-activity?mood=$mood',
            ),
            headers: <String, String>{'authorization': 'Bearer $userToken'},
          ),
        );
        expect(res.statusCode, 200, reason: 'Failed for mood=$mood');
        final data =
            (jsonDecode(await res.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect((data['selectedMood'] as Map)['id'], mood);
        expect(data['suggestedGenres'], isNotEmpty);
        final items = (data['items'] as List).cast<Map<String, dynamic>>();
        expect(items, isNotEmpty);
        expect(
          items.map((i) => (i['track'] as Map)['trackId']),
          isNot(contains('trk_broken')),
        );
      }
    });

    test('supports all 8 canonical activities and combined mood + activity', () async {
      const expectedActivities = <String>[
        'studying',
        'working',
        'gym',
        'driving',
        'walking',
        'sleeping',
        'relaxing',
        'traveling',
      ];
      for (final activity in expectedActivities) {
        final res = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost/api/v1/assistant/recommendations/mood-activity?activity=$activity',
            ),
            headers: <String, String>{'authorization': 'Bearer $userToken'},
          ),
        );
        expect(res.statusCode, 200, reason: 'Failed for activity=$activity');
        final data =
            (jsonDecode(await res.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect((data['selectedActivity'] as Map)['id'], activity);
        expect(data['items'], isNotEmpty);
      }

      // Combined mood + activity
      final combined = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/mood-activity?mood=focused&activity=studying',
          ),
          headers: <String, String>{'authorization': 'Bearer $userToken'},
        ),
      );
      expect(combined.statusCode, 200);
      final combinedData =
          (jsonDecode(await combined.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(combinedData['collectionTitle'], 'Focused Studying Mix');
    });

    test('returns honest empty result when catalog has no playable tracks and validates errors', () async {
      store.catalogTracks.clear();
      final emptyRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/mood-activity?mood=calm',
          ),
          headers: <String, String>{'authorization': 'Bearer $userToken'},
        ),
      );
      expect(emptyRes.statusCode, 200);
      final emptyData =
          (jsonDecode(await emptyRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(emptyData['items'], isEmpty);
      expect(emptyData['emptyMessage'], isNotNull);

      final missingParam = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/mood-activity',
          ),
          headers: <String, String>{'authorization': 'Bearer $userToken'},
        ),
      );
      expect(missingParam.statusCode, 400);

      final badMood = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/mood-activity?mood=invalid_mood',
          ),
          headers: <String, String>{'authorization': 'Bearer $userToken'},
        ),
      );
      expect(badMood.statusCode, 400);

      final unauth = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/mood-activity?mood=happy',
          ),
        ),
      );
      expect(unauth.statusCode, 401);
    });
  });

  group('Phase 7.4 Natural-Language Mood & Activity Assistant Integration', () {
    test('understands stressed, deep concentration, and energetic workout prompts', () async {
      for (final prompt in const <String>[
        'I feel stressed today.',
        'I need music for deep concentration.',
        'Play energetic songs for my workout.',
      ]) {
        final res = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/assistant/messages'),
            headers: <String, String>{
              'authorization': 'Bearer $userToken',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{'prompt': prompt}),
          ),
        );
        expect(res.statusCode, 201, reason: 'Failed for prompt="$prompt"');
        final data =
            (jsonDecode(await res.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(data['proposal'], isNotNull);
        expect(data['recommendedTrackIds'], isNotEmpty);
        expect(data['recommendedTrackIds'], isNot(contains('trk_broken')));
      }
    });
  });
}
