import 'package:shelf/shelf.dart';

/// Context key storing the per-request correlation ID propagated across
/// logging and error middleware (SRS §11.3).
const String requestIdContextKey = 'requestId';

int _requestIdSequence = 0;

final RegExp _safeRequestIdPattern = RegExp(r'^[A-Za-z0-9._-]{4,64}$');

/// Generates or validates a safe correlation identifier for request tracing.
String resolveOrGenerateRequestId(Request request) {
  final existing = request.context[requestIdContextKey];
  if (existing is String && _safeRequestIdPattern.hasMatch(existing)) {
    return existing;
  }
  final headerId = request.headers['x-request-id']?.trim();
  if (headerId != null && _safeRequestIdPattern.hasMatch(headerId)) {
    return headerId;
  }
  _requestIdSequence = (_requestIdSequence + 1) & 0xFFFF;
  final ts = DateTime.now().toUtc().millisecondsSinceEpoch.toRadixString(16);
  final seq = _requestIdSequence.toRadixString(16).padLeft(4, '0');
  return 'req_${ts}_$seq';
}

/// Logs HTTP method, path, correlation ID, response status, and duration
/// without logging headers, cookies, query tokens, or request/response bodies
/// containing credentials (SRS §16).
Middleware requestLoggingMiddleware({void Function(String message)? sink}) {
  final log = sink ?? print;

  return (Handler innerHandler) {
    return (Request request) async {
      final requestId = resolveOrGenerateRequestId(request);
      final tracedRequest = request.change(
        context: <String, Object>{requestIdContextKey: requestId},
      );
      final stopwatch = Stopwatch()..start();
      final response = await innerHandler(tracedRequest);
      stopwatch.stop();
      log(
        '[${DateTime.now().toUtc().toIso8601String()}] [$requestId] '
        '${request.method} /${request.url.path} '
        '-> ${response.statusCode} (${stopwatch.elapsedMilliseconds}ms)',
      );
      if (response.headers.containsKey('x-request-id')) {
        return response;
      }
      return response.change(
        headers: <String, Object>{'x-request-id': requestId},
      );
    };
  };
}
