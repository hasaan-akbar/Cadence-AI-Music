import 'dart:convert';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';

import '../security/input_guard.dart';
import '../shared/exceptions/api_exception.dart';

/// Request-size ceilings (bytes) applied before any handler runs.
class RequestSizeLimits {
  const RequestSizeLimits({
    this.defaultBytes = 1024 * 1024,
    this.authBytes = 16 * 1024,
    this.mediaUploadBytes = 70 * 1024 * 1024,
  });

  /// Generic JSON API payloads (playlists, lyrics, preferences, …).
  final int defaultBytes;

  /// Credential / token payloads under `/api/v1/auth/*`.
  final int authBytes;

  /// Base64-wrapped GridFS upload (50 MiB binary ≈ 66.7 MiB base64 + JSON).
  final int mediaUploadBytes;

  int forPath(String path) {
    if (path == 'api/v1/media/upload') return mediaUploadBytes;
    if (path.startsWith('api/v1/auth/')) return authBytes;
    return defaultBytes;
  }
}

const Set<String> _allowedMethods = <String>{
  'GET',
  'HEAD',
  'POST',
  'PUT',
  'PATCH',
  'DELETE',
  'OPTIONS',
};

const Set<String> _bodyMethods = <String>{'POST', 'PUT', 'PATCH', 'DELETE'};

/// Central request hardening applied to every API call.
///
/// - Restricts HTTP methods (405 for `TRACE`, `CONNECT`, custom verbs).
/// - Rejects hostile path/query syntax (operator injection, traversal).
/// - Enforces per-route body size limits while reading (413).
/// - Requires `Content-Type: application/json` when a body is present (415).
/// - Validates UTF-8 + JSON syntax (400) and rejects MongoDB operator keys
///   (`$where`, `$ne`, `$gt`, `$regex`, …), NUL bytes, and deep nesting.
/// - Re-injects the exact original bytes so signed payloads (payment webhook
///   HMAC) are verified against unmodified content.
///
/// Must run *inside* `errorMiddleware` so [ApiException]s become JSON errors.
Middleware requestGuardMiddleware({
  RequestSizeLimits limits = const RequestSizeLimits(),
  bool requireContentTypeHeader = false,
}) {
  return (Handler inner) {
    return (Request request) async {
      final method = request.method.toUpperCase();
      if (!_allowedMethods.contains(method)) {
        throw const MethodNotAllowedException();
      }

      InputGuard.assertSafePath(request.url.pathSegments);
      InputGuard.assertSafeQuery(request.url);

      if (!_bodyMethods.contains(method)) {
        return inner(request);
      }

      final limit = limits.forPath(request.url.path);
      final declared = request.contentLength;
      if (declared != null && declared > limit) {
        throw const PayloadTooLargeException();
      }

      final bytes = await _readBounded(request.read(), limit);
      if (bytes.isEmpty) {
        return inner(request.change(body: bytes));
      }

      final mime = request.mimeType;
      if (mime != null
          ? mime != 'application/json'
          : requireContentTypeHeader) {
        throw const UnsupportedMediaTypeException();
      }

      final String text;
      try {
        text = utf8.decode(bytes);
      } on FormatException {
        throw const BadRequestException(
          'Request body must be valid UTF-8 JSON.',
          code: 'invalid_encoding',
        );
      }

      final Object? decoded;
      try {
        decoded = jsonDecode(text);
      } on FormatException {
        throw const BadRequestException('Request body must be valid JSON.');
      }
      InputGuard.assertSafeJson(decoded);

      return inner(request.change(body: bytes));
    };
  };
}

Future<Uint8List> _readBounded(Stream<List<int>> stream, int limit) async {
  final builder = BytesBuilder(copy: false);
  var total = 0;
  await for (final chunk in stream) {
    total += chunk.length;
    if (total > limit) {
      throw const PayloadTooLargeException();
    }
    builder.add(chunk);
  }
  return builder.takeBytes();
}
