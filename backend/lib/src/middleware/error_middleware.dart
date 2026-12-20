import 'package:shelf/shelf.dart';

import '../shared/exceptions/api_exception.dart';
import '../shared/responses/api_response.dart';
import 'request_logging_middleware.dart';

/// Patterns identifying internal infrastructure details, database drivers,
/// credentials, or stack frames that must never be returned to clients
/// (SRS §11.3, NFR-SEC-04).
final RegExp _internalLeakPattern = RegExp(
  r'(mongodb(?:\+srv)?://|mongodarterror|mongoexception|stack\s*trace|#0\s+|'
  r'bearer\s+[A-Za-z0-9\-._~+/]+=*|eyJ[A-Za-z0-9_-]{8,}\.|'
  r'jwt_secret|password\s*[:=]|api[_-]?key\s*[:=]|'
  r'[A-Za-z]:\\|/(?:Users|home|var|etc|opt)/|package:cadence_ai_backend/)',
  caseSensitive: false,
);

/// Sanitizes an error message before returning it in a client-facing API
/// response so internal stack traces, secrets, or MongoDB internals never leak.
String sanitizeClientErrorMessage(
  String rawMessage, {
  String fallback = 'An unexpected server error occurred. Please try again.',
}) {
  final trimmed = rawMessage.trim();
  if (trimmed.isEmpty || _internalLeakPattern.hasMatch(trimmed)) {
    return fallback;
  }
  return trimmed;
}

/// Global error-handling middleware translating [ApiException] and uncaught
/// errors into SRS §11.3 JSON API error envelopes (`code`, safe `message`,
/// `requestId`, `retryable`).
///
/// Strictly suppresses stack traces, secrets, and database internals from
/// client responses regardless of environment.
Middleware errorMiddleware({
  bool includeErrorDetails = false,
  void Function(String message)? logSink,
}) {
  return (Handler innerHandler) {
    return (Request request) async {
      final requestId = resolveOrGenerateRequestId(request);
      try {
        return await innerHandler(request);
      } on ApiException catch (e) {
        final safeMessage = sanitizeClientErrorMessage(
          e.message,
          fallback: e.statusCode >= 500
              ? 'The service encountered an unexpected error. Please try again.'
              : 'The request could not be completed.',
        );
        return ApiResponse.error(
          statusCode: e.statusCode,
          code: e.code,
          message: safeMessage,
          requestId: requestId,
          details: e.details,
        );
      } on HijackException {
        rethrow;
      } on StateError catch (error) {
        if (error.message.contains('MongoConnection is not open')) {
          if (logSink != null) {
            logSink(
              '[${DateTime.now().toUtc().toIso8601String()}] [$requestId] '
              'ERROR /${request.url.path} -> DatabaseUnavailable',
            );
          }
          return ApiResponse.error(
            statusCode: 503,
            code: 'database_unavailable',
            message:
                'Database service is temporarily unavailable. Please try again in a moment.',
            requestId: requestId,
            retryable: true,
          );
        }
        if (logSink != null) {
          logSink(
            '[${DateTime.now().toUtc().toIso8601String()}] [$requestId] '
            'ERROR /${request.url.path} -> ${error.runtimeType}',
          );
        }
        return ApiResponse.error(
          statusCode: 500,
          code: 'internal_server_error',
          message: 'An unexpected server error occurred. Please try again.',
          requestId: requestId,
          retryable: true,
        );
      } catch (error) {
        // Log only correlation ID, path, and exception runtimeType (never raw
        // secrets, database URIs, or user payload contents).
        if (logSink != null) {
          logSink(
            '[${DateTime.now().toUtc().toIso8601String()}] [$requestId] '
            'ERROR /${request.url.path} -> ${error.runtimeType}',
          );
        }
        return ApiResponse.error(
          statusCode: 500,
          code: 'internal_server_error',
          message: 'An unexpected server error occurred. Please try again.',
          requestId: requestId,
          retryable: true,
        );
      }
    };
  };
}
