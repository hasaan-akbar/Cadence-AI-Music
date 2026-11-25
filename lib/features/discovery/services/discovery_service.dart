import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Fetches personalized music recommendations from the AI discovery service.
class DiscoveryService {
  DiscoveryService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<Map<String, dynamic>> fetchRecommendations() {
    return _apiClient.get(ApiEndpoints.discoveryRecommendations);
  }
}
