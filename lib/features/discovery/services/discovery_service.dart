import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Fetches personalized music recommendations from the Dart backend discovery
/// REST endpoint (`GET /api/v1/discovery/recommendations`).
class DiscoveryService {
  DiscoveryService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<Map<String, dynamic>> fetchRecommendations({
    String? category,
    String? accessToken,
    int limit = 20,
  }) {
    final query = <String, String>{
      if (category != null && category.isNotEmpty && category != 'All')
        'category': category,
      'limit': '$limit',
    };
    final headers = (accessToken != null && accessToken.isNotEmpty)
        ? ApiClient.bearerHeaders(accessToken)
        : null;
    return _apiClient.get(
      ApiEndpoints.discoveryRecommendations,
      queryParameters: query,
      headers: headers,
    );
  }
}
