import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Communicates with the Python AI assistant endpoint.
class AssistantService {
  AssistantService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<Map<String, dynamic>> sendMessage(String prompt) {
    return _apiClient.post(
      ApiEndpoints.assistantChat,
      body: <String, dynamic>{'prompt': prompt},
    );
  }
}
