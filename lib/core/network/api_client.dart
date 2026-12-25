import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;

import '../config/app_environment.dart';
import '../constants/api_constants.dart';
import '../utils/logger.dart';
import 'network_exceptions.dart';

/// Lightweight HTTP client for communicating with the Cadence AI Dart backend
/// and external AI REST services.
///
/// Never automatically retries mutation requests (`POST`, `PUT`, `PATCH`,
/// `DELETE`) so authentication operations such as registration cannot create
/// duplicate accounts on flaky networks.
class ApiClient {
  ApiClient({
    String? baseUrl,
    HttpClient? httpClient,
    AppEnvironment? environment,
    Duration? connectTimeout,
    Duration? receiveTimeout,
  }) : _environment = environment ?? ApiConstants.environment,
       _baseUrl = AppEnvironmentConfig.normalizeBaseUrl(
         baseUrl ?? ApiConstants.baseUrl,
       ),
       _connectTimeout = connectTimeout ?? ApiConstants.connectTimeout,
       _receiveTimeout = receiveTimeout ?? ApiConstants.receiveTimeout,
       _ownsHttpClient = httpClient == null && _isTestRuntime,
       _httpClient =
           httpClient ??
           (_isTestRuntime
               ? (HttpClient()
                 ..connectionTimeout =
                     connectTimeout ?? ApiConstants.connectTimeout)
               : _acquireSharedHttpClient(
                   connectTimeout ?? ApiConstants.connectTimeout,
                 )) {
    _httpClient.connectionTimeout = _connectTimeout;
  }

  static bool get _isTestRuntime =>
      Platform.environment.containsKey('FLUTTER_TEST');

  static HttpClient? _sharedHttpClient;

  /// Shares a single keep-alive TLS connection pool across all feature API
  /// services in production/development, reducing TLS handshakes, latency,
  /// battery drain, and idle socket memory.
  static HttpClient _acquireSharedHttpClient(Duration connectTimeout) {
    final existing = _sharedHttpClient;
    if (existing != null) return existing;
    final created = HttpClient()
      ..connectionTimeout = connectTimeout
      ..idleTimeout = const Duration(seconds: 15)
      ..maxConnectionsPerHost = 6;
    _sharedHttpClient = created;
    return created;
  }

  final AppEnvironment _environment;
  final String _baseUrl;
  final Duration _connectTimeout;
  final Duration _receiveTimeout;
  final bool _ownsHttpClient;
  final HttpClient _httpClient;
  final Map<String, Future<Map<String, dynamic>>> _inFlightGets =
      <String, Future<Map<String, dynamic>>>{};
  DateTime? _offlineCooldownUntil;
  static final math.Random _jitterRandom = math.Random();
  static const Duration _offlineCooldownDuration = Duration(seconds: 6);

  /// Clears any active offline fail-fast cooldown (e.g. on network reconnect).
  void resetOfflineCooldown() {
    _offlineCooldownUntil = null;
  }

  /// Whether this client is currently in a short offline fail-fast window.
  bool get isInOfflineCooldown {
    final until = _offlineCooldownUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  /// Closes the underlying [HttpClient] if owned exclusively by this instance.
  void close({bool force = false}) {
    if (_ownsHttpClient) {
      _httpClient.close(force: force);
    }
  }

  String get baseUrl => _baseUrl;

  /// Builds standard Bearer authentication headers for protected REST requests.
  static Map<String, String> bearerHeaders(String accessToken) {
    return <String, String>{
      ApiConstants.authorizationHeader: 'Bearer $accessToken',
    };
  }

  Uri buildUri(String endpoint, [Map<String, String>? queryParameters]) {
    var normalizedEndpoint = endpoint.trim();
    if (!normalizedEndpoint.startsWith('/')) {
      normalizedEndpoint = '/$normalizedEndpoint';
    }
    var effectiveBase = _baseUrl;
    if (effectiveBase.endsWith('/api/v1') &&
        normalizedEndpoint.startsWith('/api/v1/')) {
      effectiveBase = effectiveBase.substring(
        0,
        effectiveBase.length - '/api/v1'.length,
      );
    }
    final base = Uri.parse('$effectiveBase$normalizedEndpoint');
    if (queryParameters == null || queryParameters.isEmpty) {
      return base;
    }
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
    Duration? receiveTimeout,
  }) {
    return _send(
      method: 'POST',
      uri: buildUri(endpoint),
      body: body,
      headers: headers,
      receiveTimeout: receiveTimeout,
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

  /// Maximum automatic retries for idempotent `GET` requests only.
  static const int _maxGetRetries = 2;

  static const Set<String> _offlineFailFastCodes = <String>{
    'dns_lookup_failed',
    'network_unreachable',
  };

  /// Sends the request; idempotent `GET`s are deduplicated while in-flight and
  /// retried with exponential backoff + jitter on transient 5xx/timeout errors.
  /// Offline DNS/network-unreachable errors fail fast without retry storms.
  /// Mutations are never retried so registration/login cannot be duplicated.
  Future<Map<String, dynamic>> _send({
    required String method,
    required Uri uri,
    Map<String, dynamic>? body,
    Map<String, String>? headers,
    Duration? receiveTimeout,
  }) async {
    if (method == 'GET') {
      if (isInOfflineCooldown) {
        throw const NetworkException(
          'You appear to be offline. Local playback and downloads remain available.',
          code: 'offline_fast_fail',
          retryable: true,
        );
      }
      final dedupeKey =
          '${uri.toString()}|${headers?[ApiConstants.authorizationHeader] ?? ''}';
      final existing = _inFlightGets[dedupeKey];
      if (existing != null) {
        return existing;
      }
      final future = _sendWithRetry(
        method: method,
        uri: uri,
        body: body,
        headers: headers,
        receiveTimeout: receiveTimeout,
      );
      _inFlightGets[dedupeKey] = future;
      try {
        return await future;
      } finally {
        if (identical(_inFlightGets[dedupeKey], future)) {
          _inFlightGets.remove(dedupeKey);
        }
      }
    }

    return _sendWithRetry(
      method: method,
      uri: uri,
      body: body,
      headers: headers,
      receiveTimeout: receiveTimeout,
    );
  }

  Future<Map<String, dynamic>> _sendWithRetry({
    required String method,
    required Uri uri,
    Map<String, dynamic>? body,
    Map<String, String>? headers,
    Duration? receiveTimeout,
  }) async {
    var attempt = 0;
    while (true) {
      try {
        final result = await _sendOnce(
          method: method,
          uri: uri,
          body: body,
          headers: headers,
          receiveTimeout: receiveTimeout,
        );
        _offlineCooldownUntil = null;
        return result;
      } on NetworkException catch (e) {
        final isOfflineError =
            e.code != null && _offlineFailFastCodes.contains(e.code);
        if (isOfflineError) {
          _offlineCooldownUntil = DateTime.now().add(_offlineCooldownDuration);
          rethrow;
        }
        final transient =
            e.retryable == true &&
            e is! UnauthorizedNetworkException &&
            e.code != 'insecure_transport' &&
            (e.statusCode == null || e.statusCode! >= 500);
        if (method != 'GET' || !transient || attempt >= _maxGetRetries) {
          rethrow;
        }
        attempt++;
        final baseMs = 350 * (1 << (attempt - 1));
        final jitterMs = _jitterRandom.nextInt(150);
        await Future<void>.delayed(Duration(milliseconds: baseMs + jitterMs));
      }
    }
  }

  Future<Map<String, dynamic>> _sendOnce({
    required String method,
    required Uri uri,
    Map<String, dynamic>? body,
    Map<String, String>? headers,
    Duration? receiveTimeout,
  }) async {
    final transportError = AppEnvironmentConfig.validateBaseUrl(
      _baseUrl,
      environment: _environment,
    );
    if (transportError != null) {
      AppLogger.warning(
        '$method blocked due to invalid transport configuration: $transportError',
        tag: 'ApiClient',
        errorCode: 'insecure_transport',
      );
      throw NetworkException(
        transportError,
        code: 'insecure_transport',
        retryable: false,
      );
    }

    final safeTarget = '${uri.scheme}://${uri.authority}${uri.path}';
    final stopwatch = Stopwatch()..start();
    try {
      final request = await _httpClient
          .openUrl(method, uri)
          .timeout(_connectTimeout);
      request.headers.set(
        ApiConstants.acceptHeader,
        ApiConstants.contentTypeJson,
      );
      if (body != null) {
        request.headers.set(
          HttpHeaders.contentTypeHeader,
          '${ApiConstants.contentTypeJson}; charset=utf-8',
        );
      }
      headers?.forEach(request.headers.set);
      if (body != null) {
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(
        receiveTimeout ?? _receiveTimeout,
      );
      stopwatch.stop();
      final requestId = response.headers.value('x-request-id');
      AppLogger.info(
        '$method $safeTarget -> ${response.statusCode} '
        '(${stopwatch.elapsedMilliseconds}ms)',
        tag: 'ApiClient',
        requestId: requestId,
      );
      return await _decodeResponse(response);
    } on TimeoutException {
      stopwatch.stop();
      AppLogger.warning(
        '$method $safeTarget timed out after ${stopwatch.elapsedMilliseconds}ms',
        tag: 'ApiClient',
        errorCode: 'network_timeout',
      );
      throw const TimeoutNetworkException(
        'The connection timed out while waiting for Cadence AI. '
        'Please check your internet connection and try again.',
      );
    } on SocketException catch (e) {
      stopwatch.stop();
      final classified = _classifySocketException(e);
      AppLogger.warning(
        '$method $safeTarget failed (${e.osError?.errorCode ?? 'socket'}): '
        '${classified.code}'
        '${kDebugMode && classified.code == 'server_unavailable' && (uri.host == '127.0.0.1' || uri.host == 'localhost') ? ' — on physical Android USB devices, ensure "adb reverse tcp:${uri.port} tcp:${uri.port}" is active' : ''}',
        tag: 'ApiClient',
        errorCode: classified.code,
      );
      throw classified;
    } on TlsException catch (e) {
      stopwatch.stop();
      AppLogger.warning(
        '$method $safeTarget TLS handshake failed',
        tag: 'ApiClient',
        errorCode: 'tls_handshake_failed',
      );
      throw NetworkException(
        'Could not establish a secure HTTPS connection to Cadence AI. '
        'Please check your network or device clock and try again.',
        code: 'tls_handshake_failed',
        cause: e,
        retryable: true,
      );
    } on HttpException catch (e) {
      stopwatch.stop();
      AppLogger.warning(
        '$method $safeTarget HTTP transport error',
        tag: 'ApiClient',
        errorCode: 'http_transport_error',
      );
      throw NetworkException(
        'The server connection was interrupted. Please try again.',
        code: 'http_transport_error',
        cause: e,
        retryable: true,
      );
    }
  }

  static NetworkException _classifySocketException(SocketException e) {
    final combined = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
    final errno = e.osError?.errorCode;

    final isDnsFailure =
        combined.contains('failed host lookup') ||
        combined.contains('no address associated with hostname') ||
        combined.contains('name or service not known') ||
        combined.contains('nodename nor servname') ||
        combined.contains('temporary failure in name resolution') ||
        errno == 7 ||
        errno == 8 ||
        errno == 11001 ||
        errno == 11004;
    if (isDnsFailure) {
      return NetworkException(
        'Unable to locate the Cadence AI server. Check your internet '
        'connection (Wi-Fi or mobile data) and try again.',
        code: 'dns_lookup_failed',
        cause: e,
        retryable: true,
      );
    }

    final isRefused =
        combined.contains('connection refused') ||
        errno == 111 ||
        errno == 61 ||
        errno == 10061;
    if (isRefused) {
      return NetworkException(
        'Cadence AI servers are currently unavailable. Please try again in a '
        'moment.',
        code: 'server_unavailable',
        cause: e,
        retryable: true,
      );
    }

    final isNetworkDown =
        combined.contains('network is unreachable') ||
        combined.contains('no route to host') ||
        combined.contains('software caused connection abort') ||
        combined.contains('connection reset') ||
        errno == 101 ||
        errno == 51 ||
        errno == 10051 ||
        errno == 10065;
    if (isNetworkDown) {
      return NetworkException(
        'No internet connection detected. Check your Wi-Fi or mobile data '
        'and try again.',
        code: 'network_unreachable',
        cause: e,
        retryable: true,
      );
    }

    return NetworkException(
      'Unable to reach Cadence AI right now. Check your network connection '
      'and try again.',
      code: 'network_unreachable',
      cause: e,
      retryable: true,
    );
  }

  Future<Map<String, dynamic>> _decodeResponse(
    HttpClientResponse response,
  ) async {
    final raw = await response.transform(utf8.decoder).join();
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (raw.isEmpty) return <String, dynamic>{};
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
        return <String, dynamic>{'data': decoded};
      } on FormatException catch (e) {
        throw NetworkException(
          'Received an invalid response from Cadence AI. Please try again.',
          code: 'invalid_response_format',
          statusCode: response.statusCode,
          cause: e,
          retryable: true,
        );
      }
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
        apiErrorMessage ?? 'Incorrect credentials or expired session.',
        apiRequestId,
      );
    }
    final isGatewayUnavailable =
        response.statusCode == HttpStatus.badGateway ||
        response.statusCode == HttpStatus.serviceUnavailable ||
        response.statusCode == HttpStatus.gatewayTimeout;
    final String fallbackMessage;
    final String? fallbackCode;
    if (response.statusCode == HttpStatus.badRequest) {
      fallbackMessage = 'Invalid request. Please check your input and try again.';
      fallbackCode = 'bad_request';
    } else if (response.statusCode == HttpStatus.forbidden) {
      fallbackMessage =
          'Access denied. You do not have permission to perform this action.';
      fallbackCode = 'forbidden';
    } else if (response.statusCode == HttpStatus.notFound) {
      fallbackMessage = 'The requested resource could not be found.';
      fallbackCode = 'not_found';
    } else if (response.statusCode == HttpStatus.conflict) {
      fallbackMessage =
          'This action conflicts with existing data. Please review and try again.';
      fallbackCode = 'conflict';
    } else if (response.statusCode == HttpStatus.unprocessableEntity) {
      fallbackMessage =
          'Some submitted fields are invalid. Please check your input and try again.';
      fallbackCode = 'validation_error';
    } else if (response.statusCode == HttpStatus.tooManyRequests) {
      fallbackMessage =
          'Too many requests. Please wait a moment and try again.';
      fallbackCode = 'rate_limited';
    } else if (isGatewayUnavailable) {
      fallbackMessage =
          'Cadence AI servers are temporarily unavailable. Please try again shortly.';
      fallbackCode = 'server_unavailable';
    } else if (response.statusCode >= 500) {
      fallbackMessage =
          'Cadence AI encountered an internal server error. Please try again in a moment.';
      fallbackCode = 'internal_server_error';
    } else {
      fallbackMessage = 'Request failed with status ${response.statusCode}';
      fallbackCode = null;
    }
    throw NetworkException(
      apiErrorMessage ?? fallbackMessage,
      code: apiErrorCode ?? fallbackCode,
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
