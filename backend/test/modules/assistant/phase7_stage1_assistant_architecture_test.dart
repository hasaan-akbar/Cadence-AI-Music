import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryPhase7Store
    implements
        AssistantRepository,
        AssistantConversationRepository,
        AssistantUserSignalsRepository,
        UserPreferencesRepository,
        SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, UserPreferencesModel> preferences =
      <String, UserPreferencesModel>{};
  final Map<String, List<String>> likedTrackIdsByUser =
      <String, List<String>>{};
  final Map<String, List<String>> recentArtistsByUser =
      <String, List<String>>{};
  final List<AssistantConversationRecord> conversations =
      <AssistantConversationRecord>[];
  final List<AssistantMessageRecord> messages = <AssistantMessageRecord>[];
  final List<AssistantTrackRecord> catalogTracks = <AssistantTrackRecord>[];

  @override
  Future<List<AssistantMessageRecord>> fetchMessages({
    required String userId,
    int limit = 50,
    String? conversationId,
  }) async {
    final owned = messages
        .where(
          (m) =>
              m.userId == userId &&
              (conversationId == null || m.conversationId == conversationId),
        )
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (owned.length <= limit) return owned;
    return owned.sublist(owned.length - limit);
  }

  @override
  Future<List<AssistantMessageRecord>> findByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  }) async {
    return messages
        .where((m) => m.userId == userId && m.idempotencyKey == idempotencyKey)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  @override
  Future<AssistantMessageRecord?> findMessageById(String messageId) async {
    for (final msg in messages) {
      if (msg.messageId == messageId) return msg;
    }
    return null;
  }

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
  }) async {
    final before = messages.length;
    messages.removeWhere((m) => m.userId == userId && m.messageId == messageId);
    return messages.length < before;
  }

  @override
  Future<int> clearUserMessages(String userId, {String? conversationId}) async {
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
  Future<List<AssistantConversationRecord>> listConversations({
    required String userId,
    int limit = 20,
    bool includeArchived = false,
  }) async {
    final owned = conversations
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
    for (final c in conversations) {
      if (c.conversationId == conversationId) return c;
    }
    return null;
  }

  @override
  Future<AssistantConversationRecord> createConversation(
    AssistantConversationRecord conversation,
  ) async {
    conversations.add(conversation);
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
    final idx = conversations.indexWhere(
      (c) => c.userId == userId && c.conversationId == conversationId,
    );
    if (idx == -1) return null;
    final current = conversations[idx];
    final updated = current.copyWith(
      title: title,
      isArchived: isArchived,
      lastMessagePreview: lastMessagePreview,
      messageCount: current.messageCount + (messageCountDelta ?? 0),
      activeContextSummary: activeContextSummary,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
    conversations[idx] = updated;
    return updated;
  }

  @override
  Future<bool> deleteConversation({
    required String userId,
    required String conversationId,
  }) async {
    final before = conversations.length;
    conversations.removeWhere(
      (c) => c.userId == userId && c.conversationId == conversationId,
    );
    return conversations.length < before;
  }

  @override
  Future<List<String>> fetchLikedTrackIds(
    String userId, {
    int limit = 50,
  }) async {
    return (likedTrackIdsByUser[userId] ?? const <String>[])
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<List<String>> fetchRecentArtistNames(
    String userId, {
    int limit = 10,
  }) async {
    return (recentArtistsByUser[userId] ?? const <String>[])
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<UserListeningSignals> fetchUserListeningSignals(
    String userId, {
    bool includeListeningHistory = true,
  }) async {
    return UserListeningSignals(
      likedTrackIds: likedTrackIdsByUser[userId] ?? const <String>[],
      recentArtistNames: includeListeningHistory
          ? (recentArtistsByUser[userId] ?? const <String>[])
          : const <String>[],
    );
  }

  @override
  Future<UserPreferencesModel?> findPreferencesByUserId(String userId) async {
    return preferences[userId];
  }

  @override
  Future<UserPreferencesModel?> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  }) async {
    return preferences[userId];
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'phase-7-1-test-signing-secret-32-chars';
  late _InMemoryPhase7Store store;
  late List<String> logs;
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
      rateLimitPerMinute: 20,
      conversationHistoryLimit: 12,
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

    store = _InMemoryPhase7Store();
    logs = <String>[];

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
      favoriteGenres: <String>['Ambient', 'Lo-Fi'],
      preferredLanguage: 'en',
      aiCopilotEnabled: true,
      personalizationEnabled: true,
      privateSession: false,
      saveListeningHistory: true,
    );
    store.preferences['usr_b'] = const UserPreferencesModel(
      userId: 'usr_b',
      favoriteGenres: <String>['Techno'],
      preferredLanguage: 'ur',
      aiCopilotEnabled: true,
      personalizationEnabled: false,
      privateSession: true,
      saveListeningHistory: false,
    );

    store.likedTrackIdsByUser['usr_a'] = <String>['trk_lofi_2'];
    store.recentArtistsByUser['usr_a'] = <String>['Nadia Noor'];

    store.catalogTracks.addAll(const <AssistantTrackRecord>[
      AssistantTrackRecord(
        trackId: 'trk_amb_1',
        title: 'Sub-Atmospheric Entry',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        albumTitle: 'Silicon Dusk',
        audioUrl: 'https://cdn.cadence.local/sub-atmospheric.mp3',
        durationSeconds: 245,
        language: 'en',
        bpm: 120,
        genres: <String>['Ambient', 'Techno'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_lofi_2',
        title: 'Tape Reverie',
        artistId: 'art_2',
        artistName: 'Nadia Noor',
        albumTitle: 'Warm Modular',
        audioUrl: 'https://cdn.cadence.local/tape-reverie.mp3',
        durationSeconds: 215,
        language: 'en',
        bpm: 96,
        genres: <String>['Lo-Fi', 'Modular'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_ur_3',
        title: 'Raat Ki Khamoshi',
        artistId: 'art_3',
        artistName: 'Zain Ali',
        albumTitle: 'Sukun',
        audioUrl: 'https://cdn.cadence.local/raat.mp3',
        durationSeconds: 230,
        language: 'ur',
        bpm: 88,
        genres: <String>['Acoustic', 'Sufi'],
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
    final conversationManager = ConversationManagerService(
      conversationRepository: store,
      messageRepository: store,
    );
    final preferenceContextService = UserPreferenceContextService(
      preferencesRepository: store,
      signalsRepository: store,
      config: aiConfig,
    );
    final recommendationService = AiRecommendationService(
      repository: store,
      config: aiConfig,
    );
    final gateway = ConfiguredAssistantAiGateway(config: aiConfig);
    final assistantService = AssistantService(
      repository: store,
      gateway: gateway,
      config: aiConfig,
      conversationManager: conversationManager,
      preferenceContextService: preferenceContextService,
      recommendationService: recommendationService,
      logSink: logs.add,
    );
    final assistantRoutes = AssistantRoutes(
      sessionService: sessionService,
      controller: AssistantController(service: assistantService),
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
        assistantRouter: assistantRoutes.router,
      ),
    ).buildHandler();
  });

  group('Conversation Management API & Ownership Isolation', () {
    test(
      'creates, auto-titles, lists, updates, scopes messages, and cascade-deletes conversations',
      () async {
        final createRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/assistant/conversations'),
            headers: <String, String>{
              'authorization': 'Bearer $userAToken',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{}),
          ),
        );
        expect(createRes.statusCode, 201);
        final createdConv =
            ((jsonDecode(await createRes.readAsString())
                        as Map<String, dynamic>)['data']
                    as Map<String, dynamic>)['conversation']
                as Map<String, dynamic>;
        final convId = createdConv['conversationId'] as String;
        expect(createdConv['title'], 'New Conversation');

        // Send a message scoped to convId -> auto-titles and increments count.
        final sendRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/assistant/messages'),
            headers: <String, String>{
              'authorization': 'Bearer $userAToken',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'conversationId': convId,
              'prompt': 'Build a warm lo-fi study mix around 96 bpm',
              'context': <String, dynamic>{
                'activeTrackId': 'trk_amb_1',
                'activeTrackTitle': 'Sub-Atmospheric Entry',
                'activeArtistName': 'Kaelen Vance',
                'playbackStatus': 'playing',
                'queueTrackIds': <String>['trk_lofi_2'],
              },
            }),
          ),
        );
        expect(sendRes.statusCode, 201);
        final sendData =
            (jsonDecode(await sendRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(sendData['conversationId'], convId);
        expect(sendData['personalizationApplied'], isTrue);
        expect(logs.any((l) => l.contains('assistant.send.ok')), isTrue);

        // Fetch conversation -> title auto-derived, 2 messages persisted.
        final getRes = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost/api/v1/assistant/conversations/$convId'),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        expect(getRes.statusCode, 200);
        final getData =
            (jsonDecode(await getRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        final conv = getData['conversation'] as Map<String, dynamic>;
        expect(conv['title'], 'Build a warm lo-fi study mix around 96 bpm');
        expect(conv['messageCount'], 2);
        expect((getData['messages'] as List).length, 2);

        // User B cannot access, rename, or delete User A's conversation (403).
        final forbiddenGet = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost/api/v1/assistant/conversations/$convId'),
            headers: <String, String>{'authorization': 'Bearer $userBToken'},
          ),
        );
        expect(forbiddenGet.statusCode, 403);

        final forbiddenPatch = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost/api/v1/assistant/conversations/$convId'),
            headers: <String, String>{
              'authorization': 'Bearer $userBToken',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{'title': 'Hijacked'}),
          ),
        );
        expect(forbiddenPatch.statusCode, 403);

        // User A renames and archives conversation.
        final patchRes = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost/api/v1/assistant/conversations/$convId'),
            headers: <String, String>{
              'authorization': 'Bearer $userAToken',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'title': 'Late Night Study',
              'isArchived': true,
            }),
          ),
        );
        expect(patchRes.statusCode, 200);

        // Default list excludes archived; includeArchived=true includes it.
        final listActive = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost/api/v1/assistant/conversations'),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        expect(
          ((jsonDecode(await listActive.readAsString())
                      as Map<String, dynamic>)['data']
                  as Map<String, dynamic>)['totalCount'],
          0,
        );

        final listAll = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost/api/v1/assistant/conversations?includeArchived=true',
            ),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        expect(
          ((jsonDecode(await listAll.readAsString())
                      as Map<String, dynamic>)['data']
                  as Map<String, dynamic>)['totalCount'],
          1,
        );

        // Delete conversation cascade-deletes its messages.
        final deleteRes = await handler(
          Request(
            'DELETE',
            Uri.parse('http://localhost/api/v1/assistant/conversations/$convId'),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        expect(deleteRes.statusCode, 200);
        final delData =
            (jsonDecode(await deleteRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(delData['deletedMessageCount'], 2);
        expect(store.messages, isEmpty);
      },
    );
  });

  group('User Preference Context & Privacy Enforcement', () {
    test(
      'honors personalizationEnabled, privateSession, and aiCopilotEnabled flags',
      () async {
        final service = UserPreferenceContextService(
          preferencesRepository: store,
          signalsRepository: store,
        );

        final ctxA = await service.resolveForUser('usr_a');
        expect(ctxA.canPersonalize, isTrue);
        expect(ctxA.effectiveGenres, containsAll(<String>['Ambient', 'Lo-Fi']));
        expect(ctxA.likedTrackIds, contains('trk_lofi_2'));
        expect(ctxA.recentArtistNames, contains('Nadia Noor'));

        // User B has personalizationEnabled=false and privateSession=true.
        final ctxB = await service.resolveForUser('usr_b');
        expect(ctxB.canPersonalize, isFalse);
        expect(ctxB.effectiveGenres, isEmpty);
        expect(ctxB.likedTrackIds, isEmpty);
        expect(ctxB.recentArtistNames, isEmpty);
        expect(
          ctxB.toSanitizedPromptContext().containsKey('recentArtists'),
          isFalse,
        );

        // Disabling aiCopilotEnabled blocks assistant messaging with 403.
        store.preferences['usr_b'] = const UserPreferencesModel(
          userId: 'usr_b',
          aiCopilotEnabled: false,
        );
        final disabledRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/assistant/messages'),
            headers: <String, String>{
              'authorization': 'Bearer $userBToken',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{'prompt': 'Hello assistant'}),
          ),
        );
        expect(disabledRes.statusCode, 403);
      },
    );
  });

  group('AI Recommendation Service & Endpoint', () {
    test(
      'ranks catalog tracks with personalization for User A and disables personalization for User B',
      () async {
        final recA = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/assistant/recommendations'),
            headers: <String, String>{
              'authorization': 'Bearer $userAToken',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'mood': 'focus',
              'limit': 3,
            }),
          ),
        );
        expect(recA.statusCode, 200);
        final dataA =
            (jsonDecode(await recA.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(dataA['personalizationApplied'], isTrue);
        expect(dataA['strategy'], 'personalized_catalog');
        final itemsA = dataA['items'] as List;
        expect(itemsA, isNotEmpty);
        // Tape Reverie matches favorite genre + recent artist + liked track -> ranked #1
        expect(
          ((itemsA.first as Map)['track'] as Map)['trackId'],
          'trk_lofi_2',
        );

        final recB = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/assistant/recommendations'),
            headers: <String, String>{
              'authorization': 'Bearer $userBToken',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'language': 'ur',
              'limit': 3,
            }),
          ),
        );
        expect(recB.statusCode, 200);
        final dataB =
            (jsonDecode(await recB.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(dataB['personalizationApplied'], isFalse);
        expect(dataB['strategy'], 'catalog_grounded');
        final itemsB = dataB['items'] as List;
        expect(itemsB.length, 1);
        expect(((itemsB.first as Map)['track'] as Map)['trackId'], 'trk_ur_3');
      },
    );
  });

  group('AI Response Processor & Environment Config', () {
    test(
      'strips fenced JSON, rejects hallucinated track IDs, and enforces stem preview invariant',
      () {
        const processor = AiResponseProcessor();
        const candidates = <AssistantTrackRecord>[
          AssistantTrackRecord(
            trackId: 'trk_valid_1',
            title: 'Valid Track',
            artistId: 'art_1',
            artistName: 'Artist One',
            durationSeconds: 180,
          ),
        ];

        const rawLlm = '''
```json
{
  "replyText": "Here is your grounded mix.\u0000",
  "intent": "playlist_proposal",
  "recommendedTrackIds": ["trk_valid_1", "trk_hallucinated_999"],
  "proposal": {
    "title": "Grounded Mix",
    "trackIds": ["trk_valid_1", "trk_fake_123"]
  },
  "stemPreview": {
    "notice": "Custom notice",
    "isPreviewOnly": false,
    "stems": [{"name": "Drums", "label": "Drums +2dB", "status": "boosted"}]
  },
  "suggestedPrompts": ["Make it calmer", "   ", "Add acoustic guitar"]
}
```
''';

        final result = processor.parseRawLlmOutput(
          rawLlm,
          candidates: candidates,
          provider: 'gemini',
          modelVersion: 'gemini-2.0-flash',
        );

        expect(result.replyText, 'Here is your grounded mix.');
        expect(result.proposal, isNotNull);
        expect(result.proposal!.tracks.length, 1);
        expect(result.proposal!.tracks.first.trackId, 'trk_valid_1');
        expect(result.stemPreview, isNotNull);
        expect(result.stemPreview!.isPreviewOnly, isTrue);
        expect(result.suggestedPrompts, <String>[
          'Make it calmer',
          'Add acoustic guitar',
        ]);
      },
    );

    test('AiProviderConfig reads Phase 7.1 environment variables safely', () {
      final env = EnvironmentConfig.fromMap(<String, String>{
        'AI_PROVIDER': 'gemini',
        'AI_API_KEY': 'test-key-not-secret',
        'AI_CONVERSATION_HISTORY_LIMIT': '20',
        'AI_RECOMMENDATION_LIMIT': '10',
        'AI_PERSONALIZATION_ENABLED': 'false',
      });
      final aiConfig = AiProviderConfig.fromEnvironment(env);
      expect(aiConfig.resolvedProvider, 'gemini');
      expect(aiConfig.conversationHistoryLimit, 20);
      expect(aiConfig.recommendationLimit, 10);
      expect(aiConfig.personalizationEnabled, isFalse);
    });
  });
}
