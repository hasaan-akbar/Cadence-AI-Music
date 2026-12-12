import 'package:shelf/shelf.dart';

import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../dto/sound_archetypes_query_dto.dart';
import '../services/sound_archetypes_service.dart';

/// HTTP controller for Sound Archetypes endpoints (`/api/v1/discovery/archetypes`).
class SoundArchetypesController {
  const SoundArchetypesController({
    required this.archetypesService,
    required this.sessionService,
  });

  final SoundArchetypesService archetypesService;
  final AuthSessionService sessionService;

  /// `GET /api/v1/discovery/archetypes?tag=<optional>&limit=<optional>`
  ///
  /// Supports guest catalog browsing and authenticated preference enrichment.
  Future<Response> getSoundArchetypes(Request request) async {
    String? userId;
    final authHeader = request.headers['authorization'];
    if (authHeader != null && authHeader.trim().isNotEmpty) {
      if (!authHeader.startsWith('Bearer ')) {
        throw const UnauthorizedException('Invalid Authorization header.');
      }
      final token = authHeader.substring('Bearer '.length).trim();
      final claims = await sessionService.verifyBearerToken(token);
      final sub = claims['sub'];
      if (sub is String && sub.isNotEmpty) {
        userId = sub;
      }
    }

    final query = SoundArchetypesQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final payload = await archetypesService.getSoundArchetypes(
      userId: userId,
      query: query,
    );
    return ApiResponse.ok(payload.toJson());
  }
}
