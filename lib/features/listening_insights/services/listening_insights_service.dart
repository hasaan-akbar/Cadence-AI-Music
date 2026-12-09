/// Service contract for fetching user listening analytics.
///
/// Pending integration with the custom Dart backend and MongoDB.
class ListeningInsightsService {
  const ListeningInsightsService();

  Future<Map<String, dynamic>?> fetchInsights(String userId) async {
    throw UnimplementedError(
      'ListeningInsightsService.fetchInsights requires Dart backend and '
      'MongoDB integration.',
    );
  }
}
