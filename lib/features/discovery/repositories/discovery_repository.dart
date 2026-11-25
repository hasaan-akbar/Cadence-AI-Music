import '../models/recommendation_model.dart';
import '../services/discovery_service.dart';

/// Repository providing AI discovery recommendations.
class DiscoveryRepository {
  DiscoveryRepository({DiscoveryService? service})
    : _service = service ?? DiscoveryService();

  final DiscoveryService _service;

  Future<List<RecommendationModel>> getRecommendations() async {
    final data = await _service.fetchRecommendations();
    final list = data['recommendations'] as Iterable? ?? const <dynamic>[];
    return list
        .whereType<Map<String, dynamic>>()
        .map(RecommendationModel.fromMap)
        .toList();
  }
}
