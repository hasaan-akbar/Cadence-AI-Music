import 'package:shelf/shelf.dart';

import '../shared/constants/api_constants.dart';
import '../shared/exceptions/api_exception.dart';

/// Request context key storing authenticated user claims once JWT verification
/// is implemented in the Auth module.
const String authContextKey = 'cadence.auth.claims';

/// Callback signature for verifying a bearer JWT and returning its claims map.
typedef TokenVerifier = Future<Map<String, Object?>> Function(String token);

/// Extracts and verifies `Authorization: Bearer <token>` headers on protected routes.
///
/// Until JWT verification is wired in the Auth module, passing no [verifyToken]
/// callback fails closed with [NotImplementedException] rather than bypassing auth.
Middleware authenticationMiddleware({TokenVerifier? verifyToken}) {
  return (Handler innerHandler) {
    return (Request request) async {
      final authHeader =
          request.headers[BackendApiConstants.authorizationHeader];
      if (authHeader == null ||
          !authHeader.startsWith(BackendApiConstants.bearerPrefix)) {
        throw const UnauthorizedException(
          'Missing or malformed Authorization Bearer token.',
        );
      }

      final token = authHeader
          .substring(BackendApiConstants.bearerPrefix.length)
          .trim();
      if (token.isEmpty) {
        throw const UnauthorizedException('Bearer token must not be empty.');
      }

      if (verifyToken == null) {
        throw const NotImplementedException(
          'JWT authentication verification is not implemented yet.',
        );
      }

      final claims = await verifyToken(token);
      final updatedRequest = request.change(
        context: <String, Object>{authContextKey: claims},
      );
      return innerHandler(updatedRequest);
    };
  };
}
