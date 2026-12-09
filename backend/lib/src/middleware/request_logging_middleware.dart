import 'package:shelf/shelf.dart';

/// Logs HTTP method, path, response status, and duration without logging
/// headers, cookies, or request/response bodies containing credentials.
Middleware requestLoggingMiddleware({void Function(String message)? sink}) {
  final log = sink ?? print;

  return (Handler innerHandler) {
    return (Request request) async {
      final stopwatch = Stopwatch()..start();
      final response = await innerHandler(request);
      stopwatch.stop();
      log(
        '[${DateTime.now().toUtc().toIso8601String()}] '
        '${request.method} /${request.url.path} '
        '-> ${response.statusCode} (${stopwatch.elapsedMilliseconds}ms)',
      );
      return response;
    };
  };
}
