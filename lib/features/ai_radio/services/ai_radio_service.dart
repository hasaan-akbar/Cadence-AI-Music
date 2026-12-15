import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Communicates with the Cadence AI Dart backend radio endpoints
/// (`/api/v1/radio/stations`).
class AiRadioService {
  AiRadioService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Lists available public AI radio stations (and user's custom stations when
  /// [accessToken] is provided).
  Future<Map<String, dynamic>> fetchStations({
    String category = 'all',
    String? query,
    String? accessToken,
  }) {
    final params = <String, String>{
      if (category.trim().isNotEmpty && category != 'all')
        'category': category.trim(),
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
    };
    return _apiClient.get(
      ApiEndpoints.radioStations,
      queryParameters: params.isEmpty ? null : params,
      headers: (accessToken != null && accessToken.isNotEmpty)
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
  }

  /// Fetches a single station and its ordered playable canonical tracks.
  Future<Map<String, dynamic>> fetchStationDetails(
    String stationId, {
    String? accessToken,
  }) {
    return _apiClient.get(
      ApiEndpoints.radioStationItem(stationId),
      headers: (accessToken != null && accessToken.isNotEmpty)
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
  }

  /// Creates an authenticated user's custom prompt radio station.
  Future<Map<String, dynamic>> createCustomStation({
    required String prompt,
    String? name,
    int noveltyRatio = 68,
    int minBpm = 90,
    int maxBpm = 130,
    required String accessToken,
  }) {
    return _apiClient.post(
      ApiEndpoints.radioStations,
      body: <String, dynamic>{
        'prompt': prompt,
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
        'noveltyRatio': noveltyRatio,
        'minBpm': minBpm,
        'maxBpm': maxBpm,
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Deletes a custom station owned by the authenticated user.
  Future<Map<String, dynamic>> deleteCustomStation({
    required String stationId,
    required String accessToken,
  }) {
    return _apiClient.delete(
      ApiEndpoints.radioStationItem(stationId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }
}
