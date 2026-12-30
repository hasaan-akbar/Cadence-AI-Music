import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../config/app_config.dart';
import '../../../security/circuit_breaker.dart';
import '../../../security/url_safety.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../dto/send_assistant_message_dto.dart';
import '../models/assistant_message_model.dart';
import '../models/mood_activity_profiles.dart';
import '../models/user_preference_context_model.dart';
import 'ai_response_processor.dart';

/// Input payload handed from [AssistantService] to the configured AI provider
/// gateway (Python AI Agent, external LLM API, or catalog-grounded engine).
class AssistantGatewayRequest {
  const AssistantGatewayRequest({
    required this.userId,
    required this.requestId,
    required this.prompt,
    required this.recentMessages,
    required this.catalogCandidates,
    this.conversationId,
    this.idempotencyKey,
    this.playbackContext,
    this.preferenceContext,
  });

  final String userId;
  final String requestId;
  final String prompt;
  final List<AssistantMessageRecord> recentMessages;
  final List<AssistantTrackRecord> catalogCandidates;
  final String? conversationId;
  final String? idempotencyKey;
  final AssistantPlaybackContextDto? playbackContext;
  final UserPreferenceContext? preferenceContext;
}

/// Normalized structured result produced by [AssistantAiGateway].
class AssistantGatewayResult {
  const AssistantGatewayResult({
    required this.replyText,
    required this.intent,
    required this.provider,
    required this.modelVersion,
    this.badgeLabel,
    this.proposal,
    this.stemPreview,
    this.suggestedPrompts = const <String>[],
  });

  final String replyText;
  final String intent;
  final String provider;
  final String modelVersion;
  final String? badgeLabel;
  final AssistantProposalRecord? proposal;
  final AssistantStemPreviewRecord? stemPreview;
  final List<String> suggestedPrompts;
}

/// Abstraction over the server-side AI backend / LLM provider so business logic
/// can be verified deterministically in tests while connecting to the real
/// configured AI service in production (SRS §4.3, §6.5, NFR-MAINT-02).
abstract interface class AssistantAiGateway {
  String get activeProvider;
  String get activeModel;
  bool get isExternalConfigured;

  Future<AssistantGatewayResult> generateReply(AssistantGatewayRequest request);
}

/// Production server-side gateway connecting to the configured Python AI Agent
/// (`AI_AGENT_BASE_URL`), Gemini (`AI_API_KEY` + `AI_PROVIDER=gemini`), or
/// OpenAI-compatible endpoint (`AI_API_KEY`), with an honest catalog-grounded
/// fallback engine when no external provider credentials are configured.
class ConfiguredAssistantAiGateway implements AssistantAiGateway {
  ConfiguredAssistantAiGateway({
    required this.config,
    HttpClient? httpClient,
    CircuitBreaker? circuitBreaker,
    this.fallbackToCatalogOnOutage = true,
    this.maxTransientRetries = 0,
    this.responseProcessor = const AiResponseProcessor(),
  }) : _ownsHttpClient = httpClient == null,
       _circuitBreaker = circuitBreaker ?? CircuitBreaker(),
       _httpClient =
           httpClient ??
           (HttpClient()
             ..connectionTimeout = Duration(
               seconds: config.timeoutSeconds.clamp(5, 60),
             ));

  final AiProviderConfig config;
  final bool _ownsHttpClient;
  final HttpClient _httpClient;
  final CircuitBreaker _circuitBreaker;
  final bool fallbackToCatalogOnOutage;
  final int maxTransientRetries;
  final AiResponseProcessor responseProcessor;

  @override
  String get activeProvider => config.resolvedProvider;

  @override
  String get activeModel => config.resolvedModel;

  @override
  bool get isExternalConfigured => config.isExternalConfigured;

  /// Sanitized availability summary safe for health endpoints and diagnostics.
  Map<String, Object?> availabilityStatus() => <String, Object?>{
    'provider': activeProvider,
    'externalConfigured': isExternalConfigured,
    'circuit': _circuitBreaker.toStatusJson(),
  };

  /// Releases the internally owned [HttpClient] on server shutdown.
  void close({bool force = false}) {
    if (_ownsHttpClient) {
      _httpClient.close(force: force);
    }
  }

  Duration get _timeout =>
      Duration(seconds: config.timeoutSeconds.clamp(5, 60));

  @override
  Future<AssistantGatewayResult> generateReply(
    AssistantGatewayRequest request,
  ) async {
    if (activeProvider == 'catalog_assistant') {
      return _buildCatalogGroundedReply(request);
    }
    if (!_circuitBreaker.allowRequest()) {
      if (fallbackToCatalogOnOutage) {
        return _buildCatalogGroundedReply(request);
      }
      throw const ServiceUnavailableException(
        'The AI assistant provider is temporarily paused due to repeated outages. Please try again shortly.',
        'ai_circuit_open',
      );
    }
    try {
      final AssistantGatewayResult result;
      switch (activeProvider) {
        case 'python_agent':
          result = await _callPythonAgent(request);
        case 'gemini':
          result = await _callGemini(request);
        case 'openai':
          result = await _callOpenAiCompatible(request);
        default:
          return _buildCatalogGroundedReply(request);
      }
      _circuitBreaker.recordSuccess();
      return result;
    } on ServiceUnavailableException {
      _circuitBreaker.recordFailure();
      if (fallbackToCatalogOnOutage) {
        return _buildCatalogGroundedReply(request);
      }
      rethrow;
    }
  }

  Future<AssistantGatewayResult> _callPythonAgent(
    AssistantGatewayRequest request,
  ) async {
    final base = config.pythonAgentBaseUrl.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final uri = Uri.parse('$base/v1/agent/messages');
    final payload = <String, Object?>{
      'requestId': request.requestId,
      'userId': request.userId,
      if (request.conversationId != null)
        'conversationId': request.conversationId,
      if (request.idempotencyKey != null)
        'idempotencyKey': request.idempotencyKey,
      'prompt': request.prompt,
      if (request.playbackContext != null)
        'playbackContext': request.playbackContext!.toJson(),
      if (request.preferenceContext != null)
        'userPreferenceContext': request.preferenceContext!
            .toSanitizedPromptContext(),
      'recentMessages': _tailMessages(request.recentMessages, 10)
          .map((m) => <String, Object?>{'role': m.role, 'content': m.content})
          .toList(growable: false),
      'catalogCandidates': request.catalogCandidates
          .map((t) => t.toJson())
          .toList(growable: false),
    };

    final headers = <String, String>{
      HttpHeaders.contentTypeHeader: 'application/json',
      HttpHeaders.acceptHeader: 'application/json',
      if (config.pythonAgentServiceToken.trim().isNotEmpty)
        HttpHeaders.authorizationHeader:
            'Bearer ${config.pythonAgentServiceToken.trim()}',
    };

    final json = await _postJson(uri, headers: headers, body: payload);
    final data = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : json;
    return responseProcessor.normalizeStructuredOutput(
      data,
      candidates: request.catalogCandidates,
      provider: 'python_agent',
      modelVersion: (data['modelVersion'] as String?) ?? config.resolvedModel,
    );
  }

  Future<AssistantGatewayResult> _callGemini(
    AssistantGatewayRequest request,
  ) async {
    final model = config.resolvedModel;
    final base = config.apiBaseUrl.trim().isNotEmpty
        ? config.apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '')
        : 'https://generativelanguage.googleapis.com/v1beta';
    final uri = Uri.parse('$base/models/$model:generateContent');

    final contents = <Map<String, Object?>>[
      for (final msg in _tailMessages(request.recentMessages, 8))
        <String, Object?>{
          'role': msg.isUser ? 'user' : 'model',
          'parts': <Map<String, Object?>>[
            <String, Object?>{'text': msg.content},
          ],
        },
      <String, Object?>{
        'role': 'user',
        'parts': <Map<String, Object?>>[
          <String, Object?>{'text': _buildUserTurnWithContext(request)},
        ],
      },
    ];

    final payload = <String, Object?>{
      'systemInstruction': <String, Object?>{
        'parts': <Map<String, Object?>>[
          <String, Object?>{'text': _systemPrompt},
        ],
      },
      'contents': contents,
      'generationConfig': <String, Object?>{
        'temperature': 0.4,
        'maxOutputTokens': 700,
        'responseMimeType': 'application/json',
      },
    };

    final headers = <String, String>{
      HttpHeaders.contentTypeHeader: 'application/json',
      HttpHeaders.acceptHeader: 'application/json',
      'x-goog-api-key': config.apiKey.trim(),
    };

    final response = await _postJson(uri, headers: headers, body: payload);
    final candidates = response['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const ServiceUnavailableException(
        'The AI provider returned an empty response. Please try again.',
        'ai_empty_response',
      );
    }
    final first = candidates.first;
    final content = first is Map ? first['content'] : null;
    final parts = content is Map ? content['parts'] : null;
    final rawText = (parts is List && parts.isNotEmpty && parts.first is Map)
        ? ((parts.first as Map)['text'] as String? ?? '')
        : '';

    return responseProcessor.parseRawLlmOutput(
      rawText,
      candidates: request.catalogCandidates,
      provider: 'gemini',
      modelVersion: model,
    );
  }

  Future<AssistantGatewayResult> _callOpenAiCompatible(
    AssistantGatewayRequest request,
  ) async {
    final model = config.resolvedModel;
    final base = config.apiBaseUrl.trim().isNotEmpty
        ? config.apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '')
        : 'https://api.openai.com/v1';
    final uri = Uri.parse('$base/chat/completions');

    final messages = <Map<String, Object?>>[
      <String, Object?>{'role': 'system', 'content': _systemPrompt},
      for (final msg in _tailMessages(request.recentMessages, 8))
        <String, Object?>{
          'role': msg.isUser ? 'user' : 'assistant',
          'content': msg.content,
        },
      <String, Object?>{
        'role': 'user',
        'content': _buildUserTurnWithContext(request),
      },
    ];

    final payload = <String, Object?>{
      'model': model,
      'temperature': 0.4,
      'max_tokens': 1200,
      'response_format': <String, Object?>{'type': 'json_object'},
      'messages': messages,
    };

    final headers = <String, String>{
      HttpHeaders.contentTypeHeader: 'application/json',
      HttpHeaders.acceptHeader: 'application/json',
      HttpHeaders.authorizationHeader: 'Bearer ${config.apiKey.trim()}',
    };

    final response = await _postJson(uri, headers: headers, body: payload);
    final choices = response['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const ServiceUnavailableException(
        'The AI provider returned an empty response. Please try again.',
        'ai_empty_response',
      );
    }
    final first = choices.first;
    final message = first is Map ? first['message'] : null;
    final rawText = message is Map ? (message['content'] as String? ?? '') : '';

    return responseProcessor.parseRawLlmOutput(
      rawText,
      candidates: request.catalogCandidates,
      provider: 'openai',
      modelVersion: model,
    );
  }

  static Iterable<AssistantMessageRecord> _tailMessages(
    List<AssistantMessageRecord> messages,
    int maxCount,
  ) {
    if (messages.length <= maxCount) return messages;
    return messages.sublist(messages.length - maxCount);
  }

  Future<Map<String, dynamic>> _postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) async {
    final urlProblem = UrlSafety.validateOutboundUrl(
      uri.toString(),
      allowHttp: true,
      allowPrivateNetwork: true,
    );
    if (urlProblem != null) {
      throw const ServiceUnavailableException(
        'Configured AI provider endpoint is not permitted.',
        'ai_provider_blocked',
      );
    }

    // Encode outbound JSON strictly as UTF-8 bytes. Dart's HttpClientRequest
    // defaults to Latin-1 when `req.write(String)` is called without an
    // explicit UTF-8 charset, which throws ArgumentError on smart quotes,
    // em-dashes, non-breaking hyphens, emojis, or non-Latin scripts in
    // conversation history or user prompts.
    final encodedBytes = utf8.encode(jsonEncode(body));
    final maxAttempts = (maxTransientRetries < 0 ? 0 : maxTransientRetries) + 1;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final req = await _httpClient.postUrl(uri).timeout(_timeout);
        req.followRedirects = false;
        headers.forEach(req.headers.set);
        req.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/json; charset=utf-8',
        );
        req.contentLength = encodedBytes.length;
        req.add(encodedBytes);

        final res = await req.close().timeout(_timeout);
        final raw = await res.transform(utf8.decoder).join().timeout(_timeout);

        if (res.statusCode == 429) {
          throw const TooManyRequestsException(
            'AI provider rate limit reached. Please wait a moment and retry.',
          );
        }
        if (res.statusCode == 401 || res.statusCode == 403) {
          throw const ServiceUnavailableException(
            'The AI assistant provider credentials are invalid or unauthorized.',
            'ai_invalid_credentials',
          );
        }
        if (res.statusCode >= 500 &&
            res.statusCode < 600 &&
            attempt < maxAttempts) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          continue;
        }
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw const ServiceUnavailableException(
            'The AI assistant provider could not complete your request right now. Please try again.',
            'ai_provider_error',
          );
        }
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic>) {
          throw const ServiceUnavailableException(
            'The AI assistant returned an unreadable response. Please retry.',
            'ai_invalid_response',
          );
        }
        return decoded;
      } on ApiException {
        rethrow;
      } on TimeoutException {
        if (attempt < maxAttempts) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          continue;
        }
        throw const ServiceUnavailableException(
          'The AI assistant timed out while generating a response. Please retry.',
          'ai_timeout',
        );
      } on SocketException {
        if (attempt < maxAttempts) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          continue;
        }
        throw const ServiceUnavailableException(
          'Unable to reach the configured AI assistant service right now.',
          'ai_unreachable',
        );
      } on TlsException {
        throw const ServiceUnavailableException(
          'Secure connection to the configured AI assistant service failed.',
          'ai_tls_error',
        );
      } on HttpException {
        if (attempt < maxAttempts) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          continue;
        }
        throw const ServiceUnavailableException(
          'Connection to the configured AI assistant service was interrupted.',
          'ai_http_error',
        );
      } on FormatException {
        throw const ServiceUnavailableException(
          'The AI assistant returned malformed data. Please try again.',
          'ai_invalid_response',
        );
      }
    }

    throw const ServiceUnavailableException(
      'The AI assistant provider could not complete your request right now. Please try again.',
      'ai_provider_error',
    );
  }

  /// Deterministic, honest catalog-grounded assistant used when no external
  /// Python AI Agent or LLM API key is configured in backend `.env`.
  AssistantGatewayResult _buildCatalogGroundedReply(
    AssistantGatewayRequest request,
  ) {
    final prompt = request.prompt.trim();
    final lower = prompt.toLowerCase();
    final tracks = request.catalogCandidates;
    final ctx = request.playbackContext;
    final activeTrackTitle = ctx?.activeTrackTitle;
    final activeArtist = ctx?.activeArtistName;

    // 0. Context-aware queries about currently playing track, saved playlists,
    //    favorites, local music, or online music (Phase 7.2 — strictly honest).
    final contextReply = _tryBuildContextAwareReply(
      lower: lower,
      ctx: ctx,
      tracks: tracks,
      preferenceContext: request.preferenceContext,
    );
    if (contextReply != null) {
      return contextReply;
    }

    // 1. Stem / mix / EQ requests -> honest preview-only card (SRS Screen 01, FR-AI-03, FR-STUDIO-03)
    if (_matchesAny(lower, const <String>[
      'stem',
      'vocal',
      'drum',
      'drums',
      'bass',
      'kick',
      'synth',
      'isolate',
      'mute',
      'strip',
      'punchy',
      'eq',
    ])) {
      final muteVocals = _matchesAny(lower, const <String>[
        'strip vocal',
        'mute vocal',
        'remove vocal',
        'no vocal',
        'instrumental',
      ]);
      final boostDrums = _matchesAny(lower, const <String>[
        'drum',
        'kick',
        'punchy',
      ]);
      final boostBass = lower.contains('bass');
      final isolateSynths = _matchesAny(lower, const <String>[
        'synth',
        'oberheim',
        'modular',
        'pad',
      ]);

      final targetLabel = activeTrackTitle != null
          ? ' for "$activeTrackTitle"'
          : '';
      final stems = <AssistantStemControlRecord>[
        AssistantStemControlRecord(
          name: 'Drums',
          label: boostDrums ? 'Drums +3.0dB' : 'Drums 0dB',
          status: boostDrums ? 'boosted' : 'neutral',
        ),
        AssistantStemControlRecord(
          name: 'Bass',
          label: boostBass ? 'Bass +2.5dB' : 'Bass 0dB',
          status: boostBass ? 'boosted' : 'neutral',
        ),
        AssistantStemControlRecord(
          name: 'Synths',
          label: isolateSynths ? 'Synths +2.0dB' : 'Synths -1.0dB',
          status: isolateSynths ? 'boosted' : 'attenuated',
        ),
        AssistantStemControlRecord(
          name: 'Vocals',
          label: muteVocals ? 'Vocals MUTED' : 'Vocals 0dB',
          status: muteVocals ? 'muted' : 'neutral',
        ),
      ];

      return AssistantGatewayResult(
        replyText:
            'Prepared a suggested stem balance preview$targetLabel. Real-time stem separation is not active for this track, so no audio has been modified—review the preview settings below or open Stem Isolation when using a licensed stem-capable track.',
        intent: 'stem_preview',
        badgeLabel: 'Stem Preview',
        stemPreview: AssistantStemPreviewRecord(
          notice: 'Preview only — live stem processing requires a licensed stem-capable audio source.',
          isPreviewOnly: true,
          stems: stems,
        ),
        suggestedPrompts: const <String>[
          'Build a late-night focus playlist',
          'Find similar tracks to what is playing',
          'Recommend upbeat workout songs',
          'Explain how Cadence lyrics transliteration works',
        ],
        provider: 'catalog_assistant',
        modelVersion: config.resolvedModel,
      );
    }

    // 2. Lyrics / transliteration / explanation questions
    if (_matchesAny(lower, const <String>[
      'lyric',
      'transliterat',
      'roman',
      'urdu',
      'hindi',
      'punjabi',
      'explain',
      'what is',
      'how does',
    ])) {
      final trackNote = activeTrackTitle != null
          ? ' For "$activeTrackTitle"${activeArtist != null ? " by $activeArtist" : ""}, you can open Synchronized Lyrics directly from the player to view source script, Roman transliteration, or save your own personal edits.'
          : ' Open Synchronized Lyrics from any playing track to view Roman transliteration (keeping original pronunciation instead of silently translating) and save personal lyric edits without overwriting the original.';
      return AssistantGatewayResult(
        replyText:
            'Cadence AI supports English as well as Roman-script transliteration for Hindi, Urdu, and Punjabi tracks.$trackNote',
        intent: 'music_info',
        badgeLabel: 'Music Guide',
        suggestedPrompts: const <String>[
          'Create a calm acoustic study playlist',
          'Recommend ambient electronic tracks',
          'Suggest tracks similar to my current song',
          'Build a 30-minute workout mix',
        ],
        provider: 'catalog_assistant',
        modelVersion: config.resolvedModel,
      );
    }

    // 3. Mood-based, artist/genre discovery, song discovery, or playlist proposal
    final isArtistDiscovery = _matchesAny(lower, const <String>[
      'artist',
      'artists',
      'singer',
      'band',
      'musician',
      'who sings',
      'more from',
      'more by',
    ]);
    final isGenreDiscovery = _matchesAny(lower, const <String>[
      'genre',
      'genres',
      'style',
      'ambient',
      'lo-fi',
      'lofi',
      'techno',
      'synth',
      'acoustic',
      'jazz',
      'rock',
      'pop',
      'electronic',
      'classical',
      'sufi',
      'indie',
      'hip-hop',
      'hip hop',
    ]);
    final detectedMoodActivity = MoodActivityProfiles.detectFromPrompt(prompt);
    final isMoodRequest =
        detectedMoodActivity.mood != null ||
        detectedMoodActivity.activity != null ||
        _matchesAny(lower, const <String>[
          'mood',
          'vibe',
          'feeling',
          'stressed',
          'concentration',
          'workout',
          'gym',
          'focus',
          'study',
          'chill',
          'relax',
          'calm',
          'sleep',
          'night',
          'happy',
          'sad',
          'energetic',
          'upbeat',
          'party',
          'melancholy',
          'drive',
        ]);
    final isPlaylistRequest =
        isArtistDiscovery ||
        isGenreDiscovery ||
        isMoodRequest ||
        _matchesAny(lower, const <String>[
          'playlist',
          'mix',
          'arc',
          'transition',
          'queue',
          'minutes',
          'recommend',
          'similar',
          'suggest',
          'find',
          'discover',
          'songs',
          'tracks',
          'music',
          'bpm',
        ]);

    if (isPlaylistRequest) {
      if (tracks.isEmpty) {
        return AssistantGatewayResult(
          replyText:
              'I could not find matching tracks in the current Cadence catalogue for "$prompt". Try asking for a broader genre, mood, or artist name so I can assemble a proposal for you.',
          intent: 'clarification',
          badgeLabel: 'Clarification',
          suggestedPrompts: const <String>[
            'Show trending catalogue tracks',
            'Recommend relaxing evening music',
            'Find ambient or lo-fi tracks',
            'Create a short focus playlist',
          ],
          provider: 'catalog_assistant',
          modelVersion: config.resolvedModel,
        );
      }

      final durationSum = AiResponseProcessor.computeTotalDuration(tracks);
      final title = _deriveProposalTitle(prompt, tracks);
      final bpmValues = tracks
          .map((t) => t.bpm)
          .whereType<int>()
          .toList(growable: false);
      final bpmSummary = bpmValues.length >= 2
          ? ' spanning ${bpmValues.reduce((a, b) => a < b ? a : b)}–${bpmValues.reduce((a, b) => a > b ? a : b)} BPM'
          : (bpmValues.length == 1 ? ' around ${bpmValues.first} BPM' : '');

      final bool explicitPlaylist =
          lower.contains('playlist') ||
          lower.contains('mix') ||
          lower.contains('arc');
      final String intent;
      final String badgeLabel;
      final String categoryLabel;
      final String replyLead;

      if (explicitPlaylist) {
        intent = 'playlist_proposal';
        badgeLabel = 'Playlist Proposal';
        categoryLabel = 'Playlist Proposal';
        replyLead =
            'I assembled a playlist proposal with ${tracks.length} catalogue ${tracks.length == 1 ? "track" : "tracks"}';
      } else if (isArtistDiscovery) {
        intent = 'track_recommendation';
        badgeLabel = 'Artist Discovery';
        categoryLabel = 'Artist Discovery';
        final artistNames = tracks
            .map((t) => t.artistName)
            .toSet()
            .take(3)
            .join(', ');
        replyLead =
            'Here are ${tracks.length} catalogue ${tracks.length == 1 ? "track" : "tracks"} featuring $artistNames';
      } else if (isMoodRequest) {
        intent = 'track_recommendation';
        final detectedLabel =
            detectedMoodActivity.mood?.label ??
            detectedMoodActivity.activity?.label;
        badgeLabel = 'Mood Match';
        categoryLabel = detectedLabel != null
            ? '$detectedLabel Match'
            : 'Mood Match';
        replyLead =
            detectedMoodActivity.mood != null &&
                detectedMoodActivity.activity != null
            ? 'Here are ${tracks.length} ${detectedMoodActivity.mood!.label.toLowerCase()} tracks tailored for ${detectedMoodActivity.activity!.label.toLowerCase()}'
            : (detectedLabel != null
                  ? 'Here are ${tracks.length} tracks curated for $detectedLabel'
                  : 'Here are ${tracks.length} tracks suited to that mood');
      } else if (isGenreDiscovery) {
        intent = 'track_recommendation';
        badgeLabel = 'Genre Discovery';
        categoryLabel = 'Genre Discovery';
        replyLead =
            'Here are ${tracks.length} matching genre ${tracks.length == 1 ? "track" : "tracks"} from the Cadence catalogue';
      } else {
        intent = 'track_recommendation';
        badgeLabel = 'Catalogue Match';
        categoryLabel = 'Catalogue Match';
        replyLead =
            'I found ${tracks.length} catalogue ${tracks.length == 1 ? "track" : "tracks"} for your request';
      }

      final proposal = AssistantProposalRecord(
        title: title,
        subtitle:
            'Proposed from ${tracks.length} catalogue ${tracks.length == 1 ? "track" : "tracks"}$bpmSummary',
        categoryLabel: categoryLabel,
        tracks: tracks,
        totalDurationSeconds: durationSum.totalSeconds,
        hasApproximateDuration: durationSum.hasApproximate,
      );

      final durationText = _formatDuration(durationSum.totalSeconds);
      return AssistantGatewayResult(
        replyText:
            '$replyLead ($durationText${durationSum.hasApproximate ? " approx." : ""})$bpmSummary. Preview any track below, then confirm whether you want to load it into your queue or save it as a playlist.',
        intent: intent,
        badgeLabel: badgeLabel,
        proposal: proposal,
        suggestedPrompts: const <String>[
          'Make it slower for late-night focus',
          'Suggest a higher-energy workout mix',
          'Discover more artists like this',
          'Show what is in my library',
        ],
        provider: 'catalog_assistant',
        modelVersion: config.resolvedModel,
      );
    }

    // 4. Ambiguous / very short prompt -> polite clarification (SRS FR-AI-01)
    if (prompt.split(RegExp(r'\s+')).length <= 2) {
      return AssistantGatewayResult(
        replyText: 'Could you share a bit more about what you want to hear—such as a mood (focus, chill, workout), genre, tempo, or an artist? I can recommend catalogue tracks or propose a playlist for your approval.',
        intent: 'clarification',
        badgeLabel: 'Clarification',
        suggestedPrompts: const <String>[
          'Create a late-night ambient focus playlist',
          'Recommend tracks similar to my current song',
          'Build an energetic workout mix',
          'Explain Roman lyrics transliteration',
        ],
        provider: 'catalog_assistant',
        modelVersion: config.resolvedModel,
      );
    }

    // 5. General music conversation grounded with catalog suggestions if available
    if (tracks.isNotEmpty) {
      final durationSum = _computeTotalDuration(tracks);
      return AssistantGatewayResult(
        replyText:
            'Here are ${tracks.length} tracks from the Cadence catalogue related to your request. You can preview them below and confirm before loading your queue or saving as a playlist.',
        intent: 'track_recommendation',
        badgeLabel: 'Catalogue Match',
        proposal: AssistantProposalRecord(
          title: _deriveProposalTitle(prompt, tracks),
          subtitle: 'Matched from Cadence catalogue',
          categoryLabel: 'Catalogue Match',
          tracks: tracks,
          totalDurationSeconds: durationSum.totalSeconds,
          hasApproximateDuration: durationSum.hasApproximate,
        ),
        suggestedPrompts: _defaultFollowUpPrompts,
        provider: 'catalog_assistant',
        modelVersion: config.resolvedModel,
      );
    }

    return AssistantGatewayResult(
      replyText: 'I can help you discover tracks from the Cadence catalogue, propose playlists for your confirmation, answer music questions, and explain lyrics modes. Tell me a mood, genre, or artist to get started.',
      intent: 'general',
      badgeLabel: 'Music Assistant',
      suggestedPrompts: _defaultFollowUpPrompts,
      provider: 'catalog_assistant',
      modelVersion: config.resolvedModel,
    );
  }

  static ({int totalSeconds, bool hasApproximate}) _computeTotalDuration(
    List<AssistantTrackRecord> tracks,
  ) {
    var total = 0;
    var hasApproximate = false;
    for (final track in tracks) {
      if (track.durationSeconds > 0) {
        total += track.durationSeconds;
      } else {
        hasApproximate = true;
      }
    }
    return (totalSeconds: total, hasApproximate: hasApproximate);
  }

  static String _formatDuration(int totalSeconds) {
    if (totalSeconds <= 0) return '0:00';
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  static String _deriveProposalTitle(
    String prompt,
    List<AssistantTrackRecord> tracks,
  ) {
    final lower = prompt.toLowerCase();
    if (lower.contains('focus') || lower.contains('study')) {
      return 'Deep Focus Session';
    }
    if (lower.contains('workout') ||
        lower.contains('gym') ||
        lower.contains('surge')) {
      return 'High-Energy Workout Mix';
    }
    if (lower.contains('ambient') &&
        (lower.contains('lo-fi') || lower.contains('lofi'))) {
      return 'Ambient → Lo-Fi Transition';
    }
    if (lower.contains('night') ||
        lower.contains('sleep') ||
        lower.contains('chill')) {
      return 'Late-Night Drift';
    }
    if (lower.contains('acoustic')) {
      return 'Warm Acoustic Selection';
    }
    if (tracks.isNotEmpty && tracks.first.genres.isNotEmpty) {
      return '${tracks.first.genres.first} Curated Mix';
    }
    return 'Cadence AI Playlist Proposal';
  }

  static bool _matchesAny(String text, List<String> needles) {
    for (final needle in needles) {
      if (text.contains(needle)) return true;
    }
    return false;
  }

  AssistantGatewayResult? _tryBuildContextAwareReply({
    required String lower,
    required AssistantPlaybackContextDto? ctx,
    required List<AssistantTrackRecord> tracks,
    required UserPreferenceContext? preferenceContext,
  }) {
    final isRecommendationLikeQuery = _matchesAny(lower, const <String>[
      'recommend',
      'suggest',
      'similar',
      'like my',
      'find',
      'discover',
    ]);

    // A. Currently playing song / artist query
    if (!isRecommendationLikeQuery &&
        _matchesAny(lower, const <String>[
          'what is playing',
          "what's playing",
          'currently playing',
          'current song',
          'current track',
          'current artist',
          'what am i listening to',
        ])) {
      if (ctx?.activeTrackTitle != null &&
          ctx!.activeTrackTitle!.trim().isNotEmpty) {
        final artistPart = ctx.activeArtistName != null
            ? ' by ${ctx.activeArtistName}'
            : '';
        final albumPart = ctx.activeAlbumTitle != null
            ? ' from "${ctx.activeAlbumTitle}"'
            : '';
        final statusPart = ctx.playbackStatus != null
            ? ' (status: ${ctx.playbackStatus})'
            : '';
        return AssistantGatewayResult(
          replyText:
              'You are currently listening to "${ctx.activeTrackTitle}"$artistPart$albumPart$statusPart. Ask me for similar tracks or a mood playlist inspired by this song.',
          intent: 'music_info',
          badgeLabel: 'Now Playing',
          suggestedPrompts: const <String>[
            'Recommend tracks similar to what I am playing',
            'Build a playlist around this artist',
            'Show my saved playlists',
            'What are my favorite tracks?',
          ],
          provider: 'catalog_assistant',
          modelVersion: config.resolvedModel,
        );
      }
      return AssistantGatewayResult(
        replyText: 'No track is currently active in the player. Start playing any local or online song, or ask me to recommend tracks from the catalogue.',
        intent: 'music_info',
        badgeLabel: 'Now Playing',
        suggestedPrompts: const <String>[
          'Recommend relaxing ambient tracks',
          'Show what is in my library',
          'Build an upbeat workout mix',
        ],
        provider: 'catalog_assistant',
        modelVersion: config.resolvedModel,
      );
    }

    // B. User's saved playlists query
    if (_matchesAny(lower, const <String>[
      'my playlist',
      'my playlists',
      'saved playlist',
      'saved playlists',
      'list playlists',
    ])) {
      final playlists = ctx?.savedPlaylistNames ?? const <String>[];
      if (playlists.isNotEmpty) {
        final summary = playlists.take(8).join(', ');
        return AssistantGatewayResult(
          replyText:
              'I can see ${playlists.length} saved ${playlists.length == 1 ? "playlist" : "playlists"} in your current session: $summary. Would you like me to propose a new playlist or suggest tracks to complement one of them?',
          intent: 'music_info',
          badgeLabel: 'Your Playlists',
          suggestedPrompts: const <String>[
            'Create a late-night focus playlist',
            'Recommend tracks for a workout playlist',
            'What are my favorite tracks?',
          ],
          provider: 'catalog_assistant',
          modelVersion: config.resolvedModel,
        );
      }
      return AssistantGatewayResult(
        replyText: 'No saved playlists are currently loaded in this session. Open your Playlists tab to refresh them, or ask me to propose a new playlist you can review and save.',
        intent: 'music_info',
        badgeLabel: 'Your Playlists',
        suggestedPrompts: const <String>[
          'Create a calm acoustic study playlist',
          'Build an energetic workout mix',
          'Show what is in my library',
        ],
        provider: 'catalog_assistant',
        modelVersion: config.resolvedModel,
      );
    }

    // C. User's favorite / liked tracks query (only when asking to list/show them,
    //    not when asking to recommend songs *like* their favorites)
    if (!isRecommendationLikeQuery &&
        _matchesAny(lower, const <String>[
          'my favorite',
          'my favourites',
          'favorite tracks',
          'favorite songs',
          'liked songs',
          'liked tracks',
        ])) {
      final favorites = ctx?.favoriteTrackSamples ?? const <String>[];
      if (favorites.isNotEmpty) {
        final summary = favorites.take(6).join(', ');
        return AssistantGatewayResult(
          replyText:
              'Here are favorite tracks currently available in your session: $summary. Ask me to find similar songs or build a playlist inspired by your favorites.',
          intent: 'music_info',
          badgeLabel: 'Your Favorites',
          suggestedPrompts: const <String>[
            'Recommend tracks similar to my favorites',
            'Build a playlist from my taste',
            'Show my saved playlists',
          ],
          provider: 'catalog_assistant',
          modelVersion: config.resolvedModel,
        );
      }
      return AssistantGatewayResult(
        replyText: 'No favorite tracks are currently loaded in your session. Like songs in your library or local music to personalize recommendations.',
        intent: 'music_info',
        badgeLabel: 'Your Favorites',
        suggestedPrompts: const <String>[
          'Recommend ambient or lo-fi tracks',
          'Discover trending music',
          'Show what is in my library',
        ],
        provider: 'catalog_assistant',
        modelVersion: config.resolvedModel,
      );
    }

    // D. Local music / online music / general library query
    if (_matchesAny(lower, const <String>[
      'my library',
      'in my library',
      'local music',
      'local songs',
      'local tracks',
      'online music',
      'available music',
    ])) {
      final parts = <String>[];
      if (ctx?.localTrackCount != null && ctx!.localTrackCount! > 0) {
        final sampleText = ctx.localTrackSamples.isNotEmpty
            ? ' (including ${ctx.localTrackSamples.take(3).join(", ")})'
            : '';
        parts.add(
          '${ctx.localTrackCount} local ${ctx.localTrackCount == 1 ? "track" : "tracks"}$sampleText',
        );
      }
      if (ctx?.onlineTrackCount != null && ctx!.onlineTrackCount! > 0) {
        final genreText = ctx.onlineGenres.isNotEmpty
            ? ' across genres like ${ctx.onlineGenres.take(4).join(", ")}'
            : '';
        parts.add(
          '${ctx.onlineTrackCount} online discovery ${ctx.onlineTrackCount == 1 ? "track" : "tracks"}$genreText',
        );
      }
      if (ctx?.savedPlaylistNames.isNotEmpty == true) {
        parts.add(
          '${ctx!.savedPlaylistNames.length} saved ${ctx.savedPlaylistNames.length == 1 ? "playlist" : "playlists"}',
        );
      }
      if (ctx?.favoriteTrackSamples.isNotEmpty == true) {
        parts.add(
          '${ctx!.favoriteTrackSamples.length} loaded favorite ${ctx.favoriteTrackSamples.length == 1 ? "track" : "tracks"}',
        );
      }

      if (parts.isEmpty) {
        return AssistantGatewayResult(
          replyText: 'No local tracks, online discovery feed, or saved playlists are loaded in your current session context yet. Open your Library or Online Music tab to sync them, or ask me to search the Cadence catalogue.',
          intent: 'music_info',
          badgeLabel: 'Music Library',
          suggestedPrompts: const <String>[
            'Recommend relaxing evening music',
            'Find ambient or lo-fi tracks',
            'Build an upbeat workout mix',
          ],
          provider: 'catalog_assistant',
          modelVersion: config.resolvedModel,
        );
      }

      final prefNote =
          (preferenceContext != null &&
              preferenceContext.canPersonalize &&
              preferenceContext.effectiveGenres.isNotEmpty)
          ? ' Your preferred genres include ${preferenceContext.effectiveGenres.take(4).join(", ")}.'
          : '';
      return AssistantGatewayResult(
        replyText:
            'In your current Cadence session I can see ${parts.join("; ")}.$prefNote Tell me a mood, genre, or artist and I can recommend matching tracks for you to preview.',
        intent: 'music_info',
        badgeLabel: 'Music Library',
        suggestedPrompts: const <String>[
          'Recommend tracks matching my taste',
          'Create a late-night focus playlist',
          'What is currently playing?',
        ],
        provider: 'catalog_assistant',
        modelVersion: config.resolvedModel,
      );
    }

    return null;
  }

  static String _buildUserTurnWithContext(AssistantGatewayRequest request) {
    final buffer = StringBuffer()..writeln('User request: ${request.prompt}');
    final ctx = request.playbackContext;
    if (ctx != null) {
      if (ctx.activeTrackTitle != null) {
        buffer.writeln(
          'Currently playing: ${ctx.activeTrackTitle}'
          '${ctx.activeArtistName != null ? " by ${ctx.activeArtistName}" : ""}'
          '${ctx.playbackStatus != null ? " (${ctx.playbackStatus})" : ""}',
        );
      }
      if (ctx.localTrackCount != null && ctx.localTrackCount! > 0) {
        buffer.writeln(
          'Local music available: ${ctx.localTrackCount} tracks'
          '${ctx.localTrackSamples.isNotEmpty ? " (${ctx.localTrackSamples.take(4).join("; ")})" : ""}',
        );
      }
      if (ctx.onlineTrackCount != null && ctx.onlineTrackCount! > 0) {
        buffer.writeln(
          'Online discovery loaded: ${ctx.onlineTrackCount} tracks'
          '${ctx.onlineGenres.isNotEmpty ? " | genres: ${ctx.onlineGenres.take(5).join(", ")}" : ""}',
        );
      }
      if (ctx.savedPlaylistNames.isNotEmpty) {
        buffer.writeln(
          'User saved playlists: ${ctx.savedPlaylistNames.take(8).join(", ")}',
        );
      }
      if (ctx.favoriteTrackSamples.isNotEmpty) {
        buffer.writeln(
          'User favorite tracks: ${ctx.favoriteTrackSamples.take(6).join("; ")}',
        );
      }
    }
    final prefs = request.preferenceContext;
    if (prefs != null && prefs.canPersonalize) {
      if (prefs.effectiveGenres.isNotEmpty) {
        buffer.writeln(
          'User preferred genres: ${prefs.effectiveGenres.join(", ")}',
        );
      }
      if (prefs.preferredLanguage.isNotEmpty) {
        buffer.writeln('User preferred language: ${prefs.preferredLanguage}');
      }
    }
    if (request.catalogCandidates.isNotEmpty) {
      buffer.writeln(
        'Verified catalog tracks you may recommend (use exact trackId values only):',
      );
      for (final track in request.catalogCandidates) {
        buffer.writeln(
          '- trackId=${track.trackId} | title=${track.title} | artist=${track.artistName} '
          '| durationSeconds=${track.durationSeconds}'
          '${track.bpm != null ? " | bpm=${track.bpm}" : ""}'
          '${track.genres.isNotEmpty ? " | genres=${track.genres.join(', ')}" : ""}',
        );
      }
    } else {
      buffer.writeln('Verified catalog tracks: none matched.');
    }
    return buffer.toString();
  }

  static const String _systemPrompt = '''
You are Cadence AI Assistant, a knowledgeable, concise music assistant for the Cadence AI streaming app.
Follow these strict rules:
1. Never claim that a track was played, modified, downloaded, queued, or saved; present playlists and recommendations as proposals that require user confirmation.
2. Only recommend tracks from the provided verified catalog tracks list using their exact trackId. Never fabricate track IDs or pretend unsupported stem separation ran on real audio.
3. Return ONLY valid JSON matching:
{
  "replyText": "concise helpful response",
  "intent": "playlist_proposal | track_recommendation | music_info | stem_preview | clarification | general",
  "badgeLabel": "short 2-3 word label",
  "recommendedTrackIds": ["exact_track_id"],
  "proposal": {
    "title": "short title",
    "subtitle": "brief factual subtitle",
    "categoryLabel": "Playlist Proposal",
    "trackIds": ["exact_track_id"]
  },
  "suggestedPrompts": ["short follow-up 1", "short follow-up 2", "short follow-up 3"]
}
Omit "proposal" when not recommending tracks.
''';

  static const List<String> _defaultFollowUpPrompts = <String>[
    'Create a late-night ambient focus playlist',
    'Recommend songs similar to what is playing',
    'Build an energetic workout mix',
    'Explain Roman lyrics transliteration',
  ];
}
