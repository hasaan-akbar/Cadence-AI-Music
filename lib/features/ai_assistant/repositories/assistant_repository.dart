import '../models/assistant_conversation_model.dart';
import '../models/assistant_recommendation_model.dart';
import '../models/assistant_response_model.dart';
import '../models/mood_activity_model.dart';
import '../models/personalization_model.dart';
import '../services/assistant_service.dart';

/// Repository coordinating conversational requests, owner-scoped conversation
/// threads, and personalized recommendations with the Cadence AI Dart backend
/// (Phase 7.1).
class AssistantRepository {
  AssistantRepository({AssistantService? service})
    : _service = service ?? AssistantService();

  final AssistantService _service;

  Future<AssistantHistoryPayload> fetchHistory({
    required String accessToken,
    int limit = 50,
    String? conversationId,
  }) async {
    final raw = await _service.fetchHistory(
      accessToken: accessToken,
      limit: limit,
      conversationId: conversationId,
    );
    return AssistantHistoryPayload.fromMap(_unwrapData(raw));
  }

  Future<AssistantResponseModel> askAssistant(
    String prompt, {
    String? accessToken,
    String? conversationId,
    String? idempotencyKey,
    Map<String, dynamic>? playbackContext,
  }) async {
    final raw = await _service.sendMessage(
      prompt,
      accessToken: accessToken,
      conversationId: conversationId,
      idempotencyKey: idempotencyKey,
      playbackContext: playbackContext,
    );
    return AssistantResponseModel.fromMap(_unwrapData(raw));
  }

  Future<int> clearHistory({
    required String accessToken,
    String? conversationId,
  }) async {
    final raw = await _service.clearHistory(
      accessToken: accessToken,
      conversationId: conversationId,
    );
    final data = _unwrapData(raw);
    return (data['deletedCount'] as num?)?.toInt() ?? 0;
  }

  Future<void> deleteMessage({
    required String messageId,
    required String accessToken,
  }) async {
    await _service.deleteMessage(
      messageId: messageId,
      accessToken: accessToken,
    );
  }

  Future<List<AssistantConversationModel>> listConversations({
    required String accessToken,
    int limit = 20,
    bool includeArchived = false,
  }) async {
    final raw = await _service.listConversations(
      accessToken: accessToken,
      limit: limit,
      includeArchived: includeArchived,
    );
    final data = _unwrapData(raw);
    final list = data['conversations'];
    if (list is! List) return const <AssistantConversationModel>[];
    return list
        .whereType<Map>()
        .map(
          (item) => AssistantConversationModel.fromMap(
            Map<String, dynamic>.from(item),
          ),
        )
        .toList(growable: false);
  }

  Future<AssistantConversationModel> createConversation({
    required String accessToken,
    String? title,
  }) async {
    final raw = await _service.createConversation(
      accessToken: accessToken,
      title: title,
    );
    final data = _unwrapData(raw);
    final conv = data['conversation'];
    return AssistantConversationModel.fromMap(
      conv is Map ? Map<String, dynamic>.from(conv) : data,
    );
  }

  Future<AssistantConversationModel> updateConversation({
    required String conversationId,
    required String accessToken,
    String? title,
    bool? isArchived,
  }) async {
    final raw = await _service.updateConversation(
      conversationId: conversationId,
      accessToken: accessToken,
      title: title,
      isArchived: isArchived,
    );
    final data = _unwrapData(raw);
    final conv = data['conversation'];
    return AssistantConversationModel.fromMap(
      conv is Map ? Map<String, dynamic>.from(conv) : data,
    );
  }

  Future<void> deleteConversation({
    required String conversationId,
    required String accessToken,
  }) async {
    await _service.deleteConversation(
      conversationId: conversationId,
      accessToken: accessToken,
    );
  }

  Future<AssistantRecommendationResult> fetchRecommendations({
    required String accessToken,
    String? seedPrompt,
    String? mood,
    List<String> genres = const <String>[],
    String? language,
    int? minBpm,
    int? maxBpm,
    int limit = 6,
    int page = 1,
    Map<String, dynamic>? playbackContext,
  }) async {
    final raw = await _service.fetchRecommendations(
      accessToken: accessToken,
      seedPrompt: seedPrompt,
      mood: mood,
      genres: genres,
      language: language,
      minBpm: minBpm,
      maxBpm: maxBpm,
      limit: limit,
      page: page,
      playbackContext: playbackContext,
    );
    return AssistantRecommendationResult.fromMap(_unwrapData(raw));
  }

  Future<RecommendationFeedPayload> fetchRecommendationFeed({
    required String accessToken,
    String? category,
    int limit = 6,
    int page = 1,
  }) async {
    final raw = await _service.fetchRecommendationFeed(
      accessToken: accessToken,
      category: category,
      limit: limit,
      page: page,
    );
    return RecommendationFeedPayload.fromMap(_unwrapData(raw));
  }

  Future<AssistantRecommendationResult> fetchSimilarTracks({
    required String trackId,
    required String accessToken,
    int limit = 6,
    int page = 1,
  }) async {
    final raw = await _service.fetchSimilarTracks(
      trackId: trackId,
      accessToken: accessToken,
      limit: limit,
      page: page,
    );
    return AssistantRecommendationResult.fromMap(_unwrapData(raw));
  }

  Future<MoodActivityDiscoveryResult> fetchMoodActivityDiscovery({
    required String accessToken,
    String? mood,
    String? activity,
    int limit = 10,
    int page = 1,
  }) async {
    final raw = await _service.fetchMoodActivityDiscovery(
      accessToken: accessToken,
      mood: mood,
      activity: activity,
      limit: limit,
      page: page,
    );
    return MoodActivityDiscoveryResult.fromMap(_unwrapData(raw));
  }

  Future<int> recordPersonalizationEvents({
    required String accessToken,
    required List<ListeningEventInput> events,
  }) async {
    if (events.isEmpty) return 0;
    final raw = await _service.recordPersonalizationEvents(
      accessToken: accessToken,
      events: events.map((e) => e.toApiJson()).toList(growable: false),
    );
    final data = _unwrapData(raw);
    return (data['recordedCount'] as num?)?.toInt() ?? 0;
  }

  Future<UserMusicProfileModel> fetchUserMusicProfile({
    required String accessToken,
  }) async {
    final raw = await _service.fetchUserMusicProfile(accessToken: accessToken);
    return UserMusicProfileModel.fromMap(_unwrapData(raw));
  }

  Future<PersonalMusicInsightsModel> fetchPersonalInsights({
    required String accessToken,
    int windowDays = 30,
  }) async {
    final raw = await _service.fetchPersonalInsights(
      accessToken: accessToken,
      windowDays: windowDays,
    );
    return PersonalMusicInsightsModel.fromMap(_unwrapData(raw));
  }

  Future<int> clearPersonalizationHistory({required String accessToken}) async {
    final raw = await _service.clearPersonalizationHistory(
      accessToken: accessToken,
    );
    final data = _unwrapData(raw);
    return (data['deletedCount'] as num?)?.toInt() ?? 0;
  }

  Map<String, dynamic> _unwrapData(Map<String, dynamic> envelope) {
    final data = envelope['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return envelope;
  }
}
