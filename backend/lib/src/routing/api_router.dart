import 'package:shelf/shelf.dart';

import '../config/app_config.dart';
import '../middleware/cors_middleware.dart';
import '../middleware/error_middleware.dart';
import '../middleware/request_logging_middleware.dart';
import 'route_registry.dart';

/// Composes the Shelf middleware pipeline and mounted REST API routes.
class ApiRouter {
  const ApiRouter({
    required this.config,
    required this.routeRegistry,
    this.logSink,
  });

  final AppConfig config;
  final RouteRegistry routeRegistry;
  final void Function(String message)? logSink;

  Handler buildHandler() {
    final router = routeRegistry.buildRouter();
    return const Pipeline()
        .addMiddleware(requestLoggingMiddleware(sink: logSink))
        .addMiddleware(
          corsMiddleware(allowedOrigins: config.security.corsAllowedOrigins),
        )
        .addMiddleware(
          errorMiddleware(
            includeErrorDetails: config.environment != 'production',
          ),
        )
        .addHandler(router.call);
  }
}
