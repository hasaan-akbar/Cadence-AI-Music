import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../config/app_config.dart';
import '../../../security/url_safety.dart';
import '../../../shared/exceptions/api_exception.dart';

/// Request dispatched from [StudioService] to the configured Python AI /
/// audio-processing backend (SRS §4.3, §6.4, §6.5).
class StudioSynthesisRequest {
  const StudioSynthesisRequest({
    required this.requestId,
    required this.userId,
    required this.prompt,
    required this.moods,
    required this.bpm,
    required this.musicalKey,
    required this.durationSeconds,
    required this.coherence,
    this.saturation = 68,
    this.spatialStage = 'binaural_3d',
    this.atmosphereSpace = 'ethereal_cathedral',
    this.listeningContext = 'Deep Work',
    required this.stemLevels,
    this.idempotencyKey,
  });

  final String requestId;
  final String userId;
  final String prompt;
  final List<String> moods;
  final int bpm;
  final String musicalKey;
  final int durationSeconds;
  final int coherence;
  final int saturation;
  final String spatialStage;
  final String atmosphereSpace;
  final String listeningContext;
  final Map<String, double> stemLevels;
  final String? idempotencyKey;
}

/// Request dispatched for stem isolation (either track-based or prompt-based).
class StudioStemRequest {
  const StudioStemRequest({
    required this.requestId,
    required this.userId,
    this.trackId,
    this.audioUrl,
    this.prompt,
    this.selectedStems = const <String>['vocals', 'drums', 'bass', 'other'],
    this.bpm = 120,
    this.musicalKey = 'C Minor',
    this.durationSeconds = 60,
    this.coherence = 80,
    this.stemLevels = const <String, double>{},
    this.idempotencyKey,
  });

  final String requestId;
  final String userId;
  final String? trackId;
  final String? audioUrl;
  final String? prompt;
  final List<String> selectedStems;
  final int bpm;
  final String musicalKey;
  final int durationSeconds;
  final int coherence;
  final Map<String, double> stemLevels;
  final String? idempotencyKey;
}

/// Real response produced by the configured AI/audio-processing service.
///
/// Supports both asynchronous job statuses (`queued`, `processing_audio`),
/// terminal failures (`failed`), direct audio URLs, and raw binary audio bytes
/// (which [StudioService] stores in MongoDB GridFS).
class StudioGatewayResult {
  const StudioGatewayResult({
    required this.status,
    required this.provider,
    required this.modelVersion,
    this.externalJobId,
    this.title,
    this.audioUrl,
    this.mediaId,
    this.artworkUrl,
    this.audioBytes,
    this.audioMimeType = 'audio/mpeg',
    this.stems = const <String, String>{},
    this.stemAudioBytes = const <String, Uint8List>{},
    this.errorCode,
    this.errorMessage,
  });

  /// `queued` | `processing_audio` | `completed` | `failed` | `cancelled`
  final String status;
  final String provider;
  final String modelVersion;
  final String? externalJobId;
  final String? title;
  final String? audioUrl;
  final String? mediaId;
  final String? artworkUrl;
  final Uint8List? audioBytes;
  final String audioMimeType;
  final Map<String, String> stems;
  final Map<String, Uint8List> stemAudioBytes;
  final String? errorCode;
  final String? errorMessage;
}

/// Abstraction over the external Python AI / audio-processing engine.
///
/// Strictly forbids simulating successful audio synthesis or stem separation
/// when no real audio processing backend is configured or reachable.
abstract interface class StudioAiGateway {
  bool get isAudioEngineConfigured;
  bool get isStemEngineConfigured;
  String get providerName;
  String get modelVersion;

  Future<StudioGatewayResult> synthesizeAudio(StudioSynthesisRequest request);

  Future<StudioGatewayResult> isolateStems(StudioStemRequest request);

  /// Polls an asynchronous upstream job by [externalJobId].
  Future<StudioGatewayResult?> fetchJobStatus(String externalJobId);
}

/// Production HTTP gateway connecting to the configured server-side Python AI
/// / audio-processing service (`AI_AGENT_BASE_URL` + `AI_AGENT_SERVICE_TOKEN`).
class ConfiguredStudioAiGateway implements StudioAiGateway {
  ConfiguredStudioAiGateway({required this.config, HttpClient? httpClient})
    : _httpClient = httpClient ?? HttpClient();

  final AiProviderConfig config;
  final HttpClient _httpClient;

  @override
  bool get isAudioEngineConfigured => config.hasPythonAgent;

  @override
  bool get isStemEngineConfigured => config.hasPythonAgent;

  @override
  String get providerName =>
      config.hasPythonAgent ? 'python_agent' : 'unconfigured';

  @override
  String get modelVersion =>
      config.hasPythonAgent ? config.resolvedModel : 'none';

  Duration get _timeout =>
      Duration(seconds: config.timeoutSeconds.clamp(5, 60));

  @override
  Future<StudioGatewayResult> synthesizeAudio(
    StudioSynthesisRequest request,
  ) async {
    if (!isAudioEngineConfigured) {
      throw const ServiceUnavailableException(
        'Audio synthesis backend is not configured on this server. '
            'Set AI_AGENT_BASE_URL to connect a real Cadence audio-processing service.',
        'audio_engine_not_configured',
      );
    }

    final base = config.pythonAgentBaseUrl.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final uri = Uri.parse('$base/v1/studio/synthesize');
    final body = await _sendJson(
      method: 'POST',
      uri: uri,
      payload: <String, Object?>{
        'requestId': request.requestId,
        'userId': request.userId,
        if (request.idempotencyKey != null)
          'idempotencyKey': request.idempotencyKey,
        'prompt': request.prompt,
        'moods': request.moods,
        'bpm': request.bpm,
        'musicalKey': request.musicalKey,
        'durationSeconds': request.durationSeconds,
        'coherence': request.coherence,
        'saturation': request.saturation,
        'spatialStage': request.spatialStage,
        'atmosphereSpace': request.atmosphereSpace,
        'listeningContext': request.listeningContext,
        'stemLevels': request.stemLevels,
      },
    );

    final parsed = _parseGatewayResult(body);
    if (parsed.status == 'completed' &&
        (parsed.audioUrl == null || parsed.audioUrl!.isEmpty) &&
        parsed.audioBytes == null) {
      throw const ServiceUnavailableException(
        'Audio synthesis backend reported completion without returning a playable audio asset.',
        'invalid_studio_response',
      );
    }
    return parsed;
  }

  @override
  Future<StudioGatewayResult> isolateStems(StudioStemRequest request) async {
    if (!isStemEngineConfigured) {
      throw const ServiceUnavailableException(
        'Stem isolation backend is not configured on this server. '
            'Set AI_AGENT_BASE_URL to connect a real Cadence audio-processing service.',
        'stem_engine_not_configured',
      );
    }

    final base = config.pythonAgentBaseUrl.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final uri = Uri.parse('$base/v1/studio/stems');
    final body = await _sendJson(
      method: 'POST',
      uri: uri,
      payload: <String, Object?>{
        'requestId': request.requestId,
        'userId': request.userId,
        if (request.idempotencyKey != null)
          'idempotencyKey': request.idempotencyKey,
        if (request.trackId != null) 'trackId': request.trackId,
        if (request.audioUrl != null) 'audioUrl': request.audioUrl,
        if (request.prompt != null) 'prompt': request.prompt,
        'selectedStems': request.selectedStems,
        'bpm': request.bpm,
        'musicalKey': request.musicalKey,
        'durationSeconds': request.durationSeconds,
        'coherence': request.coherence,
        'stemLevels': request.stemLevels,
      },
    );

    final parsed = _parseGatewayResult(body);
    if (parsed.status == 'completed' &&
        parsed.stems.isEmpty &&
        parsed.stemAudioBytes.isEmpty) {
      throw const ServiceUnavailableException(
        'Stem isolation backend reported completion without returning stem assets.',
        'invalid_stem_response',
      );
    }
    return parsed;
  }

  @override
  Future<StudioGatewayResult?> fetchJobStatus(String externalJobId) async {
    if (!isStemEngineConfigured || externalJobId.trim().isEmpty) return null;
    final base = config.pythonAgentBaseUrl.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final uri = Uri.parse(
      '$base/v1/studio/jobs/${Uri.encodeComponent(externalJobId.trim())}',
    );
    final body = await _sendJson(method: 'GET', uri: uri);
    return _parseGatewayResult(body);
  }

  StudioGatewayResult _parseGatewayResult(Map<String, dynamic> body) {
    final status = _normalizeStatus(body['status'] as String?);
    final stems = <String, String>{};
    final rawStems = body['stems'];
    if (rawStems is Map) {
      for (final entry in rawStems.entries) {
        if (entry.key is String &&
            entry.value is String &&
            (entry.value as String).trim().isNotEmpty) {
          stems[entry.key as String] = (entry.value as String).trim();
        }
      }
    }

    final stemAudioBytes = <String, Uint8List>{};
    final rawStemBase64 = body['stemAudioBase64'];
    if (rawStemBase64 is Map) {
      for (final entry in rawStemBase64.entries) {
        if (entry.key is String &&
            entry.value is String &&
            (entry.value as String).trim().isNotEmpty) {
          try {
            stemAudioBytes[entry.key as String] = Uint8List.fromList(
              base64Decode((entry.value as String).trim()),
            );
          } on FormatException {
            // Skip malformed stem payloads rather than crashing status parsing.
          }
        }
      }
    }

    Uint8List? audioBytes;
    final rawAudioBase64 = body['audioBase64'];
    if (rawAudioBase64 is String && rawAudioBase64.trim().isNotEmpty) {
      try {
        audioBytes = Uint8List.fromList(base64Decode(rawAudioBase64.trim()));
      } on FormatException {
        audioBytes = null;
      }
    }

    return StudioGatewayResult(
      status: status,
      provider: (body['provider'] as String?) ?? providerName,
      modelVersion: (body['modelVersion'] as String?) ?? modelVersion,
      externalJobId: (body['jobId'] as String?)?.trim(),
      title: (body['title'] as String?)?.trim(),
      audioUrl: (body['audioUrl'] as String?)?.trim(),
      mediaId: (body['mediaId'] as String?)?.trim(),
      artworkUrl: (body['artworkUrl'] as String?)?.trim(),
      audioBytes: audioBytes,
      audioMimeType: (body['audioMimeType'] as String?)?.trim() ?? 'audio/mpeg',
      stems: stems,
      stemAudioBytes: stemAudioBytes,
      errorCode: (body['errorCode'] as String?)?.trim(),
      errorMessage: (body['errorMessage'] as String?)?.trim(),
    );
  }

  Future<Map<String, dynamic>> _sendJson({
    required String method,
    required Uri uri,
    Map<String, Object?>? payload,
  }) async {
    final urlProblem = UrlSafety.validateOutboundUrl(
      uri.toString(),
      allowHttp: true,
      allowPrivateNetwork: true,
    );
    if (urlProblem != null) {
      throw const ServiceUnavailableException(
        'Configured AI Studio provider endpoint is not permitted.',
        'studio_provider_blocked',
      );
    }
    try {
      final httpRequest = method == 'GET'
          ? await _httpClient.getUrl(uri).timeout(_timeout)
          : await _httpClient.postUrl(uri).timeout(_timeout);
      httpRequest.followRedirects = false;
      httpRequest.headers.contentType = ContentType.json;
      final token = config.pythonAgentServiceToken.trim();
      if (token.isNotEmpty) {
        httpRequest.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $token',
        );
      }
      if (payload != null) {
        final encodedBytes = utf8.encode(jsonEncode(payload));
        httpRequest.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/json; charset=utf-8',
        );
        httpRequest.contentLength = encodedBytes.length;
        httpRequest.add(encodedBytes);
      }

      final response = await httpRequest.close().timeout(_timeout);
      final rawText = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ServiceUnavailableException(
          'Audio-processing backend returned HTTP ${response.statusCode}.',
          'studio_backend_http_${response.statusCode}',
        );
      }

      final decoded = jsonDecode(rawText);
      if (decoded is! Map<String, dynamic>) {
        throw const ServiceUnavailableException(
          'Audio-processing backend returned a malformed response.',
          'invalid_studio_response',
        );
      }
      final data = decoded['data'];
      return data is Map<String, dynamic> ? data : decoded;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ServiceUnavailableException(
        'Audio-processing backend timed out. Please retry.',
        'studio_backend_timeout',
      );
    } on SocketException {
      throw const ServiceUnavailableException(
        'Could not reach the configured audio-processing backend.',
        'studio_backend_unreachable',
      );
    } on FormatException {
      throw const ServiceUnavailableException(
        'Audio-processing backend returned invalid JSON.',
        'invalid_studio_response',
      );
    }
  }

  String _normalizeStatus(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'queued':
        return 'queued';
      case 'processing':
      case 'processing_audio':
        return 'processing_audio';
      case 'completed':
      case 'succeeded':
        return 'completed';
      case 'failed':
        return 'failed';
      case 'cancelled':
      case 'canceled':
        return 'cancelled';
      default:
        return 'queued';
    }
  }
}
