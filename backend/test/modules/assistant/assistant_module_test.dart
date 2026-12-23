import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryAssistantStore
    implements AssistantRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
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
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

class _CountingGateway implements AssistantAiGateway {
  _CountingGateway(this._delegate);

  final AssistantAiGateway _delegate;
  int callCount = 0;
  bool failNext = false;

  @override
  String get activeProvider => _delegate.activeProvider;

  @override
  String get activeModel => _delegate.activeModel;

  @override
  bool get isExternalConfigured => _delegate.isExternalConfigured;

  @override
  Future<AssistantGatewayResult> generateReply(
    AssistantGatewayRequest request,
  ) async {
    callCount++;
    if (failNext) {
      failNext = false;
      throw const ServiceUnavailableException(
        'Configured AI provider timed out. Please retry.',
        'ai_timeout',
      );
    }
    return _delegate.generateReply(request);
  }
}

void main() {
  const testSecret = 'test-signing-secret-for-assistant-module';
  late _InMemoryAssistantStore store;
  late _CountingGateway gateway;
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
      rateLimitPerMinute: 4,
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

    store = _InMemoryAssistantStore();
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

    store.catalogTracks.addAll(const <AssistantTrackRecord>[
      AssistantTrackRecord(
        trackId: 'trk_amb_1',
        title: 'Sub-Atmospheric Entry',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        albumTitle: 'Silicon Dusk',
        audioUrl: 'https://cdn.cadence.local/sub-atmospheric.mp3',
        durationSeconds: 245,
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
        bpm: 96,
        genres: <String>['Lo-Fi', 'Modular'],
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

    gateway = _CountingGateway(ConfiguredAssistantAiGateway(config: aiConfig));
    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
    );
    final assistantService = AssistantService(
      repository: store,
      gateway: gateway,
      config: aiConfig,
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

  test('rejects unauthenticated requests with 401 Unauthorized', () async {
    final getRes = await handler(
      Request('GET', Uri.parse('http://localhost/api/v1/assistant/messages')),
    );
    expect(getRes.statusCode, 401);

    final postRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{'content-type': 'application/json'},
        body: jsonEncode(<String, dynamic>{
          'prompt': 'Recommend ambient songs',
        }),
      ),
    );
    expect(postRes.statusCode, 401);

    final delRes = await handler(
      Request(
        'DELETE',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
      ),
    );
    expect(delRes.statusCode, 401);
  });

  test('POST/GET /api/v1/assistant/messages persists owner-scoped conversation and grounds playlist proposals in catalog tracks without cross-user leakage', () async {
    final sendRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'prompt': 'Create a transitional ambient lo-fi focus playlist',
          'idempotencyKey': 'idem_playlist_1',
        }),
      ),
    );
    expect(sendRes.statusCode, 201);
    final body =
        jsonDecode(await sendRes.readAsString()) as Map<String, dynamic>;
    final data = body['data'] as Map<String, dynamic>;
    expect(data['intent'], 'playlist_proposal');
    expect(data['recommendedTrackIds'], isNotEmpty);
    final proposal = data['proposal'] as Map<String, dynamic>;
    expect(proposal['trackCount'], 2);
    expect(proposal['totalDurationSeconds'], 460);

    // User A sees their 2 persisted messages (user + assistant).
    final histA = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    expect(histA.statusCode, 200);
    final dataA =
        (jsonDecode(await histA.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect((dataA['messages'] as List).length, 2);

    // User B sees 0 messages (strict owner isolation per SRS FR-SEC-01 / BR-002).
    final histB = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{'authorization': 'Bearer $userBToken'},
      ),
    );
    expect(histB.statusCode, 200);
    final dataB =
        (jsonDecode(await histB.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect((dataB['messages'] as List), isEmpty);
  });

  test('BR-011 idempotency key replays prior response without duplicating records or calling AI twice', () async {
    final first = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'prompt': 'Make the drums more punchy and strip vocal textures',
          'idempotencyKey': 'idem_stem_1',
        }),
      ),
    );
    expect(first.statusCode, 201);
    expect(gateway.callCount, 1);

    final firstData =
        (jsonDecode(await first.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    final stemPreview = firstData['stemPreview'] as Map<String, dynamic>;
    expect(stemPreview['isPreviewOnly'], isTrue);

    final replay = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'prompt': 'Make the drums more punchy and strip vocal textures',
          'idempotencyKey': 'idem_stem_1',
        }),
      ),
    );
    expect(replay.statusCode, 200);
    expect(gateway.callCount, 1);
    expect(store.messages.length, 2);
    final replayData =
        (jsonDecode(await replay.readAsString())
                as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(replayData['replayed'], isTrue);
  });

  test('validates empty/oversized prompts (400), rate limit (429), and provider outage (503)', () async {
    final emptyRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{'prompt': '   '}),
      ),
    );
    expect(emptyRes.statusCode, 400);

    final longRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{'prompt': 'a' * 501}),
      ),
    );
    expect(longRes.statusCode, 400);

    gateway.failNext = true;
    final outageRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'prompt': 'Recommend ambient tracks',
        }),
      ),
    );
    expect(outageRes.statusCode, 503);
    expect(store.messages, isEmpty);

    // Exhaust remaining rate limit (configured at 4/min; outage consumed 1).
    for (var i = 0; i < 3; i++) {
      final ok = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/assistant/messages'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{
            'prompt': 'Suggest ambient mix $i',
          }),
        ),
      );
      expect(ok.statusCode, 201);
    }

    final limited = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{'prompt': 'One more prompt'}),
      ),
    );
    expect(limited.statusCode, 429);
  });

  test('DELETE endpoints enforce strict ownership (403) and clear only caller messages', () async {
    final aRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{'prompt': 'Alice focus playlist'}),
      ),
    );
    final aMessageId =
        (((jsonDecode(await aRes.readAsString())
                        as Map<String, dynamic>)['data']
                    as Map<String, dynamic>)['userMessage']
                as Map<String, dynamic>)['messageId']
            as String;

    await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{
          'authorization': 'Bearer $userBToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{'prompt': 'Bob chill playlist'}),
      ),
    );

    // User B cannot delete User A's message.
    final forbidden = await handler(
      Request(
        'DELETE',
        Uri.parse('http://localhost/api/v1/assistant/messages/$aMessageId'),
        headers: <String, String>{'authorization': 'Bearer $userBToken'},
      ),
    );
    expect(forbidden.statusCode, 403);

    // User A clears only their own messages; User B's remain intact.
    final clearA = await handler(
      Request(
        'DELETE',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{'authorization': 'Bearer $userAToken'},
      ),
    );
    expect(clearA.statusCode, 200);
    expect(store.messages.where((m) => m.userId == 'usr_a'), isEmpty);
    expect(store.messages.where((m) => m.userId == 'usr_b').length, 2);
  });
}
