import 'package:shelf/shelf.dart';

import '../shared/exceptions/api_exception.dart';
import '../shared/responses/api_response.dart';

/// Global error-handling middleware translating [ApiException] and uncaught
/// errors into consistent JSON API error envelopes.
Middleware errorMiddleware({bool includeErrorDetails = false}) {
  return (Handler innerHandler) {
    return (Request request) async {
      try {
        return await innerHandler(request);
      } on ApiException catch (e) {
        return ApiResponse.error(
          statusCode: e.statusCode,
          code: e.code,
          message: e.message,
          details: e.details,
        );
      } on HijackException {
        rethrow;
      } catch (e) {
        return ApiResponse.error(
          statusCode: 500,
          code: 'internal_server_error',
          message: includeErrorDetails
              ? e.toString()
              : 'An unexpected server error occurred.',
        );
      }
    };
  };
}
