import 'dart:math';

import '../../../shared/exceptions/api_exception.dart';
import '../dto/assistant_conversation_dto.dart';
import '../dto/send_assistant_message_dto.dart';
import '../models/assistant_conversation_model.dart';
import '../repositories/assistant_conversation_repository.dart';
import '../repositories/assistant_repository.dart';

/// Application service managing multi-thread AI Assistant conversations:
/// lifecycle CRUD, strict user ownership enforcement (403/404), auto-title
/// derivation, and message-count/preview synchronization (Phase 7.1).
class ConversationManagerService {
  ConversationManagerService({
    required this.conversationRepository,
    required this.messageRepository,
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final AssistantConversationRepository conversationRepository;
  final AssistantRepository messageRepository;
  final DateTime Function() _clock;
  final Random _random = Random.secure();

  static const String defaultTitle = 'New Conversation';

  /// Lists owner-scoped conversation threads ordered by most recently updated.
  Future<Map<String, Object?>> listConversations({
    required String userId,
    int limit = 20,
    bool includeArchived = false,
  }) async {
    final safeLimit = limit.clamp(1, 50);
    final conversations = await conversationRepository.listConversations(
      userId: userId,
      limit: safeLimit,
      includeArchived: includeArchived,
    );
    return <String, Object?>{
      'conversations': conversations
          .map((c) => c.toJson())
          .toList(growable: false),
      'totalCount': conversations.length,
    };
  }

  /// Creates a new owner-scoped conversation thread.
  Future<AssistantConversationRecord> createConversation({
    required String userId,
    CreateAssistantConversationDto? dto,
  }) async {
    final now = _clock();
    final record = AssistantConversationRecord(
      conversationId: _generateConversationId(),
      userId: userId,
      title: dto?.title ?? defaultTitle,
      createdAt: now,
      updatedAt: now,
    );
    return conversationRepository.createConversation(record);
  }

  /// Fetches a single conversation thread along with its chronological messages,
  /// enforcing strict ownership (404 when absent, 403 when owned by another user).
  Future<Map<String, Object?>> getConversation({
    required String userId,
    required String conversationId,
    int messageLimit = 50,
  }) async {
    final conversation = await requireOwnedConversation(
      userId: userId,
      conversationId: conversationId,
    );
    final messages = await messageRepository.fetchMessages(
      userId: userId,
      conversationId: conversation.conversationId,
      limit: messageLimit.clamp(1, 100),
    );
    return <String, Object?>{
      'conversation': conversation.toJson(),
      'messages': messages.map((m) => m.toJson()).toList(growable: false),
      'totalCount': messages.length,
    };
  }

  /// Renames or archives/unarchives an owner-scoped conversation thread.
  Future<AssistantConversationRecord> updateConversation({
    required String userId,
    required String conversationId,
    required UpdateAssistantConversationDto dto,
  }) async {
    final existing = await requireOwnedConversation(
      userId: userId,
      conversationId: conversationId,
    );
    final updated = await conversationRepository.updateConversation(
      userId: userId,
      conversationId: existing.conversationId,
      title: dto.title,
      isArchived: dto.isArchived,
      updatedAt: _clock(),
    );
    if (updated == null) {
      throw const NotFoundException('Conversation not found.');
    }
    return updated;
  }

  /// Permanently deletes an owner-scoped conversation thread and all of its
  /// persisted messages.
  Future<Map<String, Object?>> deleteConversation({
    required String userId,
    required String conversationId,
  }) async {
    final existing = await requireOwnedConversation(
      userId: userId,
      conversationId: conversationId,
    );
    final deletedMessages = await messageRepository.clearUserMessages(
      userId,
      conversationId: existing.conversationId,
    );
    await conversationRepository.deleteConversation(
      userId: userId,
      conversationId: existing.conversationId,
    );
    return <String, Object?>{
      'deleted': true,
      'conversationId': existing.conversationId,
      'deletedMessageCount': deletedMessages,
    };
  }

  /// Verifies that [conversationId] exists and belongs strictly to [userId].
  Future<AssistantConversationRecord> requireOwnedConversation({
    required String userId,
    required String conversationId,
  }) async {
    final trimmed = conversationId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException('Conversation ID is required.');
    }
    final existing = await conversationRepository.findConversationById(trimmed);
    if (existing == null) {
      throw const NotFoundException('Conversation not found.');
    }
    if (existing.userId != userId) {
      throw const ForbiddenException(
        'You do not have permission to access this conversation.',
      );
    }
    return existing;
  }

  /// Updates conversation metadata after a user+assistant turn is persisted.
  /// Automatically derives a readable title when the conversation still holds
  /// [defaultTitle].
  Future<AssistantConversationRecord?> recordTurnActivity({
    required String userId,
    required String conversationId,
    required String userPrompt,
    required String assistantReply,
    AssistantPlaybackContextDto? playbackContext,
  }) async {
    final existing = await requireOwnedConversation(
      userId: userId,
      conversationId: conversationId,
    );
    final autoTitle = existing.title == defaultTitle
        ? deriveTitleFromPrompt(userPrompt)
        : null;
    final preview = _truncatePreview(assistantReply);
    final contextSummary = _buildContextSummary(playbackContext);

    return conversationRepository.updateConversation(
      userId: userId,
      conversationId: existing.conversationId,
      title: autoTitle,
      lastMessagePreview: preview,
      messageCountDelta: 2,
      activeContextSummary: contextSummary,
      updatedAt: _clock(),
    );
  }

  /// Derives a concise, human-readable conversation title from the first prompt.
  static String deriveTitleFromPrompt(String prompt) {
    final singleLine = prompt.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.isEmpty) return defaultTitle;
    if (singleLine.length <= 60) return singleLine;
    return '${singleLine.substring(0, 57).trimRight()}...';
  }

  static String _truncatePreview(String text) {
    final singleLine = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.length <= 140) return singleLine;
    return '${singleLine.substring(0, 137).trimRight()}...';
  }

  static String? _buildContextSummary(AssistantPlaybackContextDto? context) {
    if (context == null) return null;
    final title = context.activeTrackTitle;
    final artist = context.activeArtistName;
    if (title != null && artist != null) return '$title — $artist';
    return title ?? artist ?? context.contextLabel;
  }

  String _generateConversationId() {
    final micros = _clock().microsecondsSinceEpoch.toRadixString(36);
    final rand = _random.nextInt(1 << 30).toRadixString(36);
    return 'conv_${micros}_$rand';
  }
}
