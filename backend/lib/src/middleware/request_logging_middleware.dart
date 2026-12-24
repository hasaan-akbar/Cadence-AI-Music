import 'package:shelf/shelf.dart';

import '../logging/structured_logger.dart';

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
///
/// When [structuredJson] is `true` (enabled in production), emits single-line
/// JSON log records classifying auth failures (`401`/`403`) and `5xx` errors.
Middleware requestLoggingMiddleware({
  void Function(String message)? sink,
  bool structuredJson = false,
}) {
  final log = sink ?? print;
  final logger = StructuredLogger(sink: log);

  return (Handler innerHandler) {
    return (Request request) async {
      final requestId = resolveOrGenerateRequestId(request);
      final tracedRequest = request.change(
        context: <String, Object>{requestIdContextKey: requestId},
      );
      final stopwatch = Stopwatch()..start();
      final response = await innerHandler(tracedRequest);
      stopwatch.stop();
      final statusCode = response.statusCode;
      final latencyMs = stopwatch.elapsedMilliseconds;
      if (structuredJson) {
        final fields = <String, Object?>{
          'method': request.method,
          'path': '/${request.url.path}',
          'statusCode': statusCode,
          'latencyMs': latencyMs,
        };
        if (statusCode >= 500) {
          logger.error(
            'http_server_error',
            requestId: requestId,
            fields: fields,
          );
        } else if (statusCode == 401 || statusCode == 403) {
          logger.warn(
            'http_auth_failure',
            requestId: requestId,
            fields: fields,
          );
        } else if (statusCode >= 400) {
          logger.warn(
            'http_client_error',
            requestId: requestId,
            fields: fields,
          );
        } else {
          logger.info('http_request', requestId: requestId, fields: fields);
        }
      } else {
        log(
          '[${DateTime.now().toUtc().toIso8601String()}] [$requestId] '
          '${request.method} /${request.url.path} '
          '-> $statusCode (${latencyMs}ms)',
        );
      }
      if (response.headers.containsKey('x-request-id')) {
        return response;
      }
      return response.change(
        headers: <String, Object>{'x-request-id': requestId},
      );
    };
  };
}
