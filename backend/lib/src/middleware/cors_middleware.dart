import 'package:shelf/shelf.dart';

/// Adds CORS headers to responses and short-circuits preflight `OPTIONS` requests.
Middleware corsMiddleware({List<String> allowedOrigins = const <String>['*']}) {
  final allowAll = allowedOrigins.contains('*');

  Map<String, String> buildHeaders(String? requestOrigin) {
    final allowOrigin = allowAll
        ? '*'
        : (requestOrigin != null && allowedOrigins.contains(requestOrigin)
              ? requestOrigin
              : allowedOrigins.first);
    return <String, String>{
      'access-control-allow-origin': allowOrigin,
      'access-control-allow-methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
      'access-control-allow-headers':
          'Origin, Content-Type, Accept, Authorization',
    };
  }

  return (Handler innerHandler) {
    return (Request request) async {
      final headers = buildHeaders(request.headers['origin']);
      if (request.method == 'OPTIONS') {
        return Response(204, headers: headers);
      }
      final response = await innerHandler(request);
      return response.change(headers: headers);
    };
  };
}
