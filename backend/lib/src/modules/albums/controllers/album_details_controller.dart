import 'package:shelf/shelf.dart';

import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../services/album_details_service.dart';

/// HTTP controller for public/authenticated Album Details endpoints
/// (`/api/v1/albums/*`, SRS FR-ALB-01).
class AlbumDetailsController {
  const AlbumDetailsController({
    required this.service,
    required this.sessionService,
  });

  final AlbumDetailsService service;
  final AuthSessionService sessionService;

  /// `GET /api/v1/albums/<albumId>` (optional Bearer JWT).
  ///
  /// Public catalog browsing works for guests; when an Authorization header is
  /// provided it is strictly verified so expired/invalid tokens return HTTP 401.
  Future<Response> getAlbumDetails(Request request, String albumId) async {
    final userId = await _resolveOptionalUserId(request);
    final payload = await service.getAlbumDetails(
      albumId: albumId,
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
