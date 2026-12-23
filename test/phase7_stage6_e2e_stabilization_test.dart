import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_conversation_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_recommendation_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_response_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/chat_message_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/mood_activity_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/personalization_model.dart';
import 'package:cadence_ai/features/ai_assistant/providers/assistant_provider.dart';
import 'package:cadence_ai/features/ai_assistant/repositories/assistant_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Phase76FakeRepository extends AssistantRepository {
  int moodFetchCount = 0;
  int conversationsFetchCount = 0;
  int askCount = 0;
  final List<String?> seenIdempotencyKeys = <String?>[];
  final List<AssistantConversationModel> persistedConversations =
      <AssistantConversationModel>[];
  final Map<String, List<ChatMessageModel>> persistedMessages =
      <String, List<ChatMessageModel>>{};

  bool failNextAskWithNetworkError = false;
  bool failNextAskWithUnauthorized = false;
  bool failEventRecording = false;

  @override
  Future<MoodActivityDiscoveryResult> fetchMoodActivityDiscovery({
    required String accessToken,
    String? mood,
    String? activity,
    int limit = 10,
    int page = 1,
  }) async {
    moodFetchCount++;
    return MoodActivityDiscoveryResult(
      selectedMoodId: mood,
      selectedActivityId: activity,
      collectionTitle: 'Relaxed Vibes',
      collectionSubtitle: 'Calm tracks for unwinding',
      suggestedGenres: const <String>['Ambient', 'Lo-Fi'],
      items: const <AssistantRecommendationItem>[
        AssistantRecommendationItem(
          track: AssistantRecommendedTrack(
            id: 'trk_relax_1',
            title: 'Ocean Horizon',
            artistId: 'art_ambient',
            artistName: 'Ambient Drift',
            durationSeconds: 210,
            audioUrl: 'https://cdn.cadence.ai/ocean.mp3',
          ),
          score: 0.92,
          reason: 'Matches relaxed mood',
        ),
      ],
      totalCount: 1,
      page: page,
      limit: limit,
    );
  }

  @override
  Future<int> recordPersonalizationEvents({
    required String accessToken,
    required List<ListeningEventInput> events,
  }) async {
    if (failEventRecording) {
      throw const NetworkException('Offline');
    }
    return events.length;
  }

  @override
  Future<AssistantConversationModel> createConversation({
    required String accessToken,
    String? title,
  }) async {
    final now = DateTime.now().toUtc();
    final conv = AssistantConversationModel(
      id: 'conv_${persistedConversations.length + 1}',
      title: title ?? 'New Conversation',
      createdAt: now,
      updatedAt: now,
    );
    persistedConversations.insert(0, conv);
    persistedMessages[conv.id] = <ChatMessageModel>[];
    return conv;
  }

  @override
  Future<List<AssistantConversationModel>> listConversations({
    required String accessToken,
    int limit = 20,
    bool includeArchived = false,
  }) async {
    conversationsFetchCount++;
    return List<AssistantConversationModel>.from(persistedConversations);
  }

  @override
  Future<AssistantHistoryPayload> fetchHistory({
    required String accessToken,
    int limit = 50,
    String? conversationId,
  }) async {
    final msgs = conversationId != null
        ? (persistedMessages[conversationId] ?? const <ChatMessageModel>[])
        : const <ChatMessageModel>[];
    return AssistantHistoryPayload(messages: msgs);
  }

  @override
  Future<AssistantResponseModel> askAssistant(
    String prompt, {
    String? accessToken,
    String? conversationId,
    String? idempotencyKey,
    Map<String, dynamic>? playbackContext,
  }) async {
    askCount++;
    seenIdempotencyKeys.add(idempotencyKey);
    if (failNextAskWithUnauthorized) {
      failNextAskWithUnauthorized = false;
      throw const UnauthorizedNetworkException('Token expired');
    }
    if (failNextAskWithNetworkError) {
      failNextAskWithNetworkError = false;
      throw const NetworkException('Backend unavailable');
    }

    final now = DateTime.now().toUtc();
    final userMsg = ChatMessageModel(
      id: 'msg_u_$askCount',
      conversationId: conversationId,
      content: prompt,
      isUser: true,
      timestamp: now,
      idempotencyKey: idempotencyKey,
    );
    final aiMsg = ChatMessageModel(
      id: 'msg_a_$askCount',
      conversationId: conversationId,
      content: 'Here are relaxing tracks grounded in your catalog.',
      isUser: false,
      timestamp: now,
    );
    if (conversationId != null) {
      persistedMessages
          .putIfAbsent(conversationId, () => <ChatMessageModel>[])
          .addAll(<ChatMessageModel>[userMsg, aiMsg]);
    }
    return AssistantResponseModel(
      replyText: aiMsg.content,
      userMessage: userMsg,
      assistantMessage: aiMsg,
      conversationId: conversationId,
    );
  }
}

void main() {
  test('Phase 7.6 Caching & Invalidation prevents redundant mood/conversation calls and refreshes after new events', () async {
    final repo = _Phase76FakeRepository();
    final provider = AssistantProvider(
      repository: repo,
      readAccessToken: () async => 'valid-jwt',
    );

    await provider.loadMoodActivityDiscovery(mood: 'relaxed');
    await provider.loadMoodActivityDiscovery(mood: 'relaxed');
    expect(repo.moodFetchCount, 1);

    // Recording a new interaction invalidates the discovery cache.
    final recorded = await provider.recordListeningEvents(const [
      ListeningEventInput(
        eventType: ListeningEventType.songPlayed,
        trackId: 'trk_relax_1',
        artistName: 'Ambient Drift',
      ),
    ]);
    expect(recorded, 1);

    await provider.loadMoodActivityDiscovery(mood: 'relaxed');
    expect(repo.moodFetchCount, 2);

    // Conversations list caches within TTL and refreshes when forced.
    await provider.createConversation(title: 'Evening Focus');
    await provider.loadConversations();
    await provider.loadConversations();
    expect(repo.conversationsFetchCount, 1);

    await provider.loadConversations(forceRefresh: true);
    expect(repo.conversationsFetchCount, 2);
  });

  test('Phase 7.6 Error Handling recovers from backend outage with BR-011 idempotency, handles 401, and never throws on event tracking failure', () async {
    final repo = _Phase76FakeRepository();
    final provider = AssistantProvider(
      repository: repo,
      readAccessToken: () async => 'valid-jwt',
    );

    // Backend unavailable -> inline retryable error bubble.
    repo.failNextAskWithNetworkError = true;
    final firstAttempt = await provider.sendPrompt('Play relaxing songs');
    expect(firstAttempt, isFalse);
    expect(provider.messages.last.isError, isTrue);
    final errorBubble = provider.messages.last;

    // Retry reuses exact same BR-011 idempotency key and succeeds.
    final retried = await provider.retryFailedMessage(errorBubble);
    expect(retried, isTrue);
    expect(repo.seenIdempotencyKeys.length, 2);
    expect(repo.seenIdempotencyKeys[0], repo.seenIdempotencyKeys[1]);
    expect(provider.messages.any((m) => m.isError), isFalse);

    // Expired auth sets isSessionExpired.
    repo.failNextAskWithUnauthorized = true;
    final expiredResult = await provider.sendPrompt('Another prompt');
    expect(expiredResult, isFalse);
    expect(provider.isSessionExpired, isTrue);

    // Event recording failure never throws or blocks caller.
    repo.failEventRecording = true;
    final failedRecordCount = await provider.recordListeningEvents(const [
      ListeningEventInput(
        eventType: ListeningEventType.songPlayed,
        trackId: 'trk_1',
      ),
    ]);
    expect(failedRecordCount, 0);
  });

  test('Phase 7.6 Scenario E: Conversation Persistence restores threads after simulated app restart', () async {
    final repo = _Phase76FakeRepository();
    final session1 = AssistantProvider(
      repository: repo,
      readAccessToken: () async => 'valid-jwt',
    );

    final created = await session1.createConversation(title: 'Study Mix');
    expect(created, isNotNull);
    final sent = await session1.sendPrompt('Recommend deep focus tracks');
    expect(sent, isTrue);

    // Simulate app close & reopen with a brand new AssistantProvider instance.
    final session2 = AssistantProvider(
      repository: repo,
      readAccessToken: () async => 'valid-jwt',
    );
    await session2.loadConversations();
    expect(session2.conversations.any((c) => c.id == created!.id), isTrue);

    await session2.selectConversation(created!.id);
    expect(session2.messages.length, 2);
    expect(session2.messages.first.content, 'Recommend deep focus tracks');
  });
}
