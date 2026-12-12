import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// REST service communicating with Dart Shelf artist profile and library
/// endpoints (SRS FR-ART-01, FR-LIB-04).
class ArtistService {
  ArtistService({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches full artist profile data from `GET /api/v1/artists/<artistId>`.
  Future<Map<String, dynamic>?> fetchArtist(
    String artistId, {
    String? accessToken,
  }) async {
    final trimmed = artistId.trim();
    if (trimmed.isEmpty) return null;
    return _apiClient.get(
      ApiEndpoints.artistProfile(trimmed),
      headers: (accessToken != null && accessToken.isNotEmpty)
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
  }

  /// Fetches paginated, filterable artist discography from
  /// `GET /api/v1/artists/<artistId>/discography`.
  Future<Map<String, dynamic>?> fetchArtistDiscography(
    String artistId, {
    String? accessToken,
    String type = 'all',
    String sort = 'latest',
    String? query,
    int page = 1,
    int limit = 20,
  }) async {
    final trimmed = artistId.trim();
    if (trimmed.isEmpty) return null;
    final params = <String, String>{
      'type': type,
      'sort': sort,
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      'page': '$page',
      'limit': '$limit',
    };
    return _apiClient.get(
      ApiEndpoints.artistDiscography(trimmed),
      queryParameters: params,
      headers: (accessToken != null && accessToken.isNotEmpty)
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
  }

  /// Toggles saved album state via `POST /api/v1/library/albums/<id>/save`.
  Future<bool> toggleSavedAlbum({
    required String albumId,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.libraryAlbumSave(albumId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is Map<String, dynamic> && data['isSaved'] is bool) {
      return data['isSaved'] as bool;
    }
    return false;
  }

  /// Toggles followed-artist state via `POST /api/v1/library/artists/<id>/follow`.
  Future<bool> toggleFollowArtist({
    required String artistId,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.libraryArtistFollow(artistId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is Map<String, dynamic> && data['isFollowed'] is bool) {
      return data['isFollowed'] as bool;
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
        'source': 'artist_profile',
      },
    );
  }
}
