import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _Phase72Store
    implements
        AssistantRepository,
        AssistantConversationRepository,
        SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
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
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'phase-7-2-conversational-secret-32-chars';
  late _Phase72Store store;
  late String userToken;
  late Handler handler;

  Future<Map<String, dynamic>> postPrompt(
    String prompt, {
    String? conversationId,
    Map<String, dynamic>? context,
  }) async {
    final res = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/assistant/messages'),
        headers: <String, String>{
          'authorization': 'Bearer $userToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'prompt': prompt,
          'conversationId': ?conversationId,
          'context': ?context,
        }),
      ),
    );
    expect(res.statusCode, 201);
    return (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
  }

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
      rateLimitPerMinute: 30,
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

    store = _Phase72Store();
    store.users['usr_1'] = const AuthUserRecord(
      userId: 'usr_1',
      email: 'listener@cadence.ai',
      displayName: 'Listener',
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
        trackId: 'trk_1',
        title: 'Sub-Atmospheric Entry',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        albumTitle: 'Silicon Dusk',
        audioUrl: 'https://cdn.cadence.local/sub.mp3',
        artworkUrl: 'https://cdn.cadence.local/sub.jpg',
        durationSeconds: 245,
        bpm: 124,
        genres: <String>['Ambient', 'Electronic'],
      ),
      AssistantTrackRecord(
        trackId: 'trk_2',
        title: 'Tape Reverie',
        artistId: 'art_2',
        artistName: 'Nadia Noor',
        albumTitle: 'Warm Modular',
        audioUrl: 'https://cdn.cadence.local/tape.mp3',
        artworkUrl: 'https://cdn.cadence.local/tape.jpg',
        durationSeconds: 215,
        bpm: 92,
        genres: <String>['Lo-Fi', 'Chill'],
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
    final conversationManager = ConversationManagerService(
      conversationRepository: store,
      messageRepository: store,
    );
    final assistantService = AssistantService(
      repository: store,
      gateway: ConfiguredAssistantAiGateway(config: aiConfig),
      config: aiConfig,
      conversationManager: conversationManager,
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

  group('Phase 7.2 NLU & Discovery Responses', () {
    test('handles artist discovery, genre discovery, mood requests, and playlists with grounded tracks', () async {
      final artistData = await postPrompt('Discover more artists like Nadia Noor');
      expect(artistData['badgeLabel'], 'Artist Discovery');
      expect(artistData['proposal'], isNotNull);
      expect(
        ((artistData['proposal'] as Map)['tracks'] as List).first['artistName'],
        'Nadia Noor',
      );

      final genreData = await postPrompt('Explore ambient electronic genre tracks');
      expect(genreData['badgeLabel'], 'Genre Discovery');
      expect(genreData['proposal'], isNotNull);

      final moodData = await postPrompt('I want something calm and chill for evening relaxation');
      expect(moodData['badgeLabel'], 'Mood Match');
      expect(moodData['proposal'], isNotNull);

      final playlistData = await postPrompt('Create a workout playlist');
      expect(playlistData['intent'], 'playlist_proposal');
      expect(playlistData['badgeLabel'], 'Playlist Proposal');
    });
  });

  group('Phase 7.2 Honest Music Context Awareness', () {
    test('reports currently playing track, saved playlists, favorites, local & online music strictly from available context', () async {
      final fullContext = <String, dynamic>{
        'activeTrackId': 'trk_1',
        'activeTrackTitle': 'Sub-Atmospheric Entry',
        'activeArtistName': 'Kaelen Vance',
        'playbackStatus': 'playing',
        'localTrackCount': 14,
        'localTrackSamples': <String>['Midnight Rain — Local Artist'],
        'onlineTrackCount': 20,
        'onlineGenres': <String>['Ambient', 'Jazz'],
        'savedPlaylistNames': <String>['Deep Work', 'Road Trip'],
        'favoriteTrackSamples': <String>['Tape Reverie — Nadia Noor'],
      };

      final playingRes = await postPrompt(
        'What is currently playing?',
        context: fullContext,
      );
      expect(playingRes['badgeLabel'], 'Now Playing');
      expect(playingRes['replyText'], contains('Sub-Atmospheric Entry'));
      expect(playingRes['replyText'], contains('Kaelen Vance'));

      final playlistRes = await postPrompt(
        'Show my saved playlists',
        context: fullContext,
      );
      expect(playlistRes['badgeLabel'], 'Your Playlists');
      expect(playlistRes['replyText'], contains('Deep Work'));
      expect(playlistRes['replyText'], contains('Road Trip'));

      final favRes = await postPrompt(
        'What are my favorite songs?',
        context: fullContext,
      );
      expect(favRes['badgeLabel'], 'Your Favorites');
      expect(favRes['replyText'], contains('Tape Reverie'));

      final libRes = await postPrompt(
        'What is in my library?',
        context: fullContext,
      );
      expect(libRes['badgeLabel'], 'Music Library');
      expect(libRes['replyText'], contains('14 local tracks'));
      expect(libRes['replyText'], contains('20 online discovery tracks'));
    });

    test('honestly states when no playback or library context is loaded instead of fabricating', () async {
      final noPlaying = await postPrompt('What is currently playing?');
      expect(noPlaying['replyText'], contains('No track is currently active'));

      final noPlaylists = await postPrompt('Show my saved playlists');
      expect(
        noPlaylists['replyText'],
        contains('No saved playlists are currently loaded'),
      );

      final noFavs = await postPrompt('What are my favorite tracks?');
      expect(
        noFavs['replyText'],
        contains('No favorite tracks are currently loaded'),
      );

      final noLib = await postPrompt('What is in my library?');
      expect(
        noLib['replyText'],
        contains('No local tracks, online discovery feed'),
      );
    });
  });
}
