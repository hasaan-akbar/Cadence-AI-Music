import 'dart:math';

import '../../../config/app_config.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../dto/assistant_conversation_dto.dart';
import '../dto/assistant_recommendation_dto.dart';
import '../dto/personalization_event_dto.dart';
import '../dto/send_assistant_message_dto.dart';
import '../models/assistant_message_model.dart';
import '../models/assistant_recommendation_model.dart';
import '../models/mood_activity_profiles.dart';
import '../models/user_preference_context_model.dart';
import '../repositories/assistant_repository.dart';
import 'ai_recommendation_service.dart';
import 'assistant_ai_gateway.dart';
import 'conversation_manager_service.dart';
import 'personalization_engine_service.dart';
import 'user_preference_context_service.dart';

/// Application service orchestrating authenticated AI assistant conversations,
/// MongoDB persistence, personalized catalog grounding, BR-011 idempotency,
/// BR-012 per-user rate limiting, and structured operational logging (Phase 7.1).
class AssistantService {
  AssistantService({
    required this.repository,
    required this.gateway,
    this.config = const AiProviderConfig(),
    this.conversationManager,
    this.preferenceContextService,
    this.personalizationEngine,
    AiRecommendationService? recommendationService,
    DateTime Function()? clock,
    this.logSink,
  }) : _recommendationService =
           recommendationService ??
           AiRecommendationService(repository: repository, config: config),
       _clock = clock ?? (() => DateTime.now().toUtc());

  final AssistantRepository repository;
  final AssistantAiGateway gateway;
  final AiProviderConfig config;
  final ConversationManagerService? conversationManager;
  final UserPreferenceContextService? preferenceContextService;
  final PersonalizationEngineService? personalizationEngine;
  final AiRecommendationService _recommendationService;
  final DateTime Function() _clock;
  final void Function(String)? logSink;

  final Random _random = Random.secure();
  final Map<String, List<DateTime>> _rateLimitBuckets =
      <String, List<DateTime>>{};

  static const List<String> defaultSuggestedPrompts = <String>[
    'Create a transitional playlist for late-night focus',
    'Recommend tracks similar to what I am playing',
    'Build an upbeat workout mix',
    'Preview a punchier drum stem balance',
  ];

  /// Loads the authenticated user's persisted conversation history, optionally
  /// scoped to a single [conversationId].
  Future<Map<String, Object?>> getHistory({
    required String userId,
    int limit = 50,
    String? conversationId,
  }) async {
    final safeLimit = limit.clamp(1, 100);
    final normalizedConvId = _normalizeOptionalId(conversationId);
    if (normalizedConvId != null && conversationManager != null) {
      await conversationManager!.requireOwnedConversation(
        userId: userId,
        conversationId: normalizedConvId,
      );
    }

    final messages = await repository.fetchMessages(
      userId: userId,
      limit: safeLimit,
      conversationId: normalizedConvId,
    );

    List<String> suggestedPrompts = defaultSuggestedPrompts;
    for (final msg in messages.reversed) {
      if (!msg.isUser && msg.suggestedPrompts.isNotEmpty) {
        suggestedPrompts = msg.suggestedPrompts;
        break;
      }
    }

    return <String, Object?>{
      'conversationId': ?normalizedConvId,
      'messages': messages.map((m) => m.toJson()).toList(growable: false),
      'totalCount': messages.length,
      'suggestedPrompts': suggestedPrompts,
      'providerStatus': <String, Object?>{
        'provider': gateway.activeProvider,
        'modelVersion': gateway.activeModel,
        'externalConfigured': gateway.isExternalConfigured,
        'personalizationEnabled': config.personalizationEnabled,
      },
    };
  }

  /// Processes a user prompt through the configured AI gateway, persists the
  /// user + assistant turn to MongoDB `assistant_messages`, updates conversation
  /// metadata when `conversationId` is supplied, and returns both messages.
  ///
  /// Returns `(payload, isReplayed)` so the controller can return HTTP 200 for
  /// BR-011 idempotent replays and HTTP 201 for newly persisted turns.
  Future<({Map<String, Object?> payload, bool isReplayed})> sendMessage({
    required String userId,
    required SendAssistantMessageDto dto,
  }) async {
    final startedAt = _clock();

    // 1. BR-011 idempotency check before consuming rate-limit budget or calling AI.
    if (dto.idempotencyKey != null) {
      final existing = await repository.findByIdempotencyKey(
        userId: userId,
        idempotencyKey: dto.idempotencyKey!,
      );
      final existingUser = existing.where((m) => m.isUser).toList();
      final existingAssistant = existing.where((m) => !m.isUser).toList();
      if (existingUser.isNotEmpty && existingAssistant.isNotEmpty) {
        _logEvent(
          'assistant.send.replayed',
          userId: userId,
          extra:
              'conversationId=${existingAssistant.first.conversationId ?? "default"}',
        );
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

    // 2. Verify conversation ownership when a conversationId is provided.
    final conversationId = dto.conversationId;
    if (conversationId != null && conversationManager != null) {
      await conversationManager!.requireOwnedConversation(
        userId: userId,
        conversationId: conversationId,
      );
    }

    // 3. BR-012 per-user sliding-window rate limiting.
    _enforceRateLimit(userId);

    // 4. Resolve privacy-aware user preference context.
    final preferenceContext = await _resolvePreferences(userId);
    if (preferenceContext != null && !preferenceContext.aiCopilotEnabled) {
      throw const ForbiddenException(
        'AI Assistant is currently disabled in your account preferences.',
      );
    }

    // 5. Load recent user-owned conversation window + personalized catalog tracks.
    final recentMessages = await repository.fetchMessages(
      userId: userId,
      limit: config.conversationHistoryLimit,
      conversationId: conversationId,
    );
    final recommendationResult = await _recommendationService
        .recommendForPrompt(
          prompt: dto.prompt,
          playbackContext: dto.context,
          preferenceContext: preferenceContext,
          limit: config.recommendationLimit,
        );

    final requestId = _generateId('req');
    final AssistantGatewayResult gatewayResult;
    try {
      gatewayResult = await gateway.generateReply(
        AssistantGatewayRequest(
          userId: userId,
          requestId: requestId,
          conversationId: conversationId,
          prompt: dto.prompt,
          recentMessages: recentMessages,
          catalogCandidates: recommendationResult.tracks,
          idempotencyKey: dto.idempotencyKey,
          playbackContext: dto.context,
          preferenceContext: preferenceContext,
        ),
      );
    } catch (error) {
      _logEvent(
        'assistant.send.error',
        userId: userId,
        extra:
            'requestId=$requestId provider=${gateway.activeProvider} error=${error.runtimeType}',
      );
      rethrow;
    }

    final completedAt = _clock();
    final latencyMs = completedAt
        .difference(startedAt)
        .inMilliseconds
        .clamp(0, 600000);
    final assistantTimestamp = completedAt.add(const Duration(milliseconds: 1));

    final userMessage = AssistantMessageRecord(
      messageId: _generateId('msg'),
      userId: userId,
      conversationId: conversationId,
      role: AssistantMessageRole.user,
      content: dto.prompt,
      intent: AssistantIntent.userPrompt,
      idempotencyKey: dto.idempotencyKey,
      createdAt: completedAt,
    );

    final assistantMessage = AssistantMessageRecord(
      messageId: _generateId('msg'),
      userId: userId,
      conversationId: conversationId,
      role: AssistantMessageRole.assistant,
      content: gatewayResult.replyText,
      intent: gatewayResult.intent,
      badgeLabel: gatewayResult.badgeLabel,
      idempotencyKey: dto.idempotencyKey,
      proposal: gatewayResult.proposal,
      stemPreview: gatewayResult.stemPreview,
      suggestedPrompts: gatewayResult.suggestedPrompts,
      provider: gatewayResult.provider,
      modelVersion: gatewayResult.modelVersion,
      personalizationApplied: recommendationResult.personalizationApplied,
      processingLatencyMs: latencyMs,
      metadata: <String, Object?>{
        'requestId': requestId,
        'recommendationStrategy': recommendationResult.strategy,
        'groundedCandidateCount': recommendationResult.tracks.length,
      },
      createdAt: assistantTimestamp,
    );

    await repository.saveMessage(userMessage);
    await repository.saveMessage(assistantMessage);

    if (conversationId != null && conversationManager != null) {
      await conversationManager!.recordTurnActivity(
        userId: userId,
        conversationId: conversationId,
        userPrompt: dto.prompt,
        assistantReply: gatewayResult.replyText,
        playbackContext: dto.context,
      );
    }

    _logEvent(
      'assistant.send.ok',
      userId: userId,
      extra:
          'requestId=$requestId provider=${gatewayResult.provider} '
          'intent=${gatewayResult.intent} latencyMs=$latencyMs '
          'personalized=${recommendationResult.personalizationApplied}',
    );

    return (
      payload: _buildSendPayload(
        userMessage: userMessage,
        assistantMessage: assistantMessage,
        replayed: false,
      ),
      isReplayed: false,
    );
  }

  /// Generates catalog-grounded, privacy-aware personalized recommendations
  /// (`POST /api/v1/assistant/recommendations`).
  Future<Map<String, Object?>> getRecommendations({
    required String userId,
    required AssistantRecommendationRequestDto dto,
  }) async {
    _enforceRateLimit(userId);
    final preferenceContext = await _resolvePreferences(userId);
    final result = await _recommendationService.getPersonalizedRecommendations(
      dto: dto,
      preferenceContext: preferenceContext,
    );
    _logEvent(
      'assistant.recommendations.ok',
      userId: userId,
      extra:
          'count=${result.items.length} strategy=${result.strategy} '
          'personalized=${result.personalizationApplied}',
    );
    return result.toJson();
  }

  /// Generates paginated Phase 7.3 Discovery Category shelves
  /// (`GET /api/v1/assistant/recommendations/feed`).
  Future<Map<String, Object?>> getRecommendationFeed({
    required String userId,
    String? category,
    int limit = 6,
    int page = 1,
  }) async {
    final normalizedCategory = _normalizeOptionalId(category);
    if (normalizedCategory != null &&
        !RecommendationCategoryId.all.contains(normalizedCategory)) {
      throw BadRequestException(
        'Unknown recommendation category "$normalizedCategory".',
        code: 'invalid_recommendation_category',
      );
    }

    _enforceRateLimit(userId);
    final preferenceContext = await _resolvePreferences(userId);
    final feed = await _recommendationService.getDiscoveryFeed(
      userId: userId,
      preferenceContext: preferenceContext,
      category: normalizedCategory,
      limit: limit,
      page: page,
    );
    _logEvent(
      'assistant.recommendations.feed.ok',
      userId: userId,
      extra:
          'sections=${feed.sections.length} personalized=${feed.personalizationApplied} fallback=${feed.isFallback}',
    );
    return feed.toJson();
  }

  /// Returns paginated tracks similar to [trackId] based on artist, genre,
  /// tempo, language, and user listening patterns
  /// (`GET /api/v1/assistant/recommendations/similar/<trackId>`).
  Future<Map<String, Object?>> getSimilarTracks({
    required String userId,
    required String trackId,
    int limit = 6,
    int page = 1,
  }) async {
    final trimmed = trackId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'Track ID is required.',
        code: 'invalid_track_id',
      );
    }

    _enforceRateLimit(userId);
    final preferenceContext = await _resolvePreferences(userId);
    final result = await _recommendationService.getSimilarTracks(
      seedTrackId: trimmed,
      preferenceContext: preferenceContext,
      limit: limit,
      page: page,
    );
    if (result.seedTrack == null) {
      throw const NotFoundException('Seed track not found in catalogue.');
    }
    _logEvent(
      'assistant.recommendations.similar.ok',
      userId: userId,
      extra: 'seedTrackId=$trimmed count=${result.items.length}',
    );
    return result.toJson();
  }

  /// Generates a personalized mood and/or activity music collection
  /// (`GET /api/v1/assistant/recommendations/mood-activity`).
  Future<Map<String, Object?>> getMoodActivityDiscovery({
    required String userId,
    String? mood,
    String? activity,
    int limit = 10,
    int page = 1,
  }) async {
    final cleanMood = _normalizeOptionalId(mood);
    final cleanActivity = _normalizeOptionalId(activity);
    if (cleanMood == null && cleanActivity == null) {
      throw const BadRequestException(
        'Provide at least one "mood" or "activity" query parameter.',
        code: 'missing_mood_or_activity',
      );
    }

    final moodProfile = cleanMood != null
        ? MoodActivityProfiles.findMood(cleanMood)
        : null;
    if (cleanMood != null && moodProfile == null) {
      throw BadRequestException(
        'Unknown mood "$cleanMood".',
        code: 'invalid_mood',
      );
    }

    final activityProfile = cleanActivity != null
        ? MoodActivityProfiles.findActivity(cleanActivity)
        : null;
    if (cleanActivity != null && activityProfile == null) {
      throw BadRequestException(
        'Unknown activity "$cleanActivity".',
        code: 'invalid_activity',
      );
    }

    _enforceRateLimit(userId);
    final preferenceContext = await _resolvePreferences(userId);
    final result = await _recommendationService.discoverByMoodOrActivity(
      mood: moodProfile,
      activity: activityProfile,
      preferenceContext: preferenceContext,
      limit: limit,
      page: page,
    );
    _logEvent(
      'assistant.recommendations.mood_activity.ok',
      userId: userId,
      extra:
          'mood=${moodProfile?.id ?? "none"} activity=${activityProfile?.id ?? "none"} count=${result.items.length}',
    );
    return result.toJson();
  }

  /// Records a single or batched set of listening interactions (Phase 7.5).
  Future<Map<String, Object?>> recordPersonalizationEvents({
    required String userId,
    required RecordListeningEventsDto dto,
  }) async {
    final engine = _requirePersonalizationEngine();
    final result = await engine.recordEvents(userId: userId, dto: dto);
    _logEvent(
      'assistant.personalization.events.ok',
      userId: userId,
      extra: 'recorded=${result['recordedCount']}',
    );
    return result;
  }

  /// Builds the authenticated user's personalized music profile (Phase 7.5).
  Future<Map<String, Object?>> getUserMusicProfile({
    required String userId,
  }) async {
    final engine = _requirePersonalizationEngine();
    final profile = await engine.buildUserMusicProfile(userId);
    return profile.toJson();
  }

  /// Computes personal music insights strictly from collected data (Phase 7.5).
  Future<Map<String, Object?>> getPersonalMusicInsights({
    required String userId,
    int windowDays = 30,
  }) async {
    final engine = _requirePersonalizationEngine();
    final insights = await engine.computePersonalInsights(
      userId: userId,
      windowDays: windowDays,
    );
    return insights.toJson();
  }

  /// Clears all personalization interaction history strictly for [userId].
  Future<Map<String, Object?>> clearPersonalizationHistory({
    required String userId,
  }) async {
    final engine = _requirePersonalizationEngine();
    final result = await engine.clearUserHistory(userId);
    _logEvent(
      'assistant.personalization.history.cleared',
      userId: userId,
      extra: 'deleted=${result['deletedCount']}',
    );
    return result;
  }

  PersonalizationEngineService _requirePersonalizationEngine() {
    final engine = personalizationEngine;
    if (engine == null) {
      throw const ServiceUnavailableException(
        'Personalization engine is not configured on this server.',
        'personalization_unavailable',
      );
    }
    return engine;
  }

  /// Lists owner-scoped AI assistant conversations.
  Future<Map<String, Object?>> listConversations({
    required String userId,
    int limit = 20,
    bool includeArchived = false,
  }) {
    final manager = _requireConversationManager();
    return manager.listConversations(
      userId: userId,
      limit: limit,
      includeArchived: includeArchived,
    );
  }

  /// Creates a new owner-scoped AI assistant conversation thread.
  Future<Map<String, Object?>> createConversation({
    required String userId,
    CreateAssistantConversationDto? dto,
  }) async {
    final manager = _requireConversationManager();
    final created = await manager.createConversation(userId: userId, dto: dto);
    return <String, Object?>{'conversation': created.toJson()};
  }

  /// Fetches a single owner-scoped conversation and its messages.
  Future<Map<String, Object?>> getConversation({
    required String userId,
    required String conversationId,
    int messageLimit = 50,
  }) {
    final manager = _requireConversationManager();
    return manager.getConversation(
      userId: userId,
      conversationId: conversationId,
      messageLimit: messageLimit,
    );
  }

  /// Renames or archives/unarchives an owner-scoped conversation.
  Future<Map<String, Object?>> updateConversation({
    required String userId,
    required String conversationId,
    required UpdateAssistantConversationDto dto,
  }) async {
    final manager = _requireConversationManager();
    final updated = await manager.updateConversation(
      userId: userId,
      conversationId: conversationId,
      dto: dto,
    );
    return <String, Object?>{'conversation': updated.toJson()};
  }

  /// Permanently deletes an owner-scoped conversation and its messages.
  Future<Map<String, Object?>> deleteConversation({
    required String userId,
    required String conversationId,
  }) {
    final manager = _requireConversationManager();
    return manager.deleteConversation(
      userId: userId,
      conversationId: conversationId,
    );
  }

  /// Clears all conversation messages belonging strictly to [userId], or only
  /// those inside [conversationId] when specified.
  Future<Map<String, Object?>> clearHistory({
    required String userId,
    String? conversationId,
  }) async {
    final normalizedConvId = _normalizeOptionalId(conversationId);
    if (normalizedConvId != null && conversationManager != null) {
      await conversationManager!.requireOwnedConversation(
        userId: userId,
        conversationId: normalizedConvId,
      );
    }
    final deletedCount = await repository.clearUserMessages(
      userId,
      conversationId: normalizedConvId,
    );
    return <String, Object?>{
      'conversationId': ?normalizedConvId,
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

  ConversationManagerService _requireConversationManager() {
    final manager = conversationManager;
    if (manager == null) {
      throw const ServiceUnavailableException(
        'Conversation thread management is not configured on this server.',
        'conversations_unavailable',
      );
    }
    return manager;
  }

  Future<UserPreferenceContext?> _resolvePreferences(String userId) async {
    final service = preferenceContextService;
    if (service == null) return null;
    return service.resolveForUser(userId);
  }

  static const int _maxTrackedRateLimitUsers = 5000;

  void _enforceRateLimit(String userId) {
    final limit = config.rateLimitPerMinute;
    if (limit <= 0) return;

    final now = _clock();
    final cutoff = now.subtract(const Duration(minutes: 1));
    if (_rateLimitBuckets.length >= _maxTrackedRateLimitUsers &&
        !_rateLimitBuckets.containsKey(userId)) {
      _rateLimitBuckets.removeWhere(
        (_, timestamps) => timestamps.every((ts) => ts.isBefore(cutoff)),
      );
      while (_rateLimitBuckets.length >= _maxTrackedRateLimitUsers) {
        _rateLimitBuckets.remove(_rateLimitBuckets.keys.first);
      }
    }
    final bucket = _rateLimitBuckets.putIfAbsent(userId, () => <DateTime>[]);
    bucket.removeWhere((ts) => ts.isBefore(cutoff));
    if (bucket.length >= limit) {
      _logEvent('assistant.rate_limit.exceeded', userId: userId);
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
      if (assistantMessage.conversationId != null)
        'conversationId': assistantMessage.conversationId,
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
      'personalizationApplied': assistantMessage.personalizationApplied,
      if (assistantMessage.processingLatencyMs != null)
        'processingLatencyMs': assistantMessage.processingLatencyMs,
      'replayed': replayed,
    };
  }

  String? _normalizeOptionalId(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void _logEvent(String event, {required String userId, String? extra}) {
    final sink = logSink;
    if (sink == null) return;
    final suffix = (extra != null && extra.isNotEmpty) ? ' $extra' : '';
    sink('[${_clock().toIso8601String()}] $event userId=$userId$suffix');
  }

  String _generateId(String prefix) {
    final micros = _clock().microsecondsSinceEpoch.toRadixString(36);
    final rand = _random.nextInt(1 << 30).toRadixString(36);
    return '${prefix}_${micros}_$rand';
  }
}
