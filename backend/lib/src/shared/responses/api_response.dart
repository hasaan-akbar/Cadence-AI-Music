import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../constants/api_constants.dart';

/// Standard JSON response envelope builders for Cadence AI REST endpoints.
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

  static Response error({
    required int statusCode,
    required String code,
    required String message,
    Map<String, Object?>? details,
  }) {
    return _json(statusCode, <String, Object?>{
      'success': false,
      'error': <String, Object?>{
        'code': code,
        'message': message,
        'details': ?details,
      },
    });
  }

  static Response _json(int statusCode, Map<String, Object?> payload) {
    return Response(
      statusCode,
      body: jsonEncode(payload),
      headers: _jsonHeaders,
    );
  }
}
