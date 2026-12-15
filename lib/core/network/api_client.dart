import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../constants/api_constants.dart';
import 'network_exceptions.dart';

/// Lightweight HTTP client for communicating with the Cadence AI Dart backend
/// and external AI REST services.
class ApiClient {
  ApiClient({String? baseUrl, HttpClient? httpClient})
    : _baseUrl = baseUrl ?? ApiConstants.baseUrl,
      _httpClient = httpClient ?? HttpClient();

  final String _baseUrl;
  final HttpClient _httpClient;

  /// Builds standard Bearer authentication headers for protected REST requests.
  static Map<String, String> bearerHeaders(String accessToken) {
    return <String, String>{
      ApiConstants.authorizationHeader: 'Bearer $accessToken',
    };
  }

  Uri buildUri(String endpoint, [Map<String, String>? queryParameters]) {
    final base = Uri.parse('$_baseUrl$endpoint');
    return base.replace(queryParameters: queryParameters);
  }

  Future<Map<String, dynamic>> get(
    String endpoint, {
    Map<String, String>? queryParameters,
    Map<String, String>? headers,
  }) {
    return _send(
      method: 'GET',
      uri: buildUri(endpoint, queryParameters),
      headers: headers,
    );
  }

  Future<Map<String, dynamic>> post(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) {
    return _send(
      method: 'POST',
      uri: buildUri(endpoint),
      body: body,
      headers: headers,
    );
  }

  Future<Map<String, dynamic>> put(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) {
    return _send(
      method: 'PUT',
      uri: buildUri(endpoint),
      body: body,
      headers: headers,
    );
  }

  Future<Map<String, dynamic>> patch(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) {
    return _send(
      method: 'PATCH',
      uri: buildUri(endpoint),
      body: body,
      headers: headers,
    );
  }

  Future<Map<String, dynamic>> delete(
    String endpoint, {
    Map<String, String>? queryParameters,
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) {
    return _send(
      method: 'DELETE',
      uri: buildUri(endpoint, queryParameters),
      body: body,
      headers: headers,
    );
  }

  Future<Map<String, dynamic>> _send({
    required String method,
    required Uri uri,
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) async {
    try {
      final request = await _httpClient
          .openUrl(method, uri)
          .timeout(ApiConstants.connectTimeout);
      request.headers.set(
        ApiConstants.acceptHeader,
        ApiConstants.contentTypeJson,
      );
      if (body != null) {
        request.headers.set(
          HttpHeaders.contentTypeHeader,
          ApiConstants.contentTypeJson,
        );
      }
      headers?.forEach(request.headers.set);
      if (body != null) {
        request.write(jsonEncode(body));
      }
      final response = await request.close().timeout(
        ApiConstants.receiveTimeout,
      );
      return await _decodeResponse(response);
    } on TimeoutException {
      throw const TimeoutNetworkException();
    } on SocketException catch (e) {
      throw NetworkException('Network connection error', cause: e);
    }
  }

  Future<Map<String, dynamic>> _decodeResponse(
    HttpClientResponse response,
  ) async {
    final raw = await response.transform(utf8.decoder).join();
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (raw.isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      return <String, dynamic>{'data': decoded};
    }

    String? apiErrorMessage;
    String? apiErrorCode;
    String? apiRequestId = response.headers.value('x-request-id');
    bool? apiRetryable;
    if (raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final errorObj = decoded['error'];
          if (errorObj is Map<String, dynamic>) {
            apiErrorMessage = errorObj['message'] as String?;
            apiErrorCode = errorObj['code'] as String?;
            final bodyReqId = errorObj['requestId'] as String?;
            if (bodyReqId != null && bodyReqId.trim().isNotEmpty) {
              apiRequestId = bodyReqId.trim();
            }
            if (errorObj['retryable'] is bool) {
              apiRetryable = errorObj['retryable'] as bool;
            }
          }
        }
      } on FormatException {
        // Ignore non-JSON error bodies and fall back to status message.
      }
    }

    if (response.statusCode == HttpStatus.unauthorized) {
      throw UnauthorizedNetworkException(
        apiErrorMessage ?? 'Unauthorized request.',
        apiRequestId,
      );
    }
    throw NetworkException(
      apiErrorMessage ?? 'Request failed with status ${response.statusCode}',
      code: apiErrorCode,
      statusCode: response.statusCode,
      requestId: apiRequestId,
      retryable:
          apiRetryable ??
          (response.statusCode == 408 ||
              response.statusCode == 429 ||
              response.statusCode >= 500),
    );
  }
}
