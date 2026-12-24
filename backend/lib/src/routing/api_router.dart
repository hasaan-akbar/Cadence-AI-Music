import 'package:shelf/shelf.dart';

import '../config/app_config.dart';
import '../middleware/cors_middleware.dart';
import '../middleware/error_middleware.dart';
import '../middleware/rate_limit_middleware.dart';
import '../middleware/request_guard_middleware.dart';
import '../middleware/request_logging_middleware.dart';
import '../middleware/security_headers_middleware.dart';
import '../security/rate_limiter.dart';
import 'route_registry.dart';

/// Composes the Shelf middleware pipeline and mounted REST API routes.
///
/// Pipeline order (outermost → innermost):
/// logging → security headers/HTTPS → CORS → error envelope →
/// rate limiting → request guard (method/size/type/JSON/operator checks) →
/// routes (authentication + ownership enforced per route/service).
class ApiRouter {
  const ApiRouter({
    required this.config,
    required this.routeRegistry,
    this.logSink,
    this.rateLimiter,
  });

  final AppConfig config;
  final RouteRegistry routeRegistry;
  final void Function(String message)? logSink;

  /// Optional limiter override (tests inject a fake clock); defaults to a fresh
  /// in-memory limiter per handler.
  final SlidingWindowRateLimiter? rateLimiter;

  Handler buildHandler() {
    final router = routeRegistry.buildRouter();
    final limiter = rateLimiter ?? SlidingWindowRateLimiter();
    return const Pipeline()
        .addMiddleware(
          requestLoggingMiddleware(
            sink: logSink,
            structuredJson: config.isProduction,
          ),
        )
        .addMiddleware(
          securityHeadersMiddleware(
            isProduction: config.isProduction,
            enforceHttps: config.security.enforceHttps,
          ),
        )
        .addMiddleware(
          corsMiddleware(allowedOrigins: config.security.corsAllowedOrigins),
        )
        .addMiddleware(
          errorMiddleware(includeErrorDetails: false, logSink: logSink),
        )
        .addMiddleware(
          rateLimitMiddleware(
            limiter: limiter,
            trustedProxyHops: config.security.trustedProxyHops,
            enabled: config.security.rateLimitingEnabled,
          ),
        )
        .addMiddleware(
          requestGuardMiddleware(requireContentTypeHeader: config.isProduction),
        )
        .addHandler(router.call);
  }
}
