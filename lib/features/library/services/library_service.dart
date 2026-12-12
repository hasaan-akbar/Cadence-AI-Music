import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// REST service communicating with the authenticated Dart Shelf personal
/// library endpoints (`/api/v1/library/*`, `/api/v1/home/*`).
class LibraryService {
  LibraryService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches the authenticated user's personal library from `GET /api/v1/library`.
  Future<Map<String, dynamic>> fetchLibrary({
    required String accessToken,
    String tab = 'all',
    String sort = 'recent',
    String? query,
    int limit = 50,
  }) {
    final params = <String, String>{
      'tab': tab,
      'sort': sort,
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      'limit': '$limit',
    };
    return _apiClient.get(
      ApiEndpoints.library,
      queryParameters: params,
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Backward-compatible wrapper returning unified saved item maps for
  /// authenticated sessions.
  Future<List<Map<String, dynamic>>> fetchSavedItems(
    String accessToken, {
    String tab = 'all',
    String sort = 'recent',
  }) async {
    final response = await fetchLibrary(
      accessToken: accessToken,
      tab: tab,
      sort: sort,
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final raw = data['items'] as Iterable? ?? const <dynamic>[];
    return raw.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  /// Fetches the authenticated user's liked songs from
  /// `GET /api/v1/library/liked` (SRS Screen 21, FR-LIB-01, FR-LIB-02).
  Future<Map<String, dynamic>> fetchLikedSongs({
    required String accessToken,
    String sort = 'recent',
    String filter = 'all',
    String? genre,
    String? query,
    int limit = 100,
  }) {
    final params = <String, String>{
      'sort': sort,
      'filter': filter,
      if (genre != null && genre.trim().isNotEmpty) 'genre': genre.trim(),
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      'limit': '$limit',
    };
    return _apiClient.get(
      ApiEndpoints.libraryLiked,
      queryParameters: params,
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Adds a catalog track to the user's liked songs via
  /// `POST /api/v1/library/liked/<trackId>`.
  Future<bool> likeTrack({
    required String trackId,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.libraryLikedTrack(trackId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is Map<String, dynamic> && data['isLiked'] is bool) {
      return data['isLiked'] as bool;
    }
    return true;
  }

  /// Removes a track from the user's liked songs via
  /// `DELETE /api/v1/library/liked/<trackId>`.
  Future<bool> unlikeTrack({
    required String trackId,
    required String accessToken,
  }) async {
    final response = await _apiClient.delete(
      ApiEndpoints.libraryLikedTrack(trackId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is Map<String, dynamic> && data['isLiked'] is bool) {
      return data['isLiked'] as bool;
    }
    return false;
  }

  /// Searches the live catalog for playable tracks to add to Liked Songs via
  /// `GET /api/v1/search?type=track`.
  Future<List<Map<String, dynamic>>> searchCatalogTracks({
    required String query,
    String? accessToken,
    int limit = 15,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const <Map<String, dynamic>>[];
    final response = await _apiClient.get(
      ApiEndpoints.search,
      queryParameters: <String, String>{
        'q': trimmed,
        'type': 'track',
        'limit': '$limit',
      },
      headers: (accessToken != null && accessToken.isNotEmpty)
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final raw = data['results'] as Iterable? ?? const <dynamic>[];
    return raw.whereType<Map<String, dynamic>>().toList(growable: false);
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

  /// Fetches the authenticated user's saved albums from
  /// `GET /api/v1/library/albums` (SRS FR-LIB-01, FR-ALB-01).
  Future<Map<String, dynamic>> fetchSavedAlbums({
    required String accessToken,
    String sort = 'recent',
    String? genre,
    String? query,
    int limit = 100,
  }) {
    final params = <String, String>{
      'sort': sort,
      if (genre != null && genre.trim().isNotEmpty) 'genre': genre.trim(),
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      'limit': '$limit',
    };
    return _apiClient.get(
      ApiEndpoints.libraryAlbums,
      queryParameters: params,
      headers: ApiClient.bearerHeaders(accessToken),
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

  /// Searches the live catalog for albums to save via
  /// `GET /api/v1/search?type=album`.
  Future<List<Map<String, dynamic>>> searchCatalogAlbums({
    required String query,
    String? accessToken,
    int limit = 15,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const <Map<String, dynamic>>[];
    final response = await _apiClient.get(
      ApiEndpoints.search,
      queryParameters: <String, String>{
        'q': trimmed,
        'type': 'album',
        'limit': '$limit',
      },
      headers: (accessToken != null && accessToken.isNotEmpty)
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final raw = data['results'] as Iterable? ?? const <dynamic>[];
    return raw.whereType<Map<String, dynamic>>().toList(growable: false);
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

  /// Toggles followed artist state via `POST /api/v1/library/artists/<id>/follow`.
  Future<bool> toggleFollowedArtist({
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
        'source': 'library',
      },
    );
  }
}
