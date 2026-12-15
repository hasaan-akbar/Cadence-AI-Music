import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../constants/api_constants.dart';

/// Standard JSON response envelope builders for Cadence AI REST endpoints
/// (SRS §11.3 API Error Format).
abstract final class ApiResponse {
  static const Map<String, String> _jsonHeaders = <String, String>{
    'content-type': BackendApiConstants.jsonContentType,
  };

  static Response ok(Object? data, {Map<String, Object?>? meta}) {
    return _json(200, <String, Object?>{
      'success': true,
      'data': data,
      'meta': ?meta,
    });
  }

  static Response created(Object? data) {
    return _json(201, <String, Object?>{'success': true, 'data': data});
  }

  static Response accepted(Object? data) {
    return _json(202, <String, Object?>{'success': true, 'data': data});
  }

  /// Returns a machine-readable SRS §11.3 error envelope containing `code`,
  /// safe user-facing `message`, optional correlation `requestId`, and
  /// `retryable` flag.
  static Response error({
    required int statusCode,
    required String code,
    required String message,
    String? requestId,
    bool? retryable,
    Map<String, Object?>? details,
  }) {
    final isRetryable =
        retryable ??
        (statusCode == 408 || statusCode == 429 || statusCode >= 500);
    final headers = <String, String>{
      ..._jsonHeaders,
      if (requestId != null && requestId.isNotEmpty) 'x-request-id': requestId,
    };

    return Response(
      statusCode,
      body: jsonEncode(<String, Object?>{
        'success': false,
        'error': <String, Object?>{
          'code': code,
          'message': message,
          'requestId': ?requestId,
          'retryable': isRetryable,
          'details': ?details,
        },
      }),
      headers: headers,
    );
  }

  static Response _json(int statusCode, Map<String, Object?> payload) {
    return Response(
      statusCode,
      body: jsonEncode(payload),
      headers: _jsonHeaders,
    );
  }
}
