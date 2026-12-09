import 'package:shelf/shelf.dart';

import '../shared/exceptions/api_exception.dart';
import 'authentication_middleware.dart';

/// Enforces role-based access control on routes protected by
/// [authenticationMiddleware].
Middleware authorizationMiddleware({required Set<String> allowedRoles}) {
  return (Handler innerHandler) {
    return (Request request) {
      final rawClaims = request.context[authContextKey];
      if (rawClaims is! Map<String, Object?>) {
        throw const UnauthorizedException('Authentication context is missing.');
      }

      final role = rawClaims['role'];
      if (role is! String || !allowedRoles.contains(role)) {
        throw const ForbiddenException(
          'Insufficient permissions for this resource.',
        );
      }

      return innerHandler(request);
    };
  };
}
