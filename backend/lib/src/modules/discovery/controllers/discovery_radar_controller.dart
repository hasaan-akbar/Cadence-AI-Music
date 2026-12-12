import 'package:shelf/shelf.dart';

import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../dto/discovery_radar_query_dto.dart';
import '../services/discovery_radar_service.dart';

/// HTTP controller for Sonic Discovery Radar endpoints (`/api/v1/discovery/radar`).
class DiscoveryRadarController {
  const DiscoveryRadarController({
    required this.radarService,
    required this.sessionService,
  });

  final DiscoveryRadarService radarService;
  final AuthSessionService sessionService;

  /// `GET /api/v1/discovery/radar?mode=<optional>&cluster=<optional>&minBpm=<optional>&maxBpm=<optional>&limit=<optional>`
  ///
  /// Supports both authenticated listeners (personalized via Bearer JWT) and
  /// unauthenticated guests (public catalog discovery).
  Future<Response> getDiscoveryRadar(Request request) async {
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

    final query = DiscoveryRadarQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final payload = await radarService.getDiscoveryRadar(
      userId: userId,
      query: query,
    );
    return ApiResponse.ok(payload.toJson());
  }
}
