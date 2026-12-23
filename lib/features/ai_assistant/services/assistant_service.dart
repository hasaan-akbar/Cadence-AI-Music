import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Communicates with the Cadence AI Dart backend assistant endpoints
/// (`/api/v1/assistant/*`).
///
/// AI provider credentials never live in Flutter; every request is mediated
/// through the authenticated Dart backend (SRS §4.4, NFR-SEC-04, Phase 7.1).
class AssistantService {
  AssistantService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches the authenticated user's persisted conversation history,
  /// optionally scoped to [conversationId].
  Future<Map<String, dynamic>> fetchHistory({
    required String accessToken,
    int limit = 50,
    String? conversationId,
  }) {
    return _apiClient.get(
      ApiEndpoints.assistantMessages,
      queryParameters: <String, String>{
        'limit': '$limit',
        if (conversationId != null && conversationId.trim().isNotEmpty)
          'conversationId': conversationId.trim(),
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Submits a natural-language prompt to the Dart backend AI assistant.
  Future<Map<String, dynamic>> sendMessage(
    String prompt, {
    String? accessToken,
    String? conversationId,
    String? idempotencyKey,
    Map<String, dynamic>? playbackContext,
  }) {
    final body = <String, dynamic>{
      'prompt': prompt,
      if (conversationId != null && conversationId.trim().isNotEmpty)
        'conversationId': conversationId.trim(),
      if (idempotencyKey != null && idempotencyKey.isNotEmpty)
        'idempotencyKey': idempotencyKey,
      if (playbackContext != null && playbackContext.isNotEmpty)
        'context': playbackContext,
    };
    return _apiClient.post(
      ApiEndpoints.assistantMessages,
      body: body,
      headers: (accessToken != null && accessToken.isNotEmpty)
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
  }

  /// Deletes all conversation messages belonging to the authenticated user,
  /// or only those inside [conversationId] when supplied.
  Future<Map<String, dynamic>> clearHistory({
    required String accessToken,
    String? conversationId,
  }) {
    return _apiClient.delete(
      ApiEndpoints.assistantMessages,
      queryParameters:
          (conversationId != null && conversationId.trim().isNotEmpty)
          ? <String, String>{'conversationId': conversationId.trim()}
          : null,
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Deletes a single message owned by the authenticated user.
  Future<Map<String, dynamic>> deleteMessage({
    required String messageId,
    required String accessToken,
  }) {
    return _apiClient.delete(
      ApiEndpoints.assistantMessageItem(messageId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Lists the authenticated user's saved conversation threads.
  Future<Map<String, dynamic>> listConversations({
    required String accessToken,
    int limit = 20,
    bool includeArchived = false,
  }) {
    return _apiClient.get(
      ApiEndpoints.assistantConversations,
      queryParameters: <String, String>{
        'limit': '$limit',
        if (includeArchived) 'includeArchived': 'true',
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Creates a new owner-scoped conversation thread.
  Future<Map<String, dynamic>> createConversation({
    required String accessToken,
    String? title,
  }) {
    return _apiClient.post(
      ApiEndpoints.assistantConversations,
      body: <String, dynamic>{
        if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Renames or archives an owner-scoped conversation thread.
  Future<Map<String, dynamic>> updateConversation({
    required String conversationId,
    required String accessToken,
    String? title,
    bool? isArchived,
  }) {
    return _apiClient.patch(
      ApiEndpoints.assistantConversationItem(conversationId),
      body: <String, dynamic>{
        'title': ?title,
        'isArchived': ?isArchived,
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Deletes an owner-scoped conversation thread and its messages.
  Future<Map<String, dynamic>> deleteConversation({
    required String conversationId,
    required String accessToken,
  }) {
    return _apiClient.delete(
      ApiEndpoints.assistantConversationItem(conversationId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Fetches catalog-grounded, personalized AI recommendations.
  Future<Map<String, dynamic>> fetchRecommendations({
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
  }) {
    return _apiClient.post(
      ApiEndpoints.assistantRecommendations,
      body: <String, dynamic>{
        if (seedPrompt != null && seedPrompt.trim().isNotEmpty)
          'seedPrompt': seedPrompt.trim(),
        if (mood != null && mood.trim().isNotEmpty) 'mood': mood.trim(),
        if (genres.isNotEmpty) 'genres': genres,
        if (language != null && language.trim().isNotEmpty)
          'language': language.trim(),
        'minBpm': ?minBpm,
        'maxBpm': ?maxBpm,
        'limit': limit,
        'page': page,
        if (playbackContext != null && playbackContext.isNotEmpty)
          'context': playbackContext,
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Fetches paginated Phase 7.3 Discovery Category recommendation shelves.
  Future<Map<String, dynamic>> fetchRecommendationFeed({
    required String accessToken,
    String? category,
    int limit = 6,
    int page = 1,
  }) {
    return _apiClient.get(
      ApiEndpoints.assistantRecommendationsFeed,
      queryParameters: <String, String>{
        'limit': '$limit',
        'page': '$page',
        if (category != null && category.trim().isNotEmpty)
          'category': category.trim(),
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Fetches paginated tracks similar to [trackId].
  Future<Map<String, dynamic>> fetchSimilarTracks({
    required String trackId,
    required String accessToken,
    int limit = 6,
    int page = 1,
  }) {
    return _apiClient.get(
      ApiEndpoints.assistantSimilarTracks(trackId),
      queryParameters: <String, String>{'limit': '$limit', 'page': '$page'},
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Fetches a personalized mood and/or activity music collection (Phase 7.4).
  Future<Map<String, dynamic>> fetchMoodActivityDiscovery({
    required String accessToken,
    String? mood,
    String? activity,
    int limit = 10,
    int page = 1,
  }) {
    return _apiClient.get(
      ApiEndpoints.assistantMoodActivityDiscovery,
      queryParameters: <String, String>{
        if (mood != null && mood.trim().isNotEmpty) 'mood': mood.trim(),
        if (activity != null && activity.trim().isNotEmpty)
          'activity': activity.trim(),
        'limit': '$limit',
        'page': '$page',
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Submits batched listening interaction events (Phase 7.5).
  Future<Map<String, dynamic>> recordPersonalizationEvents({
    required String accessToken,
    required List<Map<String, dynamic>> events,
  }) {
    return _apiClient.post(
      ApiEndpoints.assistantPersonalizationEvents,
      body: <String, dynamic>{'events': events},
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Fetches the authenticated user's personalized music profile (Phase 7.5).
  Future<Map<String, dynamic>> fetchUserMusicProfile({
    required String accessToken,
  }) {
    return _apiClient.get(
      ApiEndpoints.assistantPersonalizationProfile,
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Fetches personal music insights computed from collected events (Phase 7.5).
  Future<Map<String, dynamic>> fetchPersonalInsights({
    required String accessToken,
    int windowDays = 30,
  }) {
    return _apiClient.get(
      ApiEndpoints.assistantPersonalizationInsights,
      queryParameters: <String, String>{'days': '$windowDays'},
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Clears the authenticated user's personalization history (Phase 7.5).
  Future<Map<String, dynamic>> clearPersonalizationHistory({
    required String accessToken,
  }) {
    return _apiClient.delete(
      ApiEndpoints.assistantPersonalizationHistory,
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }
}
