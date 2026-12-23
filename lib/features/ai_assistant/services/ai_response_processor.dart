import '../models/assistant_response_model.dart';
import '../models/chat_message_model.dart';

/// Client-side AI response processing utility that normalizes backend
/// [AssistantResponseModel] payloads into safe, UI-ready [ChatMessageModel]
/// instances and provider status updates (Phase 7.1).
class AiResponseProcessor {
  const AiResponseProcessor();

  static const int maxPromptChipLength = 120;
  static const int maxPromptChips = 4;

  /// Converts an [AssistantResponseModel] into the final assistant
  /// [ChatMessageModel] to append to the conversation timeline.
  ChatMessageModel toAssistantMessage(
    AssistantResponseModel response, {
    String? fallbackConversationId,
  }) {
    final existing = response.assistantMessage;
    if (existing != null) {
      return existing.copyWith(
        content: sanitizeDisplayText(existing.content),
        conversationId: existing.conversationId ?? fallbackConversationId,
        suggestedPrompts: sanitizeSuggestedPrompts(existing.suggestedPrompts),
      );
    }

    return ChatMessageModel(
      id: 'ai_${DateTime.now().microsecondsSinceEpoch}',
      conversationId: response.conversationId ?? fallbackConversationId,
      content: sanitizeDisplayText(response.replyText),
      isUser: false,
      timestamp: DateTime.now(),
      intent: response.intent,
      badgeLabel: response.badgeLabel,
      proposal: response.proposal,
      stemPreview: response.stemPreview,
      recommendedTrackIds: response.recommendedTrackIds,
      suggestedPrompts: sanitizeSuggestedPrompts(response.suggestedPrompts),
      provider: response.provider,
      modelVersion: response.modelVersion,
      personalizationApplied: response.personalizationApplied,
      processingLatencyMs: response.processingLatencyMs,
    );
  }

  /// Derives an updated [AssistantProviderStatus] when the backend reports
  /// provider/model metadata on a reply.
  AssistantProviderStatus resolveProviderStatus(
    AssistantResponseModel response, {
    required AssistantProviderStatus current,
  }) {
    final provider = response.provider?.trim();
    if (provider == null || provider.isEmpty) return current;
    return AssistantProviderStatus(
      provider: provider,
      modelVersion: response.modelVersion ?? current.modelVersion,
      externalConfigured: provider != 'catalog_assistant',
    );
  }

  /// Strips control characters and normalizes whitespace for safe UI display.
  String sanitizeDisplayText(String raw) {
    return raw
        .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), '')
        .trim();
  }

  /// Cleans and bounds follow-up suggestion prompt chips.
  List<String> sanitizeSuggestedPrompts(List<String> prompts) {
    final cleaned = <String>[];
    for (final item in prompts) {
      final safe = sanitizeDisplayText(item);
      if (safe.isEmpty) continue;
      final bounded = safe.length <= maxPromptChipLength
          ? safe
          : safe.substring(0, maxPromptChipLength).trimRight();
      if (!cleaned.contains(bounded)) {
        cleaned.add(bounded);
        if (cleaned.length >= maxPromptChips) break;
      }
    }
    return List<String>.unmodifiable(cleaned);
  }
}
