import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Communicates with the Python AI service to generate custom playlists.
class AiPlaylistService {
  AiPlaylistService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<Map<String, dynamic>> generatePlaylist(Map<String, dynamic> request) {
    return _apiClient.post(ApiEndpoints.generatePlaylist, body: request);
  }
}
