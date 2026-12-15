import 'assistant_response_model.dart';

/// Represents a single message in the Cadence AI assistant conversation.
class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.content,
    required this.isUser,
    required this.timestamp,
    this.intent = 'general',
    this.badgeLabel,
    this.proposal,
    this.stemPreview,
    this.recommendedTrackIds = const <String>[],
    this.suggestedPrompts = const <String>[],
    this.provider,
    this.modelVersion,
    this.isSavedProposal = false,
    this.isError = false,
    this.retryPrompt,
    this.idempotencyKey,
  });

  final String id;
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
  final bool isSavedProposal;
  final bool isError;
  final String? retryPrompt;
  final String? idempotencyKey;

  ChatMessageModel copyWith({
    String? id,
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
    bool? isSavedProposal,
    bool? isError,
    String? retryPrompt,
    String? idempotencyKey,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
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
      content: (map['content'] as String?) ?? '',
      isUser: isUser,
      timestamp:
          DateTime.tryParse(
            (map['timestamp'] as String?) ??
                (map['createdAt'] as String?) ??
                '',
          )?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      intent: (map['intent'] as String?) ?? 'general',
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
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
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
    };
  }
}
