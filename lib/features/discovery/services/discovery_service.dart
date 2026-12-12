import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Fetches personalized music recommendations and persists explicit user
/// playback/like interactions through the Dart backend REST APIs.
class DiscoveryService {
  DiscoveryService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<Map<String, dynamic>> fetchRecommendations({
    String? category,
    String? mood,
    String? accessToken,
    int limit = 20,
  }) {
    final query = <String, String>{
      if (category != null && category.isNotEmpty && category != 'All')
        'category': category,
      if (mood != null && mood.isNotEmpty && mood != 'All') 'mood': mood,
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

  /// Fetches Sonic Discovery Radar data from `GET /api/v1/discovery/radar`.
  Future<Map<String, dynamic>> fetchRadar({
    String mode = 'radar_feed',
    String? cluster,
    int? minBpm,
    int? maxBpm,
    String? accessToken,
    int limit = 16,
  }) {
    final query = <String, String>{
      'mode': mode,
      if (cluster != null && cluster.isNotEmpty) 'cluster': cluster,
      if (minBpm != null) 'minBpm': '$minBpm',
      if (maxBpm != null) 'maxBpm': '$maxBpm',
      'limit': '$limit',
    };
    final headers = (accessToken != null && accessToken.isNotEmpty)
        ? ApiClient.bearerHeaders(accessToken)
        : null;
    return _apiClient.get(
      ApiEndpoints.discoveryRadar,
      queryParameters: query,
      headers: headers,
    );
  }

  /// Fetches documented Sound Archetypes enriched with MongoDB catalog tracks
  /// and user preferences from `GET /api/v1/discovery/archetypes`.
  Future<Map<String, dynamic>> fetchArchetypes({
    String? tag,
    String? accessToken,
    int limit = 12,
  }) {
    final query = <String, String>{
      if (tag != null && tag.isNotEmpty && tag != 'All') 'tag': tag,
      'limit': '$limit',
    };
    final headers = (accessToken != null && accessToken.isNotEmpty)
        ? ApiClient.bearerHeaders(accessToken)
        : null;
    return _apiClient.get(
      ApiEndpoints.discoveryArchetypes,
      queryParameters: query,
      headers: headers,
    );
  }

  /// Persists updated favorite genres via `PATCH /api/v1/users/me/preferences`
  /// so the Sonic Discovery Radar immediately recalibrates to the user's taste.
  Future<Map<String, dynamic>> updateFavoriteGenres({
    required List<String> favoriteGenres,
    required String accessToken,
  }) {
    return _apiClient.patch(
      ApiEndpoints.userPreferences,
      headers: ApiClient.bearerHeaders(accessToken),
      body: <String, dynamic>{'favoriteGenres': favoriteGenres},
    );
  }

  /// Persists a track play to MongoDB `listening_history` when explicitly
  /// played by an authenticated user.
  Future<void> recordPlay({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 30,
  }) async {
    await _apiClient.post(
      ApiEndpoints.homeRecentlyPlayed,
      headers: ApiClient.bearerHeaders(accessToken),
      body: <String, dynamic>{
        'trackId': trackId,
        'listenedSeconds': listenedSeconds,
        'source': 'recommendations',
      },
    );
  }

  /// Persists an explicit Discovery Radar track play to `listening_history`.
  Future<void> recordRadarPlay({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 30,
  }) async {
    await _apiClient.post(
      ApiEndpoints.homeRecentlyPlayed,
      headers: ApiClient.bearerHeaders(accessToken),
      body: <String, dynamic>{
        'trackId': trackId,
        'listenedSeconds': listenedSeconds,
        'source': 'discovery_radar',
      },
    );
  }

  /// Persists an explicit like toggle to MongoDB `liked_tracks`.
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
