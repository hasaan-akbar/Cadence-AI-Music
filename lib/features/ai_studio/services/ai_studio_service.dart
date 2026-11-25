import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Communicates with the Python AI Studio endpoints for synthesis and stem separation.
class AiStudioService {
  AiStudioService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<Map<String, dynamic>> synthesizeAudio(Map<String, dynamic> payload) {
    return _apiClient.post(ApiEndpoints.studioSynthesize, body: payload);
  }

  Future<Map<String, dynamic>> isolateStems(String trackId) {
    return _apiClient.post(
      ApiEndpoints.stemIsolation,
      body: <String, dynamic>{'trackId': trackId},
    );
  }
}
