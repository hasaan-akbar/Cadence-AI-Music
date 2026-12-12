import 'package:shelf/shelf.dart';

import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../dto/artist_discography_query_dto.dart';
import '../services/artist_profile_service.dart';

/// HTTP controller for public/authenticated Artist Profile endpoints
/// (`/api/v1/artists/*`, SRS FR-ART-01, FR-LIB-04).
class ArtistProfileController {
  const ArtistProfileController({
    required this.service,
    required this.sessionService,
  });

  final ArtistProfileService service;
  final AuthSessionService sessionService;

  /// `GET /api/v1/artists/<artistId>` (optional Bearer JWT).
  ///
  /// Public catalog browsing works for guests; when an Authorization header is
  /// provided it is strictly verified so expired/invalid tokens return HTTP 401.
  Future<Response> getArtistProfile(Request request, String artistId) async {
    final userId = await _resolveOptionalUserId(request);
    final payload = await service.getArtistProfile(
      artistId: artistId,
      userId: userId,
    );
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/artists/<artistId>/discography?type=<optional>&sort=<optional>&q=<optional>&page=<optional>&limit=<optional>`
  Future<Response> getArtistDiscography(
    Request request,
    String artistId,
  ) async {
    final userId = await _resolveOptionalUserId(request);
    final query = ArtistDiscographyQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final payload = await service.getArtistDiscography(
      artistId: artistId,
      query: query,
      userId: userId,
    );
    return ApiResponse.ok(payload);
  }

  Future<String?> _resolveOptionalUserId(Request request) async {
    final header = request.headers['authorization'];
    if (header == null || header.trim().isEmpty) return null;
    if (!header.startsWith('Bearer ')) {
      throw const UnauthorizedException('Invalid Authorization header format.');
    }
    final token = header.substring('Bearer '.length).trim();
    if (token.isEmpty) {
      throw const UnauthorizedException('Bearer token is empty.');
    }
    final claims = await sessionService.verifyBearerToken(token);
    final userId = claims['sub'];
    if (userId is! String || userId.isEmpty) {
      throw const UnauthorizedException('Authenticated user ID is missing.');
    }
    return userId;
  }
}
