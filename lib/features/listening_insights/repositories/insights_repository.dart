import '../models/listening_insights_model.dart';
import '../services/listening_insights_service.dart';

/// Repository providing listening statistics and trends.
class InsightsRepository {
  InsightsRepository({ListeningInsightsService? service})
    : _service = service ?? ListeningInsightsService();

  final ListeningInsightsService _service;

  Future<ListeningInsightsModel?> getInsights(String userId) async {
    final data = await _service.fetchInsights(userId);
    if (data == null) return null;
    return ListeningInsightsModel.fromMap(data);
  }
}
