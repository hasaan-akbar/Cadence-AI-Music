import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// REST service for fetching Album Details and persisting album save/track
/// like/play actions against the Dart Shelf backend (SRS FR-ALB-01, FR-LIB-01).
class AlbumService {
  AlbumService({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches full album details from `GET /api/v1/albums/<albumId>`.
  Future<Map<String, dynamic>?> fetchAlbum(
    String albumId, {
    String? accessToken,
  }) async {
    final trimmed = albumId.trim();
    if (trimmed.isEmpty) return null;
    return _apiClient.get(
      ApiEndpoints.albumDetails(trimmed),
      headers: (accessToken != null && accessToken.isNotEmpty)
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
  }

  /// Idempotently saves an album via `POST /api/v1/library/albums/<albumId>`.
  Future<bool> saveAlbum({
    required String albumId,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.libraryAlbum(albumId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is Map<String, dynamic> && data['isSaved'] is bool) {
      return data['isSaved'] as bool;
    }
    return true;
  }

  /// Removes a saved album via `DELETE /api/v1/library/albums/<albumId>`.
  Future<bool> unsaveAlbum({
    required String albumId,
    required String accessToken,
  }) async {
    final response = await _apiClient.delete(
      ApiEndpoints.libraryAlbum(albumId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is Map<String, dynamic> && data['isSaved'] is bool) {
      return data['isSaved'] as bool;
    }
    return false;
  }

  /// Toggles liked status for a track via `POST /api/v1/home/tracks/<id>/like`.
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

  /// Records an explicit track play in MongoDB `listening_history`.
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
        'source': 'album_details',
      },
    );
  }
}
