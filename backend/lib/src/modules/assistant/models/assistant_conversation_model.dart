/// Persisted owner-scoped AI assistant conversation thread stored in MongoDB
/// `assistant_conversations` (Phase 7.1, SRS FR-SEC-01, BR-002).
class AssistantConversationRecord {
  const AssistantConversationRecord({
    required this.conversationId,
    required this.userId,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.lastMessagePreview,
    this.messageCount = 0,
    this.isArchived = false,
    this.activeContextSummary,
  });

  final String conversationId;
  final String userId;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? lastMessagePreview;
  final int messageCount;
  final bool isArchived;
  final String? activeContextSummary;

  AssistantConversationRecord copyWith({
    String? title,
    DateTime? updatedAt,
    String? lastMessagePreview,
    int? messageCount,
    bool? isArchived,
    String? activeContextSummary,
  }) {
    return AssistantConversationRecord(
      conversationId: conversationId,
      userId: userId,
      title: title ?? this.title,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      messageCount: messageCount ?? this.messageCount,
      isArchived: isArchived ?? this.isArchived,
      activeContextSummary: activeContextSummary ?? this.activeContextSummary,
    );
  }

  factory AssistantConversationRecord.fromDocument(Map<String, dynamic> doc) {
    return AssistantConversationRecord(
      conversationId:
          (doc['conversationId'] as String?) ?? (doc['id'] as String?) ?? '',
      userId: (doc['userId'] as String?) ?? '',
      title: (doc['title'] as String?) ?? 'New Conversation',
      createdAt: _parseTimestamp(doc['createdAt']),
      updatedAt: _parseTimestamp(doc['updatedAt'] ?? doc['createdAt']),
      lastMessagePreview: doc['lastMessagePreview'] as String?,
      messageCount: (doc['messageCount'] as num?)?.toInt() ?? 0,
      isArchived: (doc['isArchived'] as bool?) ?? false,
      activeContextSummary: doc['activeContextSummary'] as String?,
    );
  }

  Map<String, dynamic> toDocument() {
    return <String, dynamic>{
      'conversationId': conversationId,
      'userId': userId,
      'title': title,
      'createdAt': createdAt.toUtc(),
      'updatedAt': updatedAt.toUtc(),
      if (lastMessagePreview != null) 'lastMessagePreview': lastMessagePreview,
      'messageCount': messageCount,
      'isArchived': isArchived,
      if (activeContextSummary != null)
        'activeContextSummary': activeContextSummary,
    };
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': conversationId,
      'conversationId': conversationId,
      'title': title,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'lastMessagePreview': lastMessagePreview,
      'messageCount': messageCount,
      'isArchived': isArchived,
      'activeContextSummary': activeContextSummary,
    };
  }

  static DateTime _parseTimestamp(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) {
      return DateTime.tryParse(raw)?.toUtc() ?? DateTime.now().toUtc();
    }
    return DateTime.now().toUtc();
  }
}
