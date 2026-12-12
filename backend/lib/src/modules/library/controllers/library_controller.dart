import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/library_query_dto.dart';
import '../services/library_service.dart';

/// HTTP controller for strictly user-owned personal library endpoints
/// (`/api/v1/library/*`, SRS FR-LIB-01..04, BR-001, BR-002).
class LibraryController {
  const LibraryController(this._service);

  final LibraryService _service;

  /// `GET /api/v1/library?tab=<optional>&sort=<optional>&q=<optional>&limit=<optional>`
  Future<Response> getMyLibrary(Request request) async {
    final userId = _requireUserId(request);
    final query = LibraryQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final payload = await _service.getUserLibrary(userId: userId, query: query);
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/library/liked?sort=<optional>&filter=<optional>&genre=<optional>&q=<optional>&limit=<optional>`
  Future<Response> getLikedSongs(Request request) async {
    final userId = _requireUserId(request);
    final query = LikedSongsQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final payload = await _service.getLikedSongs(userId: userId, query: query);
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/library/liked/<trackId>`
  Future<Response> likeTrack(Request request, String trackId) async {
    final userId = _requireUserId(request);
    final result = await _service.likeTrack(userId: userId, trackId: trackId);
    final added = result['added'] == true;
    return added ? ApiResponse.created(result) : ApiResponse.ok(result);
  }

  /// `DELETE /api/v1/library/liked/<trackId>`
  Future<Response> unlikeTrack(Request request, String trackId) async {
    final userId = _requireUserId(request);
    final result = await _service.unlikeTrack(userId: userId, trackId: trackId);
    return ApiResponse.ok(result);
  }

  /// `GET /api/v1/library/albums?sort=<optional>&genre=<optional>&q=<optional>&limit=<optional>`
  Future<Response> getSavedAlbums(Request request) async {
    final userId = _requireUserId(request);
    final query = SavedAlbumsQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final payload = await _service.getSavedAlbums(userId: userId, query: query);
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/library/albums/<albumId>`
  Future<Response> saveAlbum(Request request, String albumId) async {
    final userId = _requireUserId(request);
    final result = await _service.saveAlbum(userId: userId, albumId: albumId);
    final added = result['added'] == true;
    return added ? ApiResponse.created(result) : ApiResponse.ok(result);
  }

  /// `DELETE /api/v1/library/albums/<albumId>`
  Future<Response> unsaveAlbum(Request request, String albumId) async {
    final userId = _requireUserId(request);
    final result = await _service.unsaveAlbum(userId: userId, albumId: albumId);
    return ApiResponse.ok(result);
  }

  /// `POST /api/v1/library/albums/<albumId>/save`
  Future<Response> toggleSavedAlbum(Request request, String albumId) async {
    final userId = _requireUserId(request);
    final isSaved = await _service.toggleSavedAlbum(
      userId: userId,
      albumId: albumId,
    );
    return ApiResponse.ok(<String, Object?>{
      'albumId': albumId,
      'isSaved': isSaved,
    });
  }

  /// `POST /api/v1/library/artists/<artistId>/follow`
  Future<Response> toggleFollowedArtist(
    Request request,
    String artistId,
  ) async {
    final userId = _requireUserId(request);
    final isFollowed = await _service.toggleFollowedArtist(
      userId: userId,
      artistId: artistId,
    );
    return ApiResponse.ok(<String, Object?>{
      'artistId': artistId,
      'isFollowed': isFollowed,
    });
  }

  static String _requireUserId(Request request) {
    final claims = request.context[authContextKey];
    if (claims is! Map<String, Object?>) {
      throw const UnauthorizedException('Authentication context is missing.');
    }
    final userId = claims['sub'];
    if (userId is! String || userId.isEmpty) {
      throw const UnauthorizedException('Authenticated user ID is missing.');
    }
    return userId;
  }
}
