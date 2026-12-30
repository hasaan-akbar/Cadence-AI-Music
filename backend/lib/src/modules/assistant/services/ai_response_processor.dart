import 'dart:convert';

import '../../../shared/exceptions/api_exception.dart';
import '../models/assistant_message_model.dart';
import 'assistant_ai_gateway.dart';

/// Pure, stateless AI response processing pipeline responsible for:
/// 1. Parsing raw LLM text or structured JSON envelopes (stripping markdown fences).
/// 2. Validating and sanitizing reply content, intents, badges, and follow-up prompts.
/// 3. Strictly grounding track IDs and playlist proposals against verified catalog
///    candidates so no AI provider can ever hallucinate track IDs (SRS FR-AI-03).
/// 4. Enforcing preview-only safety invariants on stem recommendations.
class AiResponseProcessor {
  const AiResponseProcessor();

  static const int maxReplyLength = 4000;
  static const int maxSuggestedPrompts = 4;
  static const int maxPromptChipLength = 120;

  static const List<String> defaultFollowUpPrompts = <String>[
    'Create a late-night focus playlist',
    'Recommend tracks similar to what I am playing',
    'Build an energetic workout mix',
    'Preview a punchier drum stem balance',
  ];

  /// Parses raw LLM output (JSON, fenced JSON, or plain conversational text)
  /// into a normalized, catalog-grounded [AssistantGatewayResult].
  AssistantGatewayResult parseRawLlmOutput(
    String rawText, {
    required List<AssistantTrackRecord> candidates,
    required String provider,
    required String modelVersion,
  }) {
    final trimmed = _sanitizeText(rawText, maxLength: maxReplyLength);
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
        return normalizeStructuredOutput(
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
      intent: AssistantIntent.general,
      badgeLabel: 'Music Assistant',
      provider: provider,
      modelVersion: modelVersion,
      suggestedPrompts: defaultFollowUpPrompts,
    );
  }

  /// Normalizes a structured JSON map returned by the Python AI Agent or an
  /// external LLM into a verified, catalog-grounded [AssistantGatewayResult].
  AssistantGatewayResult normalizeStructuredOutput(
    Map<String, dynamic> data, {
    required List<AssistantTrackRecord> candidates,
    required String provider,
    required String modelVersion,
  }) {
    final replyText = _sanitizeText(
      _asString(data['replyText']),
      maxLength: maxReplyLength,
    );
    if (replyText.isEmpty) {
      throw const ServiceUnavailableException(
        'The AI assistant returned an empty reply. Please try again.',
        'ai_empty_response',
      );
    }

    final intent = _normalizeIntent(_asString(data['intent']));
    final rawBadge = _sanitizeText(
      _asString(data['badgeLabel']),
      maxLength: 48,
    );
    final badgeLabel = rawBadge.isNotEmpty ? rawBadge : badgeForIntent(intent);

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
      for (final rawId in rawTrackIds) {
        final id = _asString(rawId).trim();
        if (id.isEmpty) continue;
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
          final id = entry is Map
              ? _asString(entry['trackId'] ?? entry['id']).trim()
              : _asString(entry).trim();
          if (id.isNotEmpty &&
              byId.containsKey(id) &&
              !selectedTracks.any((t) => t.trackId == id)) {
            selectedTracks.add(byId[id]!);
          }
        }
      }
      if (selectedTracks.isNotEmpty) {
        final durationSum = computeTotalDuration(selectedTracks);
        final cleanTitle = _sanitizeText(
          _asString(proposalMap['title']),
          maxLength: 100,
        );
        final cleanSubtitle = _sanitizeText(
          _asString(proposalMap['subtitle']),
          maxLength: 160,
        );
        final cleanCategory = _sanitizeText(
          _asString(proposalMap['categoryLabel']),
          maxLength: 48,
        );
        proposal = AssistantProposalRecord(
          title: cleanTitle.isNotEmpty ? cleanTitle : 'Proposed Playlist',
          subtitle: cleanSubtitle.isNotEmpty ? cleanSubtitle : null,
          categoryLabel: cleanCategory.isNotEmpty
              ? cleanCategory
              : 'Playlist Proposal',
          tracks: List<AssistantTrackRecord>.unmodifiable(selectedTracks),
          totalDurationSeconds: durationSum.totalSeconds,
          hasApproximateDuration: durationSum.hasApproximate,
        );
      }
    } else if (selectedTracks.isNotEmpty) {
      final durationSum = computeTotalDuration(selectedTracks);
      proposal = AssistantProposalRecord(
        title: 'Recommended Tracks',
        categoryLabel: 'Catalogue Match',
        tracks: List<AssistantTrackRecord>.unmodifiable(selectedTracks),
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
              .map((s) => _sanitizeText(s, maxLength: maxPromptChipLength))
              .where((s) => s.isNotEmpty)
              .take(maxSuggestedPrompts)
              .toList(growable: false)
        : defaultFollowUpPrompts;

    return AssistantGatewayResult(
      replyText: replyText,
      intent: intent,
      badgeLabel: badgeLabel,
      proposal: proposal,
      stemPreview: stemPreview,
      suggestedPrompts: suggestedPrompts.isEmpty
          ? defaultFollowUpPrompts
          : suggestedPrompts,
      provider: provider,
      modelVersion: modelVersion,
    );
  }

  /// Computes total track duration and flags whether any track lacks duration.
  static ({int totalSeconds, bool hasApproximate}) computeTotalDuration(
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

  /// Maps a normalized intent identifier to its user-facing badge label.
  static String badgeForIntent(String intent) {
    switch (intent) {
      case AssistantIntent.playlistProposal:
        return 'Playlist Proposal';
      case AssistantIntent.trackRecommendation:
        return 'Catalogue Match';
      case AssistantIntent.stemPreview:
        return 'Stem Preview';
      case AssistantIntent.musicInfo:
        return 'Music Guide';
      case AssistantIntent.clarification:
        return 'Clarification';
      case AssistantIntent.personalization:
        return 'Personalized';
      default:
        return 'Music Assistant';
    }
  }

  static String _normalizeIntent(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    const allowed = <String>{
      AssistantIntent.general,
      AssistantIntent.playlistProposal,
      AssistantIntent.trackRecommendation,
      AssistantIntent.stemPreview,
      AssistantIntent.musicInfo,
      AssistantIntent.clarification,
      AssistantIntent.personalization,
    };
    return allowed.contains(normalized) ? normalized : AssistantIntent.general;
  }

  static String _asString(Object? value) {
    if (value == null) return '';
    if (value is String) return value;
    if (value is num || value is bool) return value.toString();
    return '';
  }

  static String _sanitizeText(String raw, {required int maxLength}) {
    // Strip ASCII control characters except newlines and tabs.
    final cleaned = raw
        .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), '')
        .trim();
    if (cleaned.length <= maxLength) return cleaned;
    return cleaned.substring(0, maxLength).trimRight();
  }
}
