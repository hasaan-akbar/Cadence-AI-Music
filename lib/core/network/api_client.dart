import 'dart:convert';
import 'dart:io';

import '../constants/api_constants.dart';
import 'network_exceptions.dart';

/// Lightweight HTTP client for communicating with the external Python AI service.
class ApiClient {
  ApiClient({String? baseUrl, HttpClient? httpClient})
    : _baseUrl = baseUrl ?? ApiConstants.baseUrl,
      _httpClient = httpClient ?? HttpClient();

  final String _baseUrl;
  final HttpClient _httpClient;

  Uri buildUri(String endpoint, [Map<String, String>? queryParameters]) {
    final base = Uri.parse('$_baseUrl$endpoint');
    return base.replace(queryParameters: queryParameters);
  }

  Future<Map<String, dynamic>> get(
    String endpoint, {
    Map<String, String>? queryParameters,
    Map<String, String>? headers,
  }) async {
    final uri = buildUri(endpoint, queryParameters);
    try {
      final request = await _httpClient
          .getUrl(uri)
          .timeout(ApiConstants.connectTimeout);
      headers?.forEach(request.headers.set);
      final response = await request.close().timeout(
        ApiConstants.receiveTimeout,
      );
      return await _decodeResponse(response);
    } on SocketException catch (e) {
      throw NetworkException('Network connection error', cause: e);
    }
  }

  Future<Map<String, dynamic>> post(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) async {
    final uri = buildUri(endpoint);
    try {
      final request = await _httpClient
          .postUrl(uri)
          .timeout(ApiConstants.connectTimeout);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        ApiConstants.contentTypeJson,
      );
      headers?.forEach(request.headers.set);
      if (body != null) {
        request.write(jsonEncode(body));
      }
      final response = await request.close().timeout(
        ApiConstants.receiveTimeout,
      );
      return await _decodeResponse(response);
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
    throw NetworkException(
      'Request failed with status ${response.statusCode}',
      statusCode: response.statusCode,
    );
  }
}
