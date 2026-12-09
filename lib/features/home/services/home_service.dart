import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// REST service communicating with the Dart backend Home Discovery endpoints.
class HomeService {
  HomeService({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches the Home Discovery feed (`GET /api/v1/home/feed`).
  Future<Map<String, dynamic>> fetchHomeFeed({
    String? category,
    String? accessToken,
  }) {
    final query = (category != null && category.isNotEmpty && category != 'All')
        ? <String, String>{'category': category}
        : null;
    final headers = (accessToken != null && accessToken.isNotEmpty)
        ? ApiClient.bearerHeaders(accessToken)
        : null;
    return _apiClient.get(
      ApiEndpoints.homeFeed,
      queryParameters: query,
      headers: headers,
    );
  }

  /// Fetches legacy section list summary from `GET /api/v1/home/feed`.
  Future<List<Map<String, dynamic>>> fetchHomeSections({
    String? accessToken,
  }) async {
    final response = await fetchHomeFeed(accessToken: accessToken);
    final data = response['data'];
    if (data is Map<String, dynamic> && data['sections'] is List) {
      return (data['sections'] as List)
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
    }
    return const <Map<String, dynamic>>[];
  }

  /// Records a track play event (`POST /api/v1/home/recently-played`).
  Future<void> recordRecentlyPlayed({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 0,
    String source = 'home_discovery',
  }) async {
    await _apiClient.post(
      ApiEndpoints.homeRecentlyPlayed,
      headers: ApiClient.bearerHeaders(accessToken),
      body: <String, dynamic>{
        'trackId': trackId,
        'listenedSeconds': listenedSeconds,
        'source': source,
      },
    );
  }

  /// Toggles like status for [trackId] (`POST /api/v1/home/tracks/:id/like`).
  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.homeTrackLike(trackId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is Map<String, dynamic> && data['isLiked'] is bool) {
      return data['isLiked'] as bool;
    }
    return false;
  }
}
