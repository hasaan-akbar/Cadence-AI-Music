import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Communicates with the Dart backend AI Studio endpoints (`/api/v1/studio`)
/// which mediate authenticated access to the server-side AI/audio-processing
/// engine and MongoDB `ai_tasks` collection.
class AiStudioService {
  AiStudioService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches Studio capabilities, hidden gem track, and authenticated taste
  /// profile + recent tasks from `GET /api/v1/studio/overview`.
  Future<Map<String, dynamic>> fetchOverview({String? accessToken}) {
    final headers = (accessToken != null && accessToken.isNotEmpty)
        ? ApiClient.bearerHeaders(accessToken)
        : null;
    return _apiClient.get(ApiEndpoints.studioOverview, headers: headers);
  }

  /// Fetches the authenticated user's persisted studio tasks (`GET /api/v1/studio/tasks`).
  Future<Map<String, dynamic>> fetchTasks({
    required String accessToken,
    int limit = 20,
  }) {
    return _apiClient.get(
      '${ApiEndpoints.studioTasks}?limit=$limit',
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Dispatches a real soundscape synthesis request to `POST /api/v1/studio/synthesize`.
  Future<Map<String, dynamic>> synthesizeAudio(
    Map<String, dynamic> payload, {
    String? accessToken,
    String? idempotencyKey,
  }) {
    final headers = <String, String>{
      if (accessToken != null && accessToken.isNotEmpty)
        ...ApiClient.bearerHeaders(accessToken),
      if (idempotencyKey != null && idempotencyKey.isNotEmpty)
        'Idempotency-Key': idempotencyKey,
    };
    return _apiClient.post(
      ApiEndpoints.studioSynthesize,
      headers: headers.isEmpty ? null : headers,
      body: payload,
    );
  }

  /// Fetches the latest status and outputs of a single studio task
  /// (`GET /api/v1/studio/tasks/<taskId>`).
  Future<Map<String, dynamic>> fetchTask({
    required String taskId,
    required String accessToken,
  }) {
    return _apiClient.get(
      ApiEndpoints.studioTaskItem(taskId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Dispatches a real stem isolation request (track-based or prompt-based)
  /// to `POST /api/v1/studio/stems`.
  Future<Map<String, dynamic>> isolateStems(
    String? trackId, {
    String? prompt,
    List<String>? selectedStems,
    int? bpm,
    String? musicalKey,
    int? durationSeconds,
    int? coherence,
    Map<String, double>? stemLevels,
    String? accessToken,
    String? idempotencyKey,
  }) {
    final headers = <String, String>{
      if (accessToken != null && accessToken.isNotEmpty)
        ...ApiClient.bearerHeaders(accessToken),
      if (idempotencyKey != null && idempotencyKey.isNotEmpty)
        'Idempotency-Key': idempotencyKey,
    };
    final body = <String, dynamic>{
      if (trackId != null && trackId.isNotEmpty) 'trackId': trackId,
      if (prompt != null && prompt.isNotEmpty) 'prompt': prompt,
      if (selectedStems != null && selectedStems.isNotEmpty)
        'selectedStems': selectedStems,
      'bpm': ?bpm,
      if (musicalKey != null && musicalKey.isNotEmpty) 'musicalKey': musicalKey,
      'durationSeconds': ?durationSeconds,
      'coherence': ?coherence,
      if (stemLevels != null && stemLevels.isNotEmpty) 'stemLevels': stemLevels,
    };
    return _apiClient.post(
      ApiEndpoints.stemIsolation,
      headers: headers.isEmpty ? null : headers,
      body: body,
    );
  }

  /// Cancels an in-progress studio task via `POST /api/v1/studio/tasks/<taskId>/cancel`.
  Future<Map<String, dynamic>> cancelTask({
    required String taskId,
    required String accessToken,
  }) {
    return _apiClient.post(
      ApiEndpoints.studioTaskCancel(taskId),
      headers: ApiClient.bearerHeaders(accessToken),
      body: const <String, dynamic>{},
    );
  }

  /// Deletes an owned studio task via `DELETE /api/v1/studio/tasks/<taskId>`.
  Future<Map<String, dynamic>> deleteTask({
    required String taskId,
    required String accessToken,
  }) {
    return _apiClient.delete(
      ApiEndpoints.studioTaskItem(taskId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }
}
