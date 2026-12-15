import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Communicates with the Cadence AI Dart backend to generate catalogue-grounded
/// AI playlist proposals (`POST /api/v1/playlists/ai-proposals`).
class AiPlaylistService {
  AiPlaylistService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<Map<String, dynamic>> generatePlaylist(
    Map<String, dynamic> request, {
    String? accessToken,
  }) {
    return _apiClient.post(
      ApiEndpoints.playlistAiProposals,
      body: request,
      headers: (accessToken != null && accessToken.isNotEmpty)
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
  }
}
