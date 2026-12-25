import 'dart:io';

import 'package:shelf/shelf.dart';

import '../security/rate_limiter.dart';
import '../shared/responses/api_response.dart';
import 'request_logging_middleware.dart';

/// Maps a request to the rate-limit policy it counts against.
class RateLimitRule {
  const RateLimitRule({
    required this.policy,
    required this.method,
    required this.pathPrefix,
    this.exactPath = false,
  });

  final RateLimitPolicy policy;

  /// Upper-case HTTP method, or `*` for any method.
  final String method;

  /// Path without leading slash, e.g. `api/v1/auth/login`.
  final String pathPrefix;
  final bool exactPath;

  bool matches(String requestMethod, String path) {
    if (method != '*' && method != requestMethod) return false;
    return exactPath ? path == pathPrefix : path.startsWith(pathPrefix);
  }
}

/// Rate-limit policies protecting credential, token, upload, and AI endpoints.
abstract final class DefaultRateLimits {
  static const RateLimitPolicy login = RateLimitPolicy(
    'auth_login',
    10,
    Duration(minutes: 5),
  );
  static const RateLimitPolicy register = RateLimitPolicy(
    'auth_register',
    5,
    Duration(hours: 1),
  );
  static const RateLimitPolicy forgotPassword = RateLimitPolicy(
    'auth_forgot',
    5,
    Duration(minutes: 15),
  );
  static const RateLimitPolicy resetPassword = RateLimitPolicy(
    'auth_reset',
    10,
    Duration(minutes: 15),
  );
  static const RateLimitPolicy verifyEmail = RateLimitPolicy(
    'auth_verify',
    10,
    Duration(minutes: 15),
  );
  static const RateLimitPolicy refresh = RateLimitPolicy(
    'auth_refresh',
    30,
    Duration(minutes: 5),
  );
  static const RateLimitPolicy mediaUpload = RateLimitPolicy(
    'media_upload',
    20,
    Duration(hours: 1),
  );
  static const RateLimitPolicy aiGeneration = RateLimitPolicy(
    'ai_generation',
    30,
    Duration(minutes: 1),
  );
  static const RateLimitPolicy onlineMusic = RateLimitPolicy(
    'online_music',
    120,
    Duration(minutes: 1),
  );
  static const RateLimitPolicy general = RateLimitPolicy(
    'general',
    600,
    Duration(minutes: 1),
  );

  static const List<RateLimitRule> rules = <RateLimitRule>[
    RateLimitRule(
      policy: login,
      method: 'POST',
      pathPrefix: 'api/v1/auth/login',
      exactPath: true,
    ),
    RateLimitRule(
      policy: register,
      method: 'POST',
      pathPrefix: 'api/v1/auth/register',
      exactPath: true,
    ),
    RateLimitRule(
      policy: forgotPassword,
      method: 'POST',
      pathPrefix: 'api/v1/auth/forgot-password',
      exactPath: true,
    ),
    RateLimitRule(
      policy: resetPassword,
      method: 'POST',
      pathPrefix: 'api/v1/auth/reset-password',
      exactPath: true,
    ),
    RateLimitRule(
      policy: verifyEmail,
      method: 'POST',
      pathPrefix: 'api/v1/auth/verify-email',
      exactPath: true,
    ),
    RateLimitRule(
      policy: refresh,
      method: 'POST',
      pathPrefix: 'api/v1/auth/refresh',
      exactPath: true,
    ),
    RateLimitRule(
      policy: mediaUpload,
      method: 'POST',
      pathPrefix: 'api/v1/media/upload',
      exactPath: true,
    ),
    RateLimitRule(
      policy: aiGeneration,
      method: 'POST',
      pathPrefix: 'api/v1/assistant/messages',
    ),
    RateLimitRule(
      policy: aiGeneration,
      method: 'POST',
      pathPrefix: 'api/v1/studio/',
    ),
    RateLimitRule(
      policy: aiGeneration,
      method: 'POST',
      pathPrefix: 'api/v1/playlists/ai-proposals',
    ),
    RateLimitRule(
      policy: aiGeneration,
      method: 'POST',
      pathPrefix: 'api/v1/lyrics/generate',
      exactPath: true,
    ),
    RateLimitRule(
      policy: onlineMusic,
      method: 'GET',
      pathPrefix: 'api/v1/music/online',
    ),
  ];
}

/// Resolves a stable per-client key. Behind a TLS-terminating proxy, only the
/// `X-Forwarded-For` entry appended by the Nth trusted hop is honored
/// (`trustedProxyHops`), so clients cannot spoof their address to evade limits.
String resolveClientKey(Request request, {int trustedProxyHops = 0}) {
  if (trustedProxyHops > 0) {
    final forwarded = request.headers['x-forwarded-for'];
    if (forwarded != null && forwarded.trim().isNotEmpty) {
      final parts = forwarded
          .split(',')
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .toList(growable: false);
      final index = parts.length - trustedProxyHops;
      if (index >= 0 && InternetAddress.tryParse(parts[index]) != null) {
        return parts[index];
      }
    }
  }
  final info = request.context['shelf.io.connection_info'];
  if (info is HttpConnectionInfo) {
    return info.remoteAddress.address;
  }
  return 'unknown';
}

/// Throttles abusive clients (brute force, credential stuffing, upload and AI
/// abuse, denial of service) with HTTP 429 + `Retry-After`.
///
/// Must run inside `errorMiddleware`; health probes are exempt.
Middleware rateLimitMiddleware({
  required SlidingWindowRateLimiter limiter,
  List<RateLimitRule> rules = DefaultRateLimits.rules,
  int trustedProxyHops = 0,
  bool enabled = true,
}) {
  return (Handler inner) {
    return (Request request) async {
      if (!enabled) return inner(request);

      final path = request.url.path;
      final method = request.method.toUpperCase();
      final isHealth = path == 'health' || path == 'api/v1/health';
      if (method == 'OPTIONS' || isHealth) return inner(request);

      final client = resolveClientKey(request, trustedProxyHops: trustedProxyHops);

      for (final rule in rules) {
        if (!rule.matches(method, path)) continue;
        final decision = limiter.hit(client, rule.policy);
        if (!decision.allowed) return _tooMany(request, decision);
      }

      final general = limiter.hit(client, DefaultRateLimits.general);
      if (!general.allowed) return _tooMany(request, general);

      return inner(request);
    };
  };
}

Response _tooMany(Request request, RateLimitDecision decision) {
  final seconds = decision.retryAfter.inSeconds < 1
      ? 1
      : decision.retryAfter.inSeconds;
  return ApiResponse.error(
    statusCode: 429,
    code: 'rate_limited',
    message: 'Too many requests. Please wait and try again.',
    requestId: resolveOrGenerateRequestId(request),
    retryable: true,
  ).change(headers: <String, Object>{'retry-after': seconds.toString()});
}
