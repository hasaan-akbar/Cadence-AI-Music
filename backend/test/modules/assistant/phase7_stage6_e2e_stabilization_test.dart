import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _Phase76E2eStore
    implements
        AssistantRepository,
        AssistantConversationRepository,
        PersonalizationRepository,
        UserPreferencesRepository,
        SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, UserPreferencesModel> preferences =
      <String, UserPreferencesModel>{};
  final List<AssistantTrackRecord> catalogTracks = <AssistantTrackRecord>[];
  final List<AssistantMessageRecord> messages = <AssistantMessageRecord>[];
  final Map<String, AssistantConversationRecord> conversations =
      <String, AssistantConversationRecord>{};
  final List<ListeningInteractionEvent> events = <ListeningInteractionEvent>[];

  bool simulateMongoUnavailable = false;

  void _checkDb() {
    if (simulateMongoUnavailable) {
      throw const ServiceUnavailableException(
        'Database temporarily unavailable. Please retry shortly.',
      );
    }
  }

  @override
  Future<List<AssistantMessageRecord>> fetchMessages({
    required String userId,
    int limit = 50,
    String? conversationId,
  }) async {
    _checkDb();
    final filtered =
        messages
            .where(
              (m) =>
                  m.userId == userId &&
                  (conversationId == null ||
                      m.conversationId == conversationId),
            )
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return filtered.take(limit).toList(growable: false);
  }

  @override
  Future<List<AssistantMessageRecord>> findByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  }) async {
    _checkDb();
    return messages
        .where((m) => m.userId == userId && m.idempotencyKey == idempotencyKey)
        .toList(growable: false);
  }

  @override
  Future<AssistantMessageRecord?> findMessageById(String messageId) async {
    _checkDb();
    for (final m in messages) {
      if (m.messageId == messageId) return m;
    }
    return null;
  }

  @override
  Future<AssistantMessageRecord> saveMessage(
    AssistantMessageRecord message,
  ) async {
    _checkDb();
    messages.add(message);
    return message;
  }

  @override
  Future<bool> deleteMessage({
    required String userId,
    required String messageId,
  }) async {
    _checkDb();
    final before = messages.length;
    messages.removeWhere((m) => m.userId == userId && m.messageId == messageId);
    return messages.length < before;
  }

  @override
  Future<int> clearUserMessages(String userId, {String? conversationId}) async {
    _checkDb();
    final before = messages.length;
    messages.removeWhere(
      (m) =>
          m.userId == userId &&
          (conversationId == null || m.conversationId == conversationId),
    );
    return before - messages.length;
  }

  @override
  Future<List<AssistantTrackRecord>> searchCatalogTracks({
    List<String> keywords = const <String>[],
    int? minBpm,
    int? maxBpm,
    String? language,
    int limit = 6,
  }) async {
    _checkDb();
    final filtered = catalogTracks
        .where((track) {
          // Only return playable / available catalog tracks.
          if (track.audioUrl.trim().isEmpty) return false;
          if (minBpm != null && track.bpm != null && track.bpm! < minBpm) {
            return false;
          }
          if (maxBpm != null && track.bpm != null && track.bpm! > maxBpm) {
            return false;
          }
          if (language != null &&
              language.isNotEmpty &&
              track.language.toLowerCase() != language.toLowerCase()) {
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
        })
        .toList(growable: false);
    return filtered.take(limit).toList(growable: false);
  }

  @override
  Future<List<AssistantConversationRecord>> listConversations({
    required String userId,
    int limit = 20,
    bool includeArchived = false,
  }) async {
    _checkDb();
    final owned =
        conversations.values
            .where(
              (c) => c.userId == userId && (includeArchived || !c.isArchived),
            )
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return owned.take(limit).toList(growable: false);
  }

  @override
  Future<AssistantConversationRecord?> findConversationById(
    String conversationId,
  ) async {
    _checkDb();
    return conversations[conversationId];
  }

  @override
  Future<AssistantConversationRecord> createConversation(
    AssistantConversationRecord conversation,
  ) async {
    _checkDb();
    conversations[conversation.conversationId] = conversation;
    return conversation;
  }

  @override
  Future<AssistantConversationRecord?> updateConversation({
    required String userId,
    required String conversationId,
    String? title,
    bool? isArchived,
    String? lastMessagePreview,
    int? messageCountDelta,
    String? activeContextSummary,
    DateTime? updatedAt,
  }) async {
    _checkDb();
    final existing = conversations[conversationId];
    if (existing == null || existing.userId != userId) return null;
    final updated = existing.copyWith(
      title: title,
      isArchived: isArchived,
      lastMessagePreview: lastMessagePreview,
      messageCount: existing.messageCount + (messageCountDelta ?? 0),
      activeContextSummary: activeContextSummary,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
    conversations[conversationId] = updated;
    return updated;
  }

  @override
  Future<bool> deleteConversation({
    required String userId,
    required String conversationId,
  }) async {
    _checkDb();
    final existing = conversations[conversationId];
    if (existing == null || existing.userId != userId) return false;
    conversations.remove(conversationId);
    return true;
  }

  @override
  Future<int> insertEvents(List<ListeningInteractionEvent> batch) async {
    _checkDb();
    events.addAll(batch);
    return batch.length;
  }

  @override
  Future<List<ListeningInteractionEvent>> fetchEvents({
    required String userId,
    DateTime? sinceUtc,
    int limit = 500,
  }) async {
    _checkDb();
    final owned =
        events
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
    _checkDb();
    final before = events.length;
    events.removeWhere((e) => e.userId == userId);
    return before - events.length;
  }

  @override
  Future<UserPreferencesModel?> findPreferencesByUserId(String userId) async {
    _checkDb();
    return preferences[userId];
  }

  @override
  Future<UserPreferencesModel?> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  }) async {
    _checkDb();
    return preferences[userId];
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async {
    _checkDb();
    return sessions[sessionId];
  }

  @override
  Future<AuthUserRecord?> findUserById(String userId) async {
    _checkDb();
    return users[userId];
  }
}

class _ToggleableGateway implements AssistantAiGateway {
  _ToggleableGateway(this._delegate);

  final ConfiguredAssistantAiGateway _delegate;
  bool simulateOutage = false;

  @override
  String get activeProvider => _delegate.activeProvider;

  @override
  String get activeModel => _delegate.activeModel;

  @override
  bool get isExternalConfigured => _delegate.isExternalConfigured;

  @override
  Future<AssistantGatewayResult> generateReply(
    AssistantGatewayRequest request,
  ) {
    if (simulateOutage) {
      throw const ServiceUnavailableException(
        'AI provider temporarily unavailable.',
      );
    }
    return _delegate.generateReply(request);
  }
}

void main() {
  const testSecret = 'phase-7-6-e2e-stabilization-secret-32chars';
  late _Phase76E2eStore store;
  late _ToggleableGateway gateway;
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
      maxPromptLength: 1000,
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
    store = _Phase76E2eStore();
    gateway = _ToggleableGateway(
      ConfiguredAssistantAiGateway(config: aiConfig),
    );
    final now = DateTime.now().toUtc();

    store.users['usr_e2e'] = const AuthUserRecord(
      userId: 'usr_e2e',
      email: 'e2e@cadence.ai',
      displayName: 'E2E Listener',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['sess_e2e'] = AuthSessionRecord(
      sessionId: 'sess_e2e',
      userId: 'usr_e2e',
      revoked: false,
      expiresAt: now.add(const Duration(days: 7)),
    );
    store.preferences['usr_e2e'] = const UserPreferencesModel(
      userId: 'usr_e2e',
      personalizationEnabled: true,
      privateSession: false,
      saveListeningHistory: true,
    );

    store.catalogTracks.addAll(const <AssistantTrackRecord>[
      AssistantTrackRecord(
        trackId: 'trk_relax_1',
        title: 'Ocean Horizon',
        artistId: 'art_ambient',
        artistName: 'Ambient Drift',
        genres: <String>['ambient', 'chill'],
        bpm: 72,
        language: 'en',
        durationSeconds: 220,
        audioUrl: 'https://cdn.cadence.ai/audio/ocean_horizon.mp3',
      ),
      AssistantTrackRecord(
        trackId: 'trk_relax_2',
        title: 'Soft Rain Lofi',
        artistId: 'art_ambient',
        artistName: 'Ambient Drift',
        genres: <String>['lofi', 'ambient', 'calm'],
        bpm: 76,
        language: 'en',
        durationSeconds: 195,
        audioUrl: 'https://cdn.cadence.ai/audio/soft_rain.mp3',
      ),
      AssistantTrackRecord(
        trackId: 'trk_sufi_1',
        title: 'Ishq Di Baarish',
        artistId: 'art_noorani',
        artistName: 'Noorani Ensemble',
        genres: <String>['sufi', 'romantic'],
        bpm: 92,
        language: 'ur',
        durationSeconds: 260,
        audioUrl: 'https://cdn.cadence.ai/audio/ishq.mp3',
      ),
      AssistantTrackRecord(
        trackId: 'trk_sufi_2',
        title: 'Shaam E Sukoon',
        artistId: 'art_noorani',
        artistName: 'Noorani Ensemble',
        genres: <String>['sufi', 'ambient'],
        bpm: 84,
        language: 'ur',
        durationSeconds: 248,
        audioUrl: 'https://cdn.cadence.ai/audio/shaam.mp3',
      ),
      AssistantTrackRecord(
        trackId: 'trk_workout_1',
        title: 'Turbo Pulse',
        artistId: 'art_neon',
        artistName: 'Neon Drive',
        genres: <String>['electronic', 'edm'],
        bpm: 138,
        language: 'en',
        durationSeconds: 210,
        audioUrl: 'https://cdn.cadence.ai/audio/turbo_pulse.mp3',
      ),
      // Unavailable track (empty audioUrl) must never be recommended.
      AssistantTrackRecord(
        trackId: 'trk_unavailable',
        title: 'Missing Audio Relaxing Track',
        artistId: 'art_ghost',
        artistName: 'Ghost Artist',
        genres: <String>['ambient', 'chill'],
        bpm: 70,
        language: 'en',
        durationSeconds: 180,
        audioUrl: '',
      ),
    ]);

    final jwt = JwtTokenService(security);
    userToken = jwt.issueAccessToken(
      userId: 'usr_e2e',
      role: 'listener',
      sessionId: 'sess_e2e',
    );

    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
      verifyActiveSession: true,
    );
    final conversationManager = ConversationManagerService(
      conversationRepository: store,
      messageRepository: store,
    );
    final personalizationEngine = PersonalizationEngineService(
      repository: store,
      preferencesRepository: store,
    );
    final preferenceContextService = UserPreferenceContextService(
      preferencesRepository: store,
      personalizationEngine: personalizationEngine,
      config: aiConfig,
    );
    final recommendationService = AiRecommendationService(
      repository: store,
      config: aiConfig,
    );
    final assistantService = AssistantService(
      repository: store,
      gateway: gateway,
      config: aiConfig,
      conversationManager: conversationManager,
      preferenceContextService: preferenceContextService,
      personalizationEngine: personalizationEngine,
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

  Map<String, String> authHeaders(String token) => <String, String>{
    'authorization': 'Bearer $token',
    'content-type': 'application/json',
  };

  group('Phase 7.6 End-to-End Scenarios (A - E)', () {
    test('Scenario A: Conversational Music Discovery recommends available relaxing tracks and excludes unavailable tracks', () async {
      final res = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/messages'),
          headers: authHeaders(userToken),
          body: jsonEncode(<String, dynamic>{
            'prompt': 'Recommend some relaxing music for tonight',
            'idempotencyKey': 'idem_scenario_a_1',
          }),
        ),
      );
      expect(res.statusCode, 201);
      final body = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      final assistantMsg = data['assistantMessage'] as Map<String, dynamic>;
      final proposal = assistantMsg['proposal'] as Map<String, dynamic>?;
      expect(proposal, isNotNull);
      final tracks = (proposal!['tracks'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(tracks, isNotEmpty);
      final trackIds = tracks.map((t) => t['id'] as String).toList();
      expect(trackIds, isNot(contains('trk_unavailable')));
      expect(
        tracks.every((t) => (t['audioUrl'] as String? ?? '').isNotEmpty),
        isTrue,
      );
    });

    test('Scenario B: Listening & liking songs updates profile and adapts future recommendations', () async {
      final ingestRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/personalization/events'),
          headers: authHeaders(userToken),
          body: jsonEncode(<String, dynamic>{
            'events': <Map<String, dynamic>>[
              {
                'eventType': 'song_completed',
                'trackId': 'trk_sufi_1',
                'trackTitle': 'Ishq Di Baarish',
                'artistName': 'Noorani Ensemble',
                'genres': <String>['sufi'],
              },
              {
                'eventType': 'song_liked',
                'trackId': 'trk_sufi_1',
                'trackTitle': 'Ishq Di Baarish',
                'artistName': 'Noorani Ensemble',
                'genres': <String>['sufi'],
              },
              {
                'eventType': 'song_disliked',
                'trackId': 'trk_workout_1',
                'trackTitle': 'Turbo Pulse',
                'artistName': 'Neon Drive',
                'genres': <String>['electronic'],
              },
            ],
          }),
        ),
      );
      expect(ingestRes.statusCode, 200);

      final profileRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/personalization/profile',
          ),
          headers: authHeaders(userToken),
        ),
      );
      expect(profileRes.statusCode, 200);
      final profileData =
          (jsonDecode(await profileRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(profileData['preferredGenres'], contains('sufi'));
      final favArtists = (profileData['favoriteArtists'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(
        favArtists.any((a) => a['artistName'] == 'Noorani Ensemble'),
        isTrue,
      );

      final recRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/recommendations'),
          headers: authHeaders(userToken),
          body: jsonEncode(<String, dynamic>{'limit': 5}),
        ),
      );
      expect(recRes.statusCode, 200);
      final recBody =
          (jsonDecode(await recRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      final recItems = (recBody['items'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(recItems, isNotEmpty);
      final ids = recItems
          .map(
            (item) => (item['track'] as Map<String, dynamic>)['id'] as String,
          )
          .toList();
      expect(ids, isNot(contains('trk_workout_1')));
      expect(
        (recItems.first['track'] as Map<String, dynamic>)['artistName'],
        'Noorani Ensemble',
      );
    });

    test('Scenario C: Mood-Based Discovery returns matching playable tracks for selected mood', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/recommendations/mood-activity?mood=relaxed&limit=5',
          ),
          headers: authHeaders(userToken),
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      final moodObj = data['selectedMood'] as Map<String, dynamic>;
      expect(moodObj['id'], 'relaxed');
      final items = (data['items'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(items, isNotEmpty);
      expect(
        items
            .map((item) => (item['track'] as Map<String, dynamic>)['id'])
            .toList(),
        isNot(contains('trk_unavailable')),
      );
    });

    test('Scenario D: Music Context uses currently playing track to recommend similar tracks', () async {
      final res = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/messages'),
          headers: authHeaders(userToken),
          body: jsonEncode(<String, dynamic>{
            'prompt': 'Suggest something similar to my current song',
            'idempotencyKey': 'idem_scenario_d_1',
            'context': <String, dynamic>{
              'activeTrackId': 'trk_relax_1',
              'activeTrackTitle': 'Ocean Horizon',
              'activeArtistName': 'Ambient Drift',
              'playbackStatus': 'playing',
            },
          }),
        ),
      );
      expect(res.statusCode, 201);
      final assistantMsg =
          (((jsonDecode(await res.readAsString())
                      as Map<String, dynamic>)['data']
                  as Map<String, dynamic>)['assistantMessage']
              as Map<String, dynamic>);
      final proposal = assistantMsg['proposal'] as Map<String, dynamic>?;
      expect(proposal, isNotNull);
      final tracks = (proposal!['tracks'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(tracks, isNotEmpty);
      final ids = tracks.map((t) => t['id'] as String).toList();
      expect(ids, isNot(contains('trk_relax_1')));
      expect(ids, contains('trk_relax_2'));
    });

    test('Scenario E: Conversation Persistence preserves threads and messages across app restarts', () async {
      final createRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/conversations'),
          headers: authHeaders(userToken),
          body: jsonEncode(<String, dynamic>{'title': 'Late Night Chill'}),
        ),
      );
      expect(createRes.statusCode, 201);
      final convId =
          (((jsonDecode(await createRes.readAsString())
                          as Map<String, dynamic>)['data']
                      as Map<String, dynamic>)['conversation']
                  as Map<String, dynamic>)['id']
              as String;

      final sendRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/messages'),
          headers: authHeaders(userToken),
          body: jsonEncode(<String, dynamic>{
            'conversationId': convId,
            'prompt': 'Suggest calm lofi tracks',
            'idempotencyKey': 'idem_scenario_e_1',
          }),
        ),
      );
      expect(sendRes.statusCode, 201);

      // Simulate app reopen: list conversations and reload messages.
      final listRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/assistant/conversations'),
          headers: authHeaders(userToken),
        ),
      );
      expect(listRes.statusCode, 200);
      final convs =
          (((jsonDecode(await listRes.readAsString())
                          as Map<String, dynamic>)['data']
                      as Map<String, dynamic>)['conversations']
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(convs.any((c) => c['id'] == convId), isTrue);

      final msgRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/assistant/messages?conversationId=$convId',
          ),
          headers: authHeaders(userToken),
        ),
      );
      expect(msgRes.statusCode, 200);
      final history =
          (((jsonDecode(await msgRes.readAsString())
                          as Map<String, dynamic>)['data']
                      as Map<String, dynamic>)['messages']
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(history.length, greaterThanOrEqualTo(2));
      expect(history.first['content'], 'Suggest calm lofi tracks');
    });
  });

  group('Phase 7.6 Error Handling & Resilience', () {
    test('returns 503 when external AI provider is unavailable', () async {
      gateway.simulateOutage = true;
      final res = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/messages'),
          headers: authHeaders(userToken),
          body: jsonEncode(<String, dynamic>{
            'prompt': 'Play relaxing tracks',
            'idempotencyKey': 'idem_err_ai_down',
          }),
        ),
      );
      expect(res.statusCode, 503);
    });

    test('returns 503 cleanly when MongoDB connection fails', () async {
      store.simulateMongoUnavailable = true;
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/assistant/conversations'),
          headers: authHeaders(userToken),
        ),
      );
      expect(res.statusCode, 503);
    });

    test(
      'returns honest empty recommendations without fabricating tracks',
      () async {
        store.catalogTracks.clear();
        final res = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost/api/v1/assistant/recommendations/mood-activity?mood=happy',
            ),
            headers: authHeaders(userToken),
          ),
        );
        expect(res.statusCode, 200);
        final data =
            (jsonDecode(await res.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect((data['items'] as List<dynamic>), isEmpty);
      },
    );

    test(
      'rejects invalid requests with 400 and expired/invalid auth with 401',
      () async {
        final invalidMood = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost/api/v1/assistant/recommendations/mood-activity?mood=unknown_mood',
            ),
            headers: authHeaders(userToken),
          ),
        );
        expect(invalidMood.statusCode, 400);

        final emptyPrompt = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/assistant/messages'),
            headers: authHeaders(userToken),
            body: jsonEncode(<String, dynamic>{'prompt': '   '}),
          ),
        );
        expect(emptyPrompt.statusCode, 400);

        final badAuth = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost/api/v1/assistant/personalization/profile',
            ),
            headers: authHeaders('invalid.jwt.token'),
          ),
        );
        expect(badAuth.statusCode, 401);
      },
    );
  });
}
