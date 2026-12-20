import 'package:shelf/shelf.dart';

/// Adds CORS headers to responses and short-circuits preflight `OPTIONS` requests.
Middleware corsMiddleware({List<String> allowedOrigins = const <String>['*']}) {
  final allowAll = allowedOrigins.contains('*');

  Map<String, String> buildHeaders(String? requestOrigin) {
    final headers = <String, String>{
      'access-control-allow-methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
      'access-control-allow-headers':
          'Origin, Content-Type, Accept, Authorization, X-Request-Id',
      'access-control-expose-headers': 'X-Request-Id',
    };
    if (allowAll) {
      headers['access-control-allow-origin'] = '*';
    } else if (requestOrigin != null &&
        allowedOrigins.contains(requestOrigin)) {
      headers['access-control-allow-origin'] = requestOrigin;
      headers['vary'] = 'Origin';
    }
    return headers;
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
