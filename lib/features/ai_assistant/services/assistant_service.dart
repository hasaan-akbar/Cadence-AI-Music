import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Communicates with the Cadence AI Dart backend assistant endpoints
/// (`/api/v1/assistant/messages`).
///
/// AI provider credentials never live in Flutter; every request is mediated
/// through the authenticated Dart backend (SRS §4.4, NFR-SEC-04).
class AssistantService {
  AssistantService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches the authenticated user's persisted conversation history.
  Future<Map<String, dynamic>> fetchHistory({
    required String accessToken,
    int limit = 50,
  }) {
    return _apiClient.get(
      ApiEndpoints.assistantMessages,
      queryParameters: <String, String>{'limit': '$limit'},
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Submits a natural-language prompt to the Dart backend AI assistant.
  Future<Map<String, dynamic>> sendMessage(
    String prompt, {
    String? accessToken,
    String? idempotencyKey,
    Map<String, dynamic>? playbackContext,
  }) {
    final body = <String, dynamic>{
      'prompt': prompt,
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

  /// Deletes all conversation messages belonging to the authenticated user.
  Future<Map<String, dynamic>> clearHistory({required String accessToken}) {
    return _apiClient.delete(
      ApiEndpoints.assistantMessages,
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
}
