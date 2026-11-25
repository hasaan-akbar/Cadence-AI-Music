import '../models/assistant_response_model.dart';
import '../services/assistant_service.dart';

/// Repository coordinating conversational requests with the AI assistant.
class AssistantRepository {
  AssistantRepository({AssistantService? service})
    : _service = service ?? AssistantService();

  final AssistantService _service;

  Future<AssistantResponseModel> askAssistant(String prompt) async {
    final data = await _service.sendMessage(prompt);
    return AssistantResponseModel.fromMap(data);
  }
}
