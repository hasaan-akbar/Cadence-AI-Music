import '../models/recommendation_model.dart';
import '../services/discovery_service.dart';

/// Repository coordinating personalized music discovery recommendations.
class DiscoveryRepository {
  DiscoveryRepository({DiscoveryService? service})
    : _service = service ?? DiscoveryService();

  final DiscoveryService _service;

  Future<DiscoveryRecommendationsPayload> getDiscoveryPayload({
    String? category,
    String? accessToken,
    int limit = 20,
  }) async {
    final raw = await _service.fetchRecommendations(
      category: category,
      accessToken: accessToken,
      limit: limit,
    );
    return DiscoveryRecommendationsPayload.fromResponse(raw);
  }

  Future<List<RecommendationModel>> getRecommendations({
    String? category,
    String? accessToken,
  }) async {
    final payload = await getDiscoveryPayload(
      category: category,
      accessToken: accessToken,
    );
    return payload.recommendations;
  }
}
