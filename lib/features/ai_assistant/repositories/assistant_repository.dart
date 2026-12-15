import '../models/assistant_response_model.dart';
import '../services/assistant_service.dart';

/// Repository coordinating conversational requests and owner-scoped message
/// history with the Cadence AI Dart backend.
class AssistantRepository {
  AssistantRepository({AssistantService? service})
    : _service = service ?? AssistantService();

  final AssistantService _service;

  Future<AssistantHistoryPayload> fetchHistory({
    required String accessToken,
    int limit = 50,
  }) async {
    final raw = await _service.fetchHistory(
      accessToken: accessToken,
      limit: limit,
    );
    return AssistantHistoryPayload.fromMap(_unwrapData(raw));
  }

  Future<AssistantResponseModel> askAssistant(
    String prompt, {
    String? accessToken,
    String? idempotencyKey,
    Map<String, dynamic>? playbackContext,
  }) async {
    final raw = await _service.sendMessage(
      prompt,
      accessToken: accessToken,
      idempotencyKey: idempotencyKey,
      playbackContext: playbackContext,
    );
    return AssistantResponseModel.fromMap(_unwrapData(raw));
  }

  Future<int> clearHistory({required String accessToken}) async {
    final raw = await _service.clearHistory(accessToken: accessToken);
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
