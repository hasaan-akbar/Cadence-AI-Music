import 'assistant_response_model.dart';

/// Canonical sender roles for AI Assistant messages (Phase 7.1).
enum ChatMessageRole {
  user,
  assistant,
  system;

  static ChatMessageRole fromRaw(String? raw, {bool? isUser}) {
    switch (raw?.trim().toLowerCase()) {
      case 'user':
        return ChatMessageRole.user;
      case 'system':
        return ChatMessageRole.system;
      case 'assistant':
        return ChatMessageRole.assistant;
      default:
        return (isUser ?? false)
            ? ChatMessageRole.user
            : ChatMessageRole.assistant;
    }
  }
}

/// Canonical intent identifiers emitted by the Cadence AI Assistant backend.
abstract final class AssistantIntent {
  static const String userPrompt = 'user_prompt';
  static const String general = 'general';
  static const String playlistProposal = 'playlist_proposal';
  static const String trackRecommendation = 'track_recommendation';
  static const String stemPreview = 'stem_preview';
  static const String musicInfo = 'music_info';
  static const String clarification = 'clarification';
  static const String personalization = 'personalization';
}

/// Represents a single message in the Cadence AI assistant conversation.
class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.content,
    required this.isUser,
    required this.timestamp,
    this.conversationId,
    this.intent = AssistantIntent.general,
    this.badgeLabel,
    this.proposal,
    this.stemPreview,
    this.recommendedTrackIds = const <String>[],
    this.suggestedPrompts = const <String>[],
    this.provider,
    this.modelVersion,
    this.personalizationApplied = false,
    this.processingLatencyMs,
    this.isSavedProposal = false,
    this.isError = false,
    this.retryPrompt,
    this.idempotencyKey,
  });

  final String id;
  final String? conversationId;
  final String content;
  final bool isUser;
  final DateTime timestamp;
  final String intent;
  final String? badgeLabel;
  final AssistantPlaylistProposal? proposal;
  final AssistantStemPreview? stemPreview;
  final List<String> recommendedTrackIds;
  final List<String> suggestedPrompts;
  final String? provider;
  final String? modelVersion;
  final bool personalizationApplied;
  final int? processingLatencyMs;
  final bool isSavedProposal;
  final bool isError;
  final String? retryPrompt;
  final String? idempotencyKey;

  ChatMessageRole get role =>
      isUser ? ChatMessageRole.user : ChatMessageRole.assistant;

  ChatMessageModel copyWith({
    String? id,
    String? conversationId,
    String? content,
    bool? isUser,
    DateTime? timestamp,
    String? intent,
    String? badgeLabel,
    AssistantPlaylistProposal? proposal,
    AssistantStemPreview? stemPreview,
    List<String>? recommendedTrackIds,
    List<String>? suggestedPrompts,
    String? provider,
    String? modelVersion,
    bool? personalizationApplied,
    int? processingLatencyMs,
    bool? isSavedProposal,
    bool? isError,
    String? retryPrompt,
    String? idempotencyKey,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      content: content ?? this.content,
      isUser: isUser ?? this.isUser,
      timestamp: timestamp ?? this.timestamp,
      intent: intent ?? this.intent,
      badgeLabel: badgeLabel ?? this.badgeLabel,
      proposal: proposal ?? this.proposal,
      stemPreview: stemPreview ?? this.stemPreview,
      recommendedTrackIds: recommendedTrackIds ?? this.recommendedTrackIds,
      suggestedPrompts: suggestedPrompts ?? this.suggestedPrompts,
      provider: provider ?? this.provider,
      modelVersion: modelVersion ?? this.modelVersion,
      personalizationApplied:
          personalizationApplied ?? this.personalizationApplied,
      processingLatencyMs: processingLatencyMs ?? this.processingLatencyMs,
      isSavedProposal: isSavedProposal ?? this.isSavedProposal,
      isError: isError ?? this.isError,
      retryPrompt: retryPrompt ?? this.retryPrompt,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
    );
  }

  factory ChatMessageModel.fromMap(Map<String, dynamic> map) {
    final role = (map['role'] as String?)?.toLowerCase();
    final isUser = map['isUser'] is bool
        ? map['isUser'] as bool
        : role == 'user';
    final rawProposal = map['proposal'];
    final rawStem = map['stemPreview'];
    final rawTrackIds = map['recommendedTrackIds'];
    final rawPrompts = map['suggestedPrompts'];

    return ChatMessageModel(
      id: (map['id'] as String?) ?? (map['messageId'] as String?) ?? '',
      conversationId: map['conversationId'] as String?,
      content: (map['content'] as String?) ?? '',
      isUser: isUser,
      timestamp:
          DateTime.tryParse(
            (map['timestamp'] as String?) ??
                (map['createdAt'] as String?) ??
                '',
          )?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      intent: (map['intent'] as String?) ?? AssistantIntent.general,
      badgeLabel: map['badgeLabel'] as String?,
      proposal: rawProposal is Map
          ? AssistantPlaylistProposal.fromMap(
              Map<String, dynamic>.from(rawProposal),
            )
          : null,
      stemPreview: rawStem is Map
          ? AssistantStemPreview.fromMap(Map<String, dynamic>.from(rawStem))
          : null,
      recommendedTrackIds: rawTrackIds is List
          ? rawTrackIds.whereType<String>().toList(growable: false)
          : const <String>[],
      suggestedPrompts: rawPrompts is List
          ? rawPrompts.whereType<String>().toList(growable: false)
          : const <String>[],
      provider: map['provider'] as String?,
      modelVersion: map['modelVersion'] as String?,
      personalizationApplied: (map['personalizationApplied'] as bool?) ?? false,
      processingLatencyMs: (map['processingLatencyMs'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      if (conversationId != null) 'conversationId': conversationId,
      'content': content,
      'isUser': isUser,
      'timestamp': timestamp.toIso8601String(),
      'intent': intent,
      if (badgeLabel != null) 'badgeLabel': badgeLabel,
      if (proposal != null) 'proposal': proposal!.toMap(),
      if (stemPreview != null) 'stemPreview': stemPreview!.toMap(),
      'recommendedTrackIds': recommendedTrackIds,
      'suggestedPrompts': suggestedPrompts,
      if (provider != null) 'provider': provider,
      if (modelVersion != null) 'modelVersion': modelVersion,
      'personalizationApplied': personalizationApplied,
      if (processingLatencyMs != null)
        'processingLatencyMs': processingLatencyMs,
    };
  }
}
