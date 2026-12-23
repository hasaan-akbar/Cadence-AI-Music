/// Represents an owner-scoped AI Assistant conversation thread persisted in
/// MongoDB `assistant_conversations` (Phase 7.1).
class AssistantConversationModel {
  const AssistantConversationModel({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.lastMessagePreview,
    this.messageCount = 0,
    this.isArchived = false,
    this.activeContextSummary,
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? lastMessagePreview;
  final int messageCount;
  final bool isArchived;
  final String? activeContextSummary;

  AssistantConversationModel copyWith({
    String? title,
    DateTime? updatedAt,
    String? lastMessagePreview,
    int? messageCount,
    bool? isArchived,
    String? activeContextSummary,
  }) {
    return AssistantConversationModel(
      id: id,
      title: title ?? this.title,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      messageCount: messageCount ?? this.messageCount,
      isArchived: isArchived ?? this.isArchived,
      activeContextSummary: activeContextSummary ?? this.activeContextSummary,
    );
  }

  factory AssistantConversationModel.fromMap(Map<String, dynamic> map) {
    final created =
        DateTime.tryParse((map['createdAt'] as String?) ?? '')?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0);
    final updated =
        DateTime.tryParse((map['updatedAt'] as String?) ?? '')?.toLocal() ??
        created;

    return AssistantConversationModel(
      id: (map['id'] as String?) ?? (map['conversationId'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'New Conversation',
      createdAt: created,
      updatedAt: updated,
      lastMessagePreview: map['lastMessagePreview'] as String?,
      messageCount: (map['messageCount'] as num?)?.toInt() ?? 0,
      isArchived: (map['isArchived'] as bool?) ?? false,
      activeContextSummary: map['activeContextSummary'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'conversationId': id,
      'title': title,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      if (lastMessagePreview != null) 'lastMessagePreview': lastMessagePreview,
      'messageCount': messageCount,
      'isArchived': isArchived,
      if (activeContextSummary != null)
        'activeContextSummary': activeContextSummary,
    };
  }
}
