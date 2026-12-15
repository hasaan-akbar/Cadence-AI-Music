import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/network_exceptions.dart';
import '../models/listening_insights_model.dart';

/// REST service fetching strictly user-owned aggregated listening insights and
/// export payloads from `/api/v1/insights` (SRS Screen 22, FR-AN-01).
class ListeningInsightsService {
  ListeningInsightsService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches aggregated listening insights for the authenticated user.
  Future<Map<String, dynamic>?> fetchInsights({
    required String accessToken,
    InsightsPeriod period = InsightsPeriod.week,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.listeningInsights,
      queryParameters: <String, String>{'period': period.apiValue},
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    throw const NetworkException('Unexpected listening insights response.');
  }

  /// Fetches the exportable JSON document for the authenticated user's
  /// listening insights (SRS §12.2 data export path).
  Future<Map<String, dynamic>> exportInsights({
    required String accessToken,
    InsightsPeriod period = InsightsPeriod.week,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.listeningInsightsExport,
      queryParameters: <String, String>{'period': period.apiValue},
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    throw const NetworkException('Unexpected insights export response.');
  }
}
