import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../services/auth_session_service.dart';

/// HTTP controller for backend session validation (`GET /api/v1/auth/session`).
class AuthSessionController {
  const AuthSessionController(this._sessionService);

  final AuthSessionService _sessionService;

  Future<Response> getCurrentSession(Request request) async {
    final rawClaims = request.context[authContextKey];
    if (rawClaims is! Map<String, Object?>) {
      throw const UnauthorizedException('Authentication context is missing.');
    }

    final sessionUser = await _sessionService.resolveActiveSession(rawClaims);
    return ApiResponse.ok(sessionUser.toJson());
  }
}
