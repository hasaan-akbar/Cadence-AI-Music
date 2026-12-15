import 'dart:math';

import '../../../config/app_config.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../dto/send_assistant_message_dto.dart';
import '../models/assistant_message_model.dart';
import '../repositories/assistant_repository.dart';
import 'assistant_ai_gateway.dart';

/// Application service orchestrating authenticated AI assistant conversations,
/// MongoDB persistence, catalog grounding, BR-011 idempotency, and BR-012
/// per-user rate limiting.
class AssistantService {
  AssistantService({
    required this.repository,
    required this.gateway,
    this.config = const AiProviderConfig(),
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final AssistantRepository repository;
  final AssistantAiGateway gateway;
  final AiProviderConfig config;
  final DateTime Function() _clock;

  final Random _random = Random.secure();
  final Map<String, List<DateTime>> _rateLimitBuckets =
      <String, List<DateTime>>{};

  static const List<String> defaultSuggestedPrompts = <String>[
    'Create a transitional playlist for late-night focus',
    'Recommend tracks similar to what I am playing',
    'Build an upbeat workout mix',
    'Preview a punchier drum stem balance',
  ];

  static const Set<String> _stopWords = <String>{
    'the',
    'and',
    'for',
    'with',
    'into',
    'from',
    'that',
    'this',
    'some',
    'make',
    'create',
    'build',
    'give',
    'find',
    'show',
    'play',
    'playlist',
    'tracks',
    'track',
    'songs',
    'song',
    'music',
    'next',
    'minutes',
    'minute',
    'please',
    'about',
    'what',
    'more',
  };

  /// Loads the authenticated user's persisted conversation history.
  Future<Map<String, Object?>> getHistory({
    required String userId,
    int limit = 50,
  }) async {
    final safeLimit = limit.clamp(1, 100);
    final messages = await repository.fetchMessages(
      userId: userId,
      limit: safeLimit,
    );

    List<String> suggestedPrompts = defaultSuggestedPrompts;
    for (final msg in messages.reversed) {
      if (!msg.isUser && msg.suggestedPrompts.isNotEmpty) {
        suggestedPrompts = msg.suggestedPrompts;
        break;
      }
    }

    return <String, Object?>{
      'messages': messages.map((m) => m.toJson()).toList(growable: false),
      'totalCount': messages.length,
      'suggestedPrompts': suggestedPrompts,
      'providerStatus': <String, Object?>{
        'provider': gateway.activeProvider,
        'modelVersion': gateway.activeModel,
        'externalConfigured': gateway.isExternalConfigured,
      },
    };
  }

  /// Processes a user prompt through the configured AI gateway, persists the
  /// user + assistant turn to MongoDB `assistant_messages`, and returns both
  /// structured messages.
  ///
  /// Returns `(payload, isReplayed)` so the controller can return HTTP 200 for
  /// BR-011 idempotent replays and HTTP 201 for newly persisted turns.
  Future<({Map<String, Object?> payload, bool isReplayed})> sendMessage({
    required String userId,
    required SendAssistantMessageDto dto,
  }) async {
    // 1. BR-011 idempotency check before consuming rate-limit budget or calling AI.
    if (dto.idempotencyKey != null) {
      final existing = await repository.findByIdempotencyKey(
        userId: userId,
        idempotencyKey: dto.idempotencyKey!,
      );
      final existingUser = existing.where((m) => m.isUser).toList();
      final existingAssistant = existing.where((m) => !m.isUser).toList();
      if (existingUser.isNotEmpty && existingAssistant.isNotEmpty) {
        return (
          payload: _buildSendPayload(
            userMessage: existingUser.first,
            assistantMessage: existingAssistant.first,
            replayed: true,
          ),
          isReplayed: true,
        );
      }
    }

    // 2. BR-012 per-user sliding-window rate limiting.
    _enforceRateLimit(userId);

    // 3. Load recent user-owned conversation window + grounded catalog tracks.
    final recentMessages = await repository.fetchMessages(
      userId: userId,
      limit: 12,
    );
    final queryHints = _extractQueryHints(dto.prompt, dto.context);
    final catalogCandidates = await repository.searchCatalogTracks(
      keywords: queryHints.keywords,
      minBpm: queryHints.minBpm,
      maxBpm: queryHints.maxBpm,
      language: queryHints.language,
      limit: 6,
    );

    final requestId = _generateId('req');
    final gatewayResult = await gateway.generateReply(
      AssistantGatewayRequest(
        userId: userId,
        requestId: requestId,
        prompt: dto.prompt,
        recentMessages: recentMessages,
        catalogCandidates: catalogCandidates,
        idempotencyKey: dto.idempotencyKey,
        playbackContext: dto.context,
      ),
    );

    final userTimestamp = _clock();
    final assistantTimestamp = userTimestamp.add(
      const Duration(milliseconds: 1),
    );

    final userMessage = AssistantMessageRecord(
      messageId: _generateId('msg'),
      userId: userId,
      role: 'user',
      content: dto.prompt,
      intent: 'user_prompt',
      idempotencyKey: dto.idempotencyKey,
      createdAt: userTimestamp,
    );

    final assistantMessage = AssistantMessageRecord(
      messageId: _generateId('msg'),
      userId: userId,
      role: 'assistant',
      content: gatewayResult.replyText,
      intent: gatewayResult.intent,
      badgeLabel: gatewayResult.badgeLabel,
      idempotencyKey: dto.idempotencyKey,
      proposal: gatewayResult.proposal,
      stemPreview: gatewayResult.stemPreview,
      suggestedPrompts: gatewayResult.suggestedPrompts,
      provider: gatewayResult.provider,
      modelVersion: gatewayResult.modelVersion,
      createdAt: assistantTimestamp,
    );

    await repository.saveMessage(userMessage);
    await repository.saveMessage(assistantMessage);

    return (
      payload: _buildSendPayload(
        userMessage: userMessage,
        assistantMessage: assistantMessage,
        replayed: false,
      ),
      isReplayed: false,
    );
  }

  /// Clears all conversation messages belonging strictly to [userId].
  Future<Map<String, Object?>> clearHistory({required String userId}) async {
    final deletedCount = await repository.clearUserMessages(userId);
    return <String, Object?>{
      'deletedCount': deletedCount,
      'suggestedPrompts': defaultSuggestedPrompts,
    };
  }

  /// Deletes a single message owned by [userId], enforcing 404/403 ownership.
  Future<Map<String, Object?>> deleteMessage({
    required String userId,
    required String messageId,
  }) async {
    final trimmed = messageId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException('Message ID is required.');
    }
    final existing = await repository.findMessageById(trimmed);
    if (existing == null) {
      throw const NotFoundException('Message not found.');
    }
    if (existing.userId != userId) {
      throw const ForbiddenException(
        'You do not have permission to delete this conversation message.',
      );
    }
    await repository.deleteMessage(userId: userId, messageId: trimmed);
    return <String, Object?>{'deleted': true, 'messageId': trimmed};
  }

  void _enforceRateLimit(String userId) {
    final limit = config.rateLimitPerMinute;
    if (limit <= 0) return;

    final now = _clock();
    final cutoff = now.subtract(const Duration(minutes: 1));
    final bucket = _rateLimitBuckets.putIfAbsent(userId, () => <DateTime>[]);
    bucket.removeWhere((ts) => ts.isBefore(cutoff));
    if (bucket.length >= limit) {
      throw const TooManyRequestsException(
        'You have reached the AI assistant rate limit. Please wait a minute and try again.',
      );
    }
    bucket.add(now);
  }

  Map<String, Object?> _buildSendPayload({
    required AssistantMessageRecord userMessage,
    required AssistantMessageRecord assistantMessage,
    required bool replayed,
  }) {
    return <String, Object?>{
      'userMessage': userMessage.toJson(),
      'assistantMessage': assistantMessage.toJson(),
      'replyText': assistantMessage.content,
      'recommendedTrackIds': assistantMessage.recommendedTrackIds,
      'suggestedPrompts': assistantMessage.suggestedPrompts,
      'proposal': assistantMessage.proposal?.toJson(),
      'stemPreview': assistantMessage.stemPreview?.toJson(),
      'intent': assistantMessage.intent,
      'badgeLabel': assistantMessage.badgeLabel,
      'provider': assistantMessage.provider,
      'modelVersion': assistantMessage.modelVersion,
      'replayed': replayed,
    };
  }

  ({List<String> keywords, int? minBpm, int? maxBpm, String? language})
  _extractQueryHints(String prompt, AssistantPlaybackContextDto? context) {
    final lower = prompt.toLowerCase();
    int? minBpm;
    int? maxBpm;

    final bpmMatch = RegExp(r'(\d{2,3})\s*bpm').firstMatch(lower);
    if (bpmMatch != null) {
      final target = int.tryParse(bpmMatch.group(1)!);
      if (target != null && target >= 40 && target <= 240) {
        minBpm = (target - 18).clamp(40, 240);
        maxBpm = (target + 18).clamp(40, 240);
      }
    }

    String? language;
    if (lower.contains('urdu')) {
      language = 'ur';
    } else if (lower.contains('hindi')) {
      language = 'hi';
    } else if (lower.contains('punjabi')) {
      language = 'pa';
    }

    final rawTokens = lower
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length >= 3 && !_stopWords.contains(t))
        .toList();

    final keywords = <String>[];
    for (final token in rawTokens) {
      if (!keywords.contains(token)) {
        keywords.add(token);
      }
      if (keywords.length >= 5) break;
    }

    // If user asks for "similar" songs and has active playback context, seed
    // search keywords with the currently playing artist/title.
    if ((lower.contains('similar') || lower.contains('like this')) &&
        context != null) {
      if (context.activeArtistName != null &&
          context.activeArtistName!.trim().isNotEmpty) {
        keywords.insert(0, context.activeArtistName!.trim());
      } else if (context.activeTrackTitle != null &&
          context.activeTrackTitle!.trim().isNotEmpty) {
        keywords.insert(0, context.activeTrackTitle!.trim());
      }
    }

    return (
      keywords: keywords,
      minBpm: minBpm,
      maxBpm: maxBpm,
      language: language,
    );
  }

  String _generateId(String prefix) {
    final micros = _clock().microsecondsSinceEpoch.toRadixString(36);
    final rand = _random.nextInt(1 << 30).toRadixString(36);
    return '${prefix}_${micros}_$rand';
  }
}
