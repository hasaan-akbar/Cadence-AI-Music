import 'package:shelf/shelf.dart';

import '../shared/responses/api_response.dart';
import 'request_logging_middleware.dart';

/// Adds production HTTP security headers and optionally enforces HTTPS for
/// requests routed through TLS-terminating reverse proxies (Render, Railway,
/// Fly.io, Cloud Run, Nginx).
Middleware securityHeadersMiddleware({
  required bool isProduction,
  required bool enforceHttps,
}) {
  return (Handler innerHandler) {
    return (Request request) async {
      final path = request.url.path;
      final isHealthPath =
          path == 'health' ||
          path == 'ready' ||
          path == 'api/v1/health' ||
          path == 'api/v1/ready';

      if (enforceHttps && !isHealthPath) {
        final forwardedProto = request.headers['x-forwarded-proto']
            ?.split(',')
            .first
            .trim()
            .toLowerCase();
        if (forwardedProto == 'http') {
          final requestId = resolveOrGenerateRequestId(request);
          return ApiResponse.error(
            statusCode: 426,
            code: 'https_required',
            message: 'HTTPS is required to access the Cadence AI API.',
            requestId: requestId,
            retryable: false,
          );
        }
      }

      final response = await innerHandler(request);
      final headers = <String, Object>{
        'x-content-type-options': 'nosniff',
        'x-frame-options': 'DENY',
        'referrer-policy': 'no-referrer',
        'x-dns-prefetch-control': 'off',
        'permissions-policy': 'geolocation=(), microphone=(), camera=()',
      };

      if (isProduction) {
        headers['strict-transport-security'] =
            'max-age=31536000; includeSubDomains';
      }

      if (path.startsWith('api/v1/auth')) {
        headers['cache-control'] = 'no-store, no-cache, must-revalidate';
        headers['pragma'] = 'no-cache';
      }

      return response.change(headers: headers);
    };
  };
}
