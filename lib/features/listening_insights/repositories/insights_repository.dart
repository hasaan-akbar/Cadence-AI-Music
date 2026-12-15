import '../models/listening_insights_model.dart';
import '../services/listening_insights_service.dart';

/// Repository coordinating user-scoped listening statistics and JSON exports.
class InsightsRepository {
  InsightsRepository({ListeningInsightsService? service})
    : _service = service ?? ListeningInsightsService();

  final ListeningInsightsService _service;

  Future<ListeningInsightsModel?> getInsights({
    required String accessToken,
    InsightsPeriod period = InsightsPeriod.week,
  }) async {
    final data = await _service.fetchInsights(
      accessToken: accessToken,
      period: period,
    );
    if (data == null) return null;
    return ListeningInsightsModel.fromMap(data);
  }

  Future<Map<String, dynamic>> exportInsights({
    required String accessToken,
    InsightsPeriod period = InsightsPeriod.week,
  }) {
    return _service.exportInsights(accessToken: accessToken, period: period);
  }
}
