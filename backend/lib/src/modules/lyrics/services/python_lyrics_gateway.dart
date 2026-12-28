import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../config/app_config.dart';
import '../../../security/circuit_breaker.dart';
import '../../../shared/exceptions/api_exception.dart';

/// Outbound request dispatched from the Dart Shelf backend to the independent
/// Python Lyrics Service (`POST /internal/v1/lyrics`).
class PythonLyricsRequest {
  const PythonLyricsRequest({
    required this.trackId,
    required this.title,
    required this.artist,
    this.album,
    this.albumArtist,
    this.durationSeconds,
    this.releaseYear,
    this.isrc,
    this.sourceId,
    this.sourceProvider,
    this.audioMetadata,
    this.language,
    this.preferredLanguage,
    this.preferredScript,
    this.requestId,
  });

  final String trackId;
  final String title;
  final String artist;
  final String? album;
  final String? albumArtist;
  final double? durationSeconds;
  final int? releaseYear;
  final String? isrc;
  final String? sourceId;
  final String? sourceProvider;
  final Map<String, Object?>? audioMetadata;
  final String? language;
  final String? preferredLanguage;
  final String? preferredScript;
  final String? requestId;

  Map<String, Object?> toPythonPayload() {
    final song = <String, Object?>{
      'track_id': trackId,
      'title': title,
      'artist': artist,
      if (album != null && album!.trim().isNotEmpty) 'album': album!.trim(),
      if (albumArtist != null && albumArtist!.trim().isNotEmpty)
        'album_artist': albumArtist!.trim(),
      if (durationSeconds != null && durationSeconds! > 0)
        'duration_seconds': durationSeconds,
      if (releaseYear != null) 'release_year': releaseYear,
      if (isrc != null && isrc!.trim().isNotEmpty) 'isrc': isrc!.trim(),
      if (sourceId != null && sourceId!.trim().isNotEmpty)
        'source_id': sourceId!.trim(),
      if (sourceProvider != null && sourceProvider!.trim().isNotEmpty)
        'source_provider': sourceProvider!.trim(),
      if (audioMetadata != null && audioMetadata!.isNotEmpty)
        'audio_metadata': audioMetadata,
      if (language != null && language!.trim().isNotEmpty)
        'language': language!.trim(),
    };

    return <String, Object?>{
      'track_id': trackId,
      'song': song,
      if (preferredLanguage != null && preferredLanguage!.trim().isNotEmpty)
        'preferred_language': preferredLanguage!.trim(),
      if (preferredScript != null && preferredScript!.trim().isNotEmpty)
        'preferred_script': preferredScript!.trim(),
    };
  }
}

/// Outbound request dispatched from the Dart Shelf backend to the independent
/// Python Lyrics Service (`POST /internal/v1/lyrics/generate`) for Stage 3 /
/// Stage 10.3 structured multilingual AI original lyrics generation.
class PythonLyricsGenerationRequest {
  const PythonLyricsGenerationRequest({
    this.theme,
    this.genre,
    this.mood,
    this.songTitle,
    this.styleDescription,
    this.structure,
    this.length,
    this.creativeInstructions,
    this.language,
    this.sourceLanguage,
    this.displayLanguage,
    this.script,
    this.generationType,
    this.trackTitle,
    this.artist,
    this.durationSeconds,
    this.trackContext,
    this.autoAnalyze = false,
    this.requestId,
  });

  final String? theme;
  final String? genre;
  final String? mood;
  final String? songTitle;
  final String? styleDescription;
  final List<String>? structure;
  final String? length;
  final String? creativeInstructions;
  final String? language;
  final String? sourceLanguage;
  final String? displayLanguage;
  final String? script;
  final String? generationType;
  final String? trackTitle;
  final String? artist;
  final double? durationSeconds;
  final Map<String, Object?>? trackContext;
  final bool autoAnalyze;
  final String? requestId;

  Map<String, Object?> toPythonPayload() {
    return <String, Object?>{
      if (theme != null && theme!.trim().isNotEmpty) 'theme': theme!.trim(),
      if (genre != null && genre!.trim().isNotEmpty) 'genre': genre!.trim(),
      if (mood != null && mood!.trim().isNotEmpty) 'mood': mood!.trim(),
      if (songTitle != null && songTitle!.trim().isNotEmpty)
        'song_title': songTitle!.trim(),
      if (styleDescription != null && styleDescription!.trim().isNotEmpty)
        'style_description': styleDescription!.trim(),
      if (structure != null && structure!.isNotEmpty) 'structure': structure,
      if (length != null && length!.trim().isNotEmpty) 'length': length!.trim(),
      if (creativeInstructions != null &&
          creativeInstructions!.trim().isNotEmpty)
        'creative_instructions': creativeInstructions!.trim(),
      if (language != null && language!.trim().isNotEmpty)
        'language': language!.trim(),
      if (sourceLanguage != null && sourceLanguage!.trim().isNotEmpty)
        'source_language': sourceLanguage!.trim(),
      if (displayLanguage != null && displayLanguage!.trim().isNotEmpty)
        'display_language': displayLanguage!.trim(),
      if (script != null && script!.trim().isNotEmpty) 'script': script!.trim(),
      if (generationType != null && generationType!.trim().isNotEmpty)
        'generation_type': generationType!.trim(),
      if (trackTitle != null && trackTitle!.trim().isNotEmpty)
        'track_title': trackTitle!.trim(),
      if (artist != null && artist!.trim().isNotEmpty) 'artist': artist!.trim(),
      if (durationSeconds != null && durationSeconds! > 0)
        'duration_seconds': durationSeconds,
      if (trackContext != null && trackContext!.isNotEmpty)
        'track_context': trackContext,
      if (autoAnalyze || (trackContext != null && trackContext!.isNotEmpty))
        'auto_analyze': true,
    };
  }
}

/// Outbound request dispatched from the Dart Shelf backend to the independent
/// Python Lyrics Service (`POST /internal/v1/lyrics/transliterate`) for Stage 5
/// Urdu ↔ Roman Urdu transliteration.
class PythonTransliterationRequest {
  const PythonTransliterationRequest({
    required this.text,
    this.sourceLanguage = 'ur',
    this.sourceScript = 'Urdu',
    this.targetScript = 'Roman Urdu',
    this.romanization = 'cadence_standard',
    this.requestId,
  });

  final String text;
  final String sourceLanguage;
  final String sourceScript;
  final String targetScript;
  final String romanization;
  final String? requestId;

  Map<String, Object?> toPythonPayload() {
    return <String, Object?>{
      'text': text,
      'source_language': sourceLanguage.trim(),
      'source_script': sourceScript.trim(),
      'target_script': targetScript.trim(),
      'romanization': romanization.trim(),
    };
  }
}

/// Outbound request dispatched from the Dart Shelf backend to the independent
/// Python Lyrics Service (`POST /internal/v1/lyrics/translate`) for Stage 10.5
/// multilingual structure-preserving lyrics translation.
class PythonLyricsTranslationRequest {
  const PythonLyricsTranslationRequest({
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.sections,
    this.trackId,
    this.trackFingerprint,
    this.sourceVariantId,
    this.title,
    this.script,
    this.lyricsType = 'original',
    this.lyricsSource = 'ai_generated',
    this.requestId,
  });

  final String sourceLanguage;
  final String targetLanguage;
  final List<Map<String, Object?>> sections;
  final String? trackId;
  final String? trackFingerprint;
  final String? sourceVariantId;
  final String? title;
  final String? script;
  final String lyricsType;
  final String lyricsSource;
  final String? requestId;

  Map<String, Object?> toPythonPayload() {
    return <String, Object?>{
      if (trackId != null && trackId!.trim().isNotEmpty)
        'track_id': trackId!.trim(),
      if (trackFingerprint != null && trackFingerprint!.trim().isNotEmpty)
        'track_fingerprint': trackFingerprint!.trim(),
      if (sourceVariantId != null && sourceVariantId!.trim().isNotEmpty)
        'source_variant_id': sourceVariantId!.trim(),
      if (title != null && title!.trim().isNotEmpty) 'title': title!.trim(),
      'source_language': sourceLanguage.trim(),
      'target_language': targetLanguage.trim(),
      if (script != null && script!.trim().isNotEmpty) 'script': script!.trim(),
      'sections': sections,
      'lyrics_type': lyricsType.trim(),
      'lyrics_source': lyricsSource.trim(),
    };
  }
}

/// Abstraction over the internal HTTP client communicating with the Python
/// Lyrics Service so unit tests can inject deterministic fakes.
abstract interface class PythonLyricsGateway {
  bool get isConfigured;

  Future<Map<String, dynamic>> identifyLyrics(PythonLyricsRequest request);

  Future<Map<String, dynamic>> generateLyrics(
    PythonLyricsGenerationRequest request,
  );

  Future<Map<String, dynamic>> translateLyrics(
    PythonLyricsTranslationRequest request,
  );

  Future<Map<String, dynamic>> transliterateLyrics(
    PythonTransliterationRequest request,
  );
}

/// Production HTTP client forwarding authenticated internal requests to the
/// Python Lyrics Service (`/internal/v1/lyrics` and `/internal/v1/lyrics/generate`).
///
/// Uses isolated per-capability circuit breakers so transient failures in AI
/// generation never disable independent LRCLIB lyrics retrieval or vice versa.
class HttpPythonLyricsGateway implements PythonLyricsGateway {
  HttpPythonLyricsGateway({
    required this.config,
    HttpClient? httpClient,
    CircuitBreaker? circuitBreaker,
    CircuitBreaker? identifyCircuitBreaker,
    CircuitBreaker? generateCircuitBreaker,
    CircuitBreaker? translateCircuitBreaker,
    CircuitBreaker? transliterateCircuitBreaker,
    void Function(String event, Map<String, Object?> fields)? diagnosticLog,
  }) : _ownsHttpClient = httpClient == null,
       _identifyCircuitBreaker =
           identifyCircuitBreaker ?? circuitBreaker ?? CircuitBreaker(),
       _generateCircuitBreaker = generateCircuitBreaker ?? CircuitBreaker(),
       _translateCircuitBreaker = translateCircuitBreaker ?? CircuitBreaker(),
       _transliterateCircuitBreaker =
           transliterateCircuitBreaker ?? CircuitBreaker(),
       _diagnosticLog = diagnosticLog,
       _httpClient = httpClient ?? HttpClient();

  final LyricsServiceConfig config;
  final bool _ownsHttpClient;
  final CircuitBreaker _identifyCircuitBreaker;
  final CircuitBreaker _generateCircuitBreaker;
  final CircuitBreaker _translateCircuitBreaker;
  final CircuitBreaker _transliterateCircuitBreaker;
  final void Function(String event, Map<String, Object?> fields)?
  _diagnosticLog;
  final HttpClient _httpClient;

  @override
  bool get isConfigured => config.isConfigured;

  /// Sanitized availability summary safe for health endpoints and diagnostics.
  Map<String, Object?> availabilityStatus() {
    final identifyStatus = _identifyCircuitBreaker.toStatusJson();
    final generateStatus = _generateCircuitBreaker.toStatusJson();
    final transliterateStatus = _transliterateCircuitBreaker.toStatusJson();
    final states = <CircuitBreakerState>[
      _identifyCircuitBreaker.state,
      _generateCircuitBreaker.state,
      _transliterateCircuitBreaker.state,
    ];
    final aggregateState = states.every((s) => s == CircuitBreakerState.open)
        ? CircuitBreakerState.open
        : (states.any((s) => s != CircuitBreakerState.closed)
              ? CircuitBreakerState.halfOpen
              : CircuitBreakerState.closed);
    return <String, Object?>{
      'configured': isConfigured,
      'circuit': <String, Object?>{
        'state': aggregateState.name,
        'consecutiveFailures':
            _identifyCircuitBreaker.consecutiveFailures +
            _generateCircuitBreaker.consecutiveFailures +
            _transliterateCircuitBreaker.consecutiveFailures,
      },
      'circuits': <String, Object?>{
        'identify': identifyStatus,
        'generate': generateStatus,
        'transliterate': transliterateStatus,
      },
    };
  }

  /// Releases the internally owned [HttpClient] on server shutdown.
  void close({bool force = false}) {
    if (_ownsHttpClient) {
      _httpClient.close(force: force);
    }
  }

  @override
  Future<Map<String, dynamic>> identifyLyrics(PythonLyricsRequest request) {
    return _postInternal(
      capability: 'identify',
      circuitBreaker: _identifyCircuitBreaker,
      path: '/internal/v1/lyrics',
      payload: request.toPythonPayload(),
      requestId: request.requestId,
      idempotent: true,
      validationErrorCode: 'invalid_lyrics_metadata',
      validationFallbackMessage:
          'Invalid song metadata supplied for lyrics identification.',
      circuitOpenMessage:
          'Lyrics lookup is temporarily paused after repeated upstream failures. Please try again shortly.',
    );
  }

  @override
  Future<Map<String, dynamic>> generateLyrics(
    PythonLyricsGenerationRequest request,
  ) {
    return _postInternal(
      capability: 'generate',
      circuitBreaker: _generateCircuitBreaker,
      path: '/internal/v1/lyrics/generate',
      payload: request.toPythonPayload(),
      requestId: request.requestId,
      idempotent: false,
      validationErrorCode: 'invalid_lyrics_generation_request',
      validationFallbackMessage:
          'Invalid creative parameters supplied for lyrics generation.',
      circuitOpenMessage:
          'AI lyrics generation is temporarily paused after repeated upstream failures. Please try again shortly.',
    );
  }

  @override
  Future<Map<String, dynamic>> translateLyrics(
    PythonLyricsTranslationRequest request,
  ) {
    return _postInternal(
      capability: 'translate',
      circuitBreaker: _translateCircuitBreaker,
      path: '/internal/v1/lyrics/translate',
      payload: request.toPythonPayload(),
      requestId: request.requestId,
      idempotent: false,
      validationErrorCode: 'invalid_lyrics_translation_request',
      validationFallbackMessage:
          'Invalid parameters supplied for lyrics translation.',
      circuitOpenMessage:
          'AI lyrics translation is temporarily paused after repeated upstream failures. Please try again shortly.',
    );
  }

  @override
  Future<Map<String, dynamic>> transliterateLyrics(
    PythonTransliterationRequest request,
  ) {
    return _postInternal(
      capability: 'transliterate',
      circuitBreaker: _transliterateCircuitBreaker,
      path: '/internal/v1/lyrics/transliterate',
      payload: request.toPythonPayload(),
      requestId: request.requestId,
      idempotent: true,
      validationErrorCode: 'invalid_transliteration_request',
      validationFallbackMessage:
          'Invalid parameters supplied for lyrics transliteration.',
      circuitOpenMessage:
          'Lyrics transliteration is temporarily paused after repeated upstream failures. Please try again shortly.',
    );
  }

  void _logDiagnostic(String event, Map<String, Object?> fields) {
    _diagnosticLog?.call(event, fields);
  }

  Future<Map<String, dynamic>> _postInternal({
    required String capability,
    required CircuitBreaker circuitBreaker,
    required String path,
    required Map<String, Object?> payload,
    required String? requestId,
    required bool idempotent,
    required String validationErrorCode,
    required String validationFallbackMessage,
    required String circuitOpenMessage,
  }) async {
    if (!isConfigured) {
      throw const ServiceUnavailableException(
        'The lyrics service is not configured.',
        'lyrics_service_unconfigured',
      );
    }

    if (!circuitBreaker.allowRequest()) {
      _logDiagnostic('lyrics_gateway_circuit_open', <String, Object?>{
        'capability': capability,
        'path': path,
        'requestId': requestId,
        'consecutiveFailures': circuitBreaker.consecutiveFailures,
      });
      throw ServiceUnavailableException(
        circuitOpenMessage,
        'lyrics_service_circuit_open',
      );
    }

    final baseUri = Uri.tryParse(config.baseUrl.trim());
    if (baseUri == null || !baseUri.hasScheme || baseUri.host.isEmpty) {
      throw const ServiceUnavailableException(
        'The lyrics service URL is invalid.',
        'lyrics_service_unconfigured',
      );
    }

    final normalizedBase = config.baseUrl.trim().replaceFirst(
      RegExp(r'/+$'),
      '',
    );
    final endpoint = Uri.parse('$normalizedBase$path');
    final timeout = Duration(seconds: config.timeoutSeconds);
    _httpClient.connectionTimeout = timeout;

    // Retry at most once for idempotent read/transform calls; never retry
    // non-idempotent AI lyrics generation requests.
    final maxAttempts = idempotent ? 2 : 1;
    ServiceUnavailableException? lastTransientError;

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      try {
        final httpRequest = await _httpClient
            .postUrl(endpoint)
            .timeout(timeout);
        httpRequest.followRedirects = false;
        httpRequest.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/json; charset=utf-8',
        );
        httpRequest.headers.set(HttpHeaders.acceptHeader, 'application/json');
        httpRequest.headers.set('X-Internal-API-Key', config.apiKey.trim());
        if (requestId != null && requestId.trim().isNotEmpty) {
          httpRequest.headers.set('X-Request-ID', requestId.trim());
        }

        final payloadBytes = utf8.encode(jsonEncode(payload));
        httpRequest.add(payloadBytes);

        final response = await httpRequest.close().timeout(timeout);
        final rawBody = await response
            .transform(utf8.decoder)
            .join()
            .timeout(timeout);

        if (response.statusCode == 401 || response.statusCode == 403) {
          // Never leak internal API key auth details to public clients and
          // never retry authentication failures.
          _logDiagnostic('lyrics_gateway_auth_failed', <String, Object?>{
            'capability': capability,
            'path': path,
            'statusCode': response.statusCode,
            'requestId': requestId,
          });
          throw const ServiceUnavailableException(
            'The lyrics service rejected internal authentication.',
            'lyrics_service_auth_error',
          );
        }
        if (response.statusCode == 400 || response.statusCode == 422) {
          final err = _tryExtractSafeError(rawBody);
          throw BadRequestException(
            err?.message ?? validationFallbackMessage,
            code: err?.code ?? validationErrorCode,
          );
        }
        if (response.statusCode == 504) {
          _logDiagnostic('lyrics_gateway_upstream_timeout', <String, Object?>{
            'capability': capability,
            'path': path,
            'statusCode': 504,
            'attempt': attempt + 1,
            'requestId': requestId,
          });
          lastTransientError = const ServiceUnavailableException(
            'The lyrics service timed out.',
            'lyrics_service_timeout',
          );
          continue;
        }
        if (response.statusCode == 502 || response.statusCode == 503) {
          _logDiagnostic('lyrics_gateway_upstream_unavailable', <String, Object?>{
            'capability': capability,
            'path': path,
            'statusCode': response.statusCode,
            'attempt': attempt + 1,
            'requestId': requestId,
          });
          lastTransientError = const ServiceUnavailableException(
            'The lyrics service is temporarily unavailable.',
            'lyrics_service_unavailable',
          );
          continue;
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          _logDiagnostic('lyrics_gateway_unexpected_status', <String, Object?>{
            'capability': capability,
            'path': path,
            'statusCode': response.statusCode,
            'requestId': requestId,
          });
          circuitBreaker.recordFailure();
          throw const ServiceUnavailableException(
            'The lyrics service is temporarily unavailable.',
            'lyrics_service_unavailable',
          );
        }

        final decoded = _decodeJsonMap(rawBody);
        if (decoded['success'] != true ||
            decoded['data'] is! Map<String, dynamic>) {
          _logDiagnostic('lyrics_gateway_invalid_payload', <String, Object?>{
            'capability': capability,
            'path': path,
            'requestId': requestId,
          });
          throw const ServiceUnavailableException(
            'The lyrics service returned an invalid response.',
            'lyrics_service_invalid_response',
          );
        }

        circuitBreaker.recordSuccess();
        return Map<String, dynamic>.from(
          decoded['data'] as Map<String, dynamic>,
        );
      } on ApiException {
        rethrow;
      } on TimeoutException {
        _logDiagnostic('lyrics_gateway_timeout', <String, Object?>{
          'capability': capability,
          'path': path,
          'timeoutSeconds': config.timeoutSeconds,
          'attempt': attempt + 1,
          'requestId': requestId,
        });
        lastTransientError = const ServiceUnavailableException(
          'The lyrics service timed out.',
          'lyrics_service_timeout',
        );
      } on SocketException catch (e) {
        _logDiagnostic('lyrics_gateway_socket_error', <String, Object?>{
          'capability': capability,
          'path': path,
          'errorType': e.runtimeType.toString(),
          'attempt': attempt + 1,
          'requestId': requestId,
        });
        lastTransientError = const ServiceUnavailableException(
          'Unable to reach the lyrics service.',
          'lyrics_service_unavailable',
        );
      } on TlsException catch (e) {
        _logDiagnostic('lyrics_gateway_tls_error', <String, Object?>{
          'capability': capability,
          'path': path,
          'errorType': e.runtimeType.toString(),
          'requestId': requestId,
        });
        circuitBreaker.recordFailure();
        throw const ServiceUnavailableException(
          'Secure connection to the lyrics service failed.',
          'lyrics_service_tls_error',
        );
      } on HttpException catch (e) {
        _logDiagnostic('lyrics_gateway_http_error', <String, Object?>{
          'capability': capability,
          'path': path,
          'errorType': e.runtimeType.toString(),
          'attempt': attempt + 1,
          'requestId': requestId,
        });
        lastTransientError = const ServiceUnavailableException(
          'Unable to communicate with the lyrics service.',
          'lyrics_service_unavailable',
        );
      }
    }

    circuitBreaker.recordFailure();
    throw lastTransientError ??
        const ServiceUnavailableException(
          'The lyrics service is temporarily unavailable.',
          'lyrics_service_unavailable',
        );
  }

  ({String code, String message})? _tryExtractSafeError(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> &&
          decoded['error'] is Map<String, dynamic>) {
        final error = decoded['error'] as Map<String, dynamic>;
        final code = error['code'];
        final message = error['message'];
        if (code is String &&
            code.trim().isNotEmpty &&
            message is String &&
            message.trim().isNotEmpty) {
          return (code: code.trim(), message: message.trim());
        }
      }
    } on FormatException {
      // Fall back to default safe error message.
    }
    return null;
  }

  Map<String, dynamic> _decodeJsonMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } on FormatException {
      // Handled below with safe ServiceUnavailableException.
    }
    throw const ServiceUnavailableException(
      'The lyrics service returned malformed JSON.',
      'lyrics_service_invalid_response',
    );
  }
}
