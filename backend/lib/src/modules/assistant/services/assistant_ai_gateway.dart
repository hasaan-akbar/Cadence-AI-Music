import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../config/app_config.dart';
import '../../../security/url_safety.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../dto/send_assistant_message_dto.dart';
import '../models/assistant_message_model.dart';

/// Input payload handed from [AssistantService] to the configured AI provider
/// gateway (Python AI Agent, external LLM API, or catalog-grounded engine).
class AssistantGatewayRequest {
  const AssistantGatewayRequest({
    required this.userId,
    required this.requestId,
    required this.prompt,
    required this.recentMessages,
    required this.catalogCandidates,
    this.idempotencyKey,
    this.playbackContext,
  });

  final String userId;
  final String requestId;
  final String prompt;
  final List<AssistantMessageRecord> recentMessages;
  final List<AssistantTrackRecord> catalogCandidates;
  final String? idempotencyKey;
  final AssistantPlaybackContextDto? playbackContext;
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
  ConfiguredAssistantAiGateway({required this.config, HttpClient? httpClient})
    : _httpClient = httpClient ?? HttpClient();

  final AiProviderConfig config;
  final HttpClient _httpClient;

  @override
  String get activeProvider => config.resolvedProvider;

  @override
  String get activeModel => config.resolvedModel;

  @override
  bool get isExternalConfigured => config.isExternalConfigured;

  Duration get _timeout =>
      Duration(seconds: config.timeoutSeconds.clamp(5, 60));

  @override
  Future<AssistantGatewayResult> generateReply(
    AssistantGatewayRequest request,
  ) async {
    switch (activeProvider) {
      case 'python_agent':
        return _callPythonAgent(request);
      case 'gemini':
        return _callGemini(request);
      case 'openai':
        return _callOpenAiCompatible(request);
      default:
        return _buildCatalogGroundedReply(request);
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
      if (request.idempotencyKey != null)
        'idempotencyKey': request.idempotencyKey,
      'prompt': request.prompt,
      if (request.playbackContext != null)
        'playbackContext': request.playbackContext!.toJson(),
      'recentMessages': request.recentMessages
          .take(10)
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
    return _normalizeStructuredOutput(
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
      for (final msg in request.recentMessages.take(8))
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

    return _parseLlmJsonOutput(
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
      for (final msg in request.recentMessages.take(8))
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
      'max_tokens': 700,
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

    return _parseLlmJsonOutput(
      rawText,
      candidates: request.catalogCandidates,
      provider: 'openai',
      modelVersion: model,
    );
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
    try {
      final req = await _httpClient.postUrl(uri).timeout(_timeout);
      req.followRedirects = false;
      headers.forEach(req.headers.set);
      req.write(jsonEncode(body));
      final res = await req.close().timeout(_timeout);
      final raw = await res.transform(utf8.decoder).join().timeout(_timeout);

      if (res.statusCode == 429) {
        throw const TooManyRequestsException(
          'AI provider rate limit reached. Please wait a moment and retry.',
        );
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
      throw const ServiceUnavailableException(
        'The AI assistant timed out while generating a response. Please retry.',
        'ai_timeout',
      );
    } on SocketException {
      throw const ServiceUnavailableException(
        'Unable to reach the configured AI assistant service right now.',
        'ai_unreachable',
      );
    } on FormatException {
      throw const ServiceUnavailableException(
        'The AI assistant returned malformed data. Please try again.',
        'ai_invalid_response',
      );
    }
  }

  AssistantGatewayResult _parseLlmJsonOutput(
    String rawText, {
    required List<AssistantTrackRecord> candidates,
    required String provider,
    required String modelVersion,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      throw const ServiceUnavailableException(
        'The AI assistant returned an empty reply. Please try again.',
        'ai_empty_response',
      );
    }

    var jsonCandidate = trimmed;
    final fenced = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(trimmed);
    if (fenced != null && fenced.group(1) != null) {
      jsonCandidate = fenced.group(1)!.trim();
    }

    try {
      final decoded = jsonDecode(jsonCandidate);
      if (decoded is Map<String, dynamic>) {
        return _normalizeStructuredOutput(
          decoded,
          candidates: candidates,
          provider: provider,
          modelVersion: modelVersion,
        );
      }
    } on FormatException {
      // Fall back to plain conversational reply if provider returned plain text.
    }

    return AssistantGatewayResult(
      replyText: trimmed,
      intent: 'general',
      badgeLabel: 'Music Assistant',
      provider: provider,
      modelVersion: modelVersion,
      suggestedPrompts: _defaultFollowUpPrompts,
    );
  }

  AssistantGatewayResult _normalizeStructuredOutput(
    Map<String, dynamic> data, {
    required List<AssistantTrackRecord> candidates,
    required String provider,
    required String modelVersion,
  }) {
    final replyText = (data['replyText'] as String? ?? '').trim();
    if (replyText.isEmpty) {
      throw const ServiceUnavailableException(
        'The AI assistant returned an empty reply. Please try again.',
        'ai_empty_response',
      );
    }

    final intent = (data['intent'] as String? ?? 'general').trim();
    final badgeLabel =
        (data['badgeLabel'] as String?)?.trim().isNotEmpty == true
        ? (data['badgeLabel'] as String).trim()
        : _badgeForIntent(intent);

    // Only allow track IDs that actually exist in our verified catalog
    // candidates so the AI can never fabricate track IDs (SRS FR-AI-03).
    final byId = <String, AssistantTrackRecord>{
      for (final track in candidates) track.trackId: track,
    };

    AssistantProposalRecord? proposal;
    final rawProposal = data['proposal'];
    final rawTrackIds = data['recommendedTrackIds'];
    final selectedTracks = <AssistantTrackRecord>[];
    if (rawTrackIds is List) {
      for (final id in rawTrackIds.whereType<String>()) {
        final match = byId[id];
        if (match != null &&
            !selectedTracks.any((t) => t.trackId == match.trackId)) {
          selectedTracks.add(match);
        }
      }
    }
    if (rawProposal is Map) {
      final proposalMap = Map<String, dynamic>.from(rawProposal);
      final rawPropTracks = proposalMap['trackIds'] ?? proposalMap['tracks'];
      if (rawPropTracks is List) {
        for (final entry in rawPropTracks) {
          final id = entry is String
              ? entry
              : (entry is Map
                    ? (entry['trackId'] as String? ?? entry['id'] as String?)
                    : null);
          if (id != null &&
              byId.containsKey(id) &&
              !selectedTracks.any((t) => t.trackId == id)) {
            selectedTracks.add(byId[id]!);
          }
        }
      }
      if (selectedTracks.isNotEmpty) {
        final durationSum = _computeTotalDuration(selectedTracks);
        proposal = AssistantProposalRecord(
          title: (proposalMap['title'] as String?)?.trim().isNotEmpty == true
              ? (proposalMap['title'] as String).trim()
              : 'Proposed Playlist',
          subtitle: (proposalMap['subtitle'] as String?)?.trim(),
          categoryLabel:
              (proposalMap['categoryLabel'] as String?)?.trim().isNotEmpty ==
                  true
              ? (proposalMap['categoryLabel'] as String).trim()
              : 'Playlist Proposal',
          tracks: selectedTracks,
          totalDurationSeconds: durationSum.totalSeconds,
          hasApproximateDuration: durationSum.hasApproximate,
        );
      }
    } else if (selectedTracks.isNotEmpty) {
      final durationSum = _computeTotalDuration(selectedTracks);
      proposal = AssistantProposalRecord(
        title: 'Recommended Tracks',
        categoryLabel: 'Catalogue Match',
        tracks: selectedTracks,
        totalDurationSeconds: durationSum.totalSeconds,
        hasApproximateDuration: durationSum.hasApproximate,
      );
    }

    AssistantStemPreviewRecord? stemPreview;
    final rawStem = data['stemPreview'];
    if (rawStem is Map) {
      final parsed = AssistantStemPreviewRecord.fromMap(
        Map<String, dynamic>.from(rawStem),
      );
      if (parsed.stems.isNotEmpty) {
        stemPreview = AssistantStemPreviewRecord(
          notice: parsed.notice,
          isPreviewOnly:
              true, // Always preview-only until real DSP pipeline exists
          stems: parsed.stems,
        );
      }
    }

    final rawPrompts = data['suggestedPrompts'];
    final suggestedPrompts = rawPrompts is List
        ? rawPrompts
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .take(4)
              .toList(growable: false)
        : _defaultFollowUpPrompts;

    return AssistantGatewayResult(
      replyText: replyText,
      intent: intent,
      badgeLabel: badgeLabel,
      proposal: proposal,
      stemPreview: stemPreview,
      suggestedPrompts: suggestedPrompts.isEmpty
          ? _defaultFollowUpPrompts
          : suggestedPrompts,
      provider: provider,
      modelVersion: modelVersion,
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
    final activeTrackTitle = request.playbackContext?.activeTrackTitle;
    final activeArtist = request.playbackContext?.activeArtistName;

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

    // 3. Playlist proposal or song recommendation grounded strictly in MongoDB catalog
    final isPlaylistRequest = _matchesAny(lower, const <String>[
      'playlist',
      'mix',
      'arc',
      'transition',
      'queue',
      'minutes',
      'workout',
      'focus',
      'study',
      'chill',
      'sleep',
      'night',
      'ambient',
      'lo-fi',
      'lofi',
      'techno',
      'synth',
      'acoustic',
      'recommend',
      'similar',
      'suggest',
      'find',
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

      final durationSum = _computeTotalDuration(tracks);
      final title = _deriveProposalTitle(prompt, tracks);
      final bpmValues = tracks
          .map((t) => t.bpm)
          .whereType<int>()
          .toList(growable: false);
      final bpmSummary = bpmValues.length >= 2
          ? ' spanning ${bpmValues.reduce((a, b) => a < b ? a : b)}–${bpmValues.reduce((a, b) => a > b ? a : b)} BPM'
          : (bpmValues.length == 1 ? ' around ${bpmValues.first} BPM' : '');

      final proposal = AssistantProposalRecord(
        title: title,
        subtitle:
            'Proposed from ${tracks.length} catalogue ${tracks.length == 1 ? "track" : "tracks"}$bpmSummary',
        categoryLabel: lower.contains('playlist') || lower.contains('arc')
            ? 'Playlist Proposal'
            : 'Catalogue Match',
        tracks: tracks,
        totalDurationSeconds: durationSum.totalSeconds,
        hasApproximateDuration: durationSum.hasApproximate,
      );

      final durationText = _formatDuration(durationSum.totalSeconds);
      return AssistantGatewayResult(
        replyText:
            'I assembled a proposal with ${tracks.length} catalogue ${tracks.length == 1 ? "track" : "tracks"} ($durationText${durationSum.hasApproximate ? " approx." : ""})$bpmSummary. Preview any track below, then confirm whether you want to load it into your queue or save it as a playlist.',
        intent: 'playlist_proposal',
        badgeLabel: 'Playlist Proposal',
        proposal: proposal,
        suggestedPrompts: const <String>[
          'Make it slower for late-night focus',
          'Suggest a higher-energy workout mix',
          'Preview stem balance with punchier drums',
          'Find similar tracks to track 1',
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

  static String _badgeForIntent(String intent) {
    switch (intent) {
      case 'playlist_proposal':
        return 'Playlist Proposal';
      case 'track_recommendation':
        return 'Catalogue Match';
      case 'stem_preview':
        return 'Stem Preview';
      case 'music_info':
        return 'Music Guide';
      case 'clarification':
        return 'Clarification';
      default:
        return 'Music Assistant';
    }
  }

  static bool _matchesAny(String text, List<String> needles) {
    for (final needle in needles) {
      if (text.contains(needle)) return true;
    }
    return false;
  }

  static String _buildUserTurnWithContext(AssistantGatewayRequest request) {
    final buffer = StringBuffer()..writeln('User request: ${request.prompt}');
    final ctx = request.playbackContext;
    if (ctx != null && ctx.activeTrackTitle != null) {
      buffer.writeln(
        'Currently playing: ${ctx.activeTrackTitle}'
        '${ctx.activeArtistName != null ? " by ${ctx.activeArtistName}" : ""}',
      );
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
