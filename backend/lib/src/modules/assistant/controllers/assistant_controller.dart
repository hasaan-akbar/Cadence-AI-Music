import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/assistant_conversation_dto.dart';
import '../dto/assistant_recommendation_dto.dart';
import '../dto/personalization_event_dto.dart';
import '../dto/send_assistant_message_dto.dart';
import '../services/assistant_service.dart';

/// HTTP controller for Cadence AI Assistant endpoints (`/api/v1/assistant`).
///
/// Every endpoint strictly derives `userId` from the verified JWT `sub` claim
/// populated by `authenticationMiddleware` (SRS FR-SEC-01, BR-001, BR-002).
class AssistantController {
  const AssistantController({required this.service});

  final AssistantService service;

  /// `GET /api/v1/assistant/messages?limit=<1..100>&conversationId=<optional>`
  Future<Response> getHistory(Request request) async {
    final userId = _requireUserId(request);
    final rawLimit = request.url.queryParameters['limit'];
    final parsedLimit = rawLimit != null ? int.tryParse(rawLimit) : null;
    if (rawLimit != null && (parsedLimit == null || parsedLimit <= 0)) {
      throw const BadRequestException(
        'Query parameter "limit" must be a positive integer.',
      );
    }
    final conversationId = request.url.queryParameters['conversationId'];

    final payload = await service.getHistory(
      userId: userId,
      limit: parsedLimit ?? 50,
      conversationId: conversationId,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/assistant/messages`
  Future<Response> sendMessage(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = SendAssistantMessageDto.fromJson(
      body,
      maxPromptLength: service.config.maxPromptLength,
    );
    final result = await service.sendMessage(userId: userId, dto: dto);
    if (result.isReplayed) {
      return ApiResponse.ok(result.payload);
    }
    return ApiResponse.created(result.payload);
  }

  /// `DELETE /api/v1/assistant/messages?conversationId=<optional>`
  Future<Response> clearHistory(Request request) async {
    final userId = _requireUserId(request);
    final conversationId = request.url.queryParameters['conversationId'];
    final payload = await service.clearHistory(
      userId: userId,
      conversationId: conversationId,
    );
    return ApiResponse.ok(payload);
  }

  /// `DELETE /api/v1/assistant/messages/<messageId>`
  Future<Response> deleteMessage(Request request, String messageId) async {
    final userId = _requireUserId(request);
    final payload = await service.deleteMessage(
      userId: userId,
      messageId: messageId,
    );
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/assistant/conversations?limit=<1..50>&includeArchived=<bool>`
  Future<Response> listConversations(Request request) async {
    final userId = _requireUserId(request);
    final rawLimit = request.url.queryParameters['limit'];
    final parsedLimit = rawLimit != null ? int.tryParse(rawLimit) : null;
    if (rawLimit != null && (parsedLimit == null || parsedLimit <= 0)) {
      throw const BadRequestException(
        'Query parameter "limit" must be a positive integer.',
      );
    }
    final includeArchived =
        request.url.queryParameters['includeArchived']?.toLowerCase() == 'true';

    final payload = await service.listConversations(
      userId: userId,
      limit: parsedLimit ?? 20,
      includeArchived: includeArchived,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/assistant/conversations`
  Future<Response> createConversation(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readOptionalJsonObject(request);
    final dto = CreateAssistantConversationDto.fromJson(body);
    final payload = await service.createConversation(userId: userId, dto: dto);
    return ApiResponse.created(payload);
  }

  /// `GET /api/v1/assistant/conversations/<conversationId>?limit=<1..100>`
  Future<Response> getConversation(
    Request request,
    String conversationId,
  ) async {
    final userId = _requireUserId(request);
    final rawLimit = request.url.queryParameters['limit'];
    final parsedLimit = rawLimit != null ? int.tryParse(rawLimit) : null;
    if (rawLimit != null && (parsedLimit == null || parsedLimit <= 0)) {
      throw const BadRequestException(
        'Query parameter "limit" must be a positive integer.',
      );
    }
    final payload = await service.getConversation(
      userId: userId,
      conversationId: conversationId,
      messageLimit: parsedLimit ?? 50,
    );
    return ApiResponse.ok(payload);
  }

  /// `PATCH /api/v1/assistant/conversations/<conversationId>`
  Future<Response> updateConversation(
    Request request,
    String conversationId,
  ) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = UpdateAssistantConversationDto.fromJson(body);
    final payload = await service.updateConversation(
      userId: userId,
      conversationId: conversationId,
      dto: dto,
    );
    return ApiResponse.ok(payload);
  }

  /// `DELETE /api/v1/assistant/conversations/<conversationId>`
  Future<Response> deleteConversation(
    Request request,
    String conversationId,
  ) async {
    final userId = _requireUserId(request);
    final payload = await service.deleteConversation(
      userId: userId,
      conversationId: conversationId,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/assistant/recommendations`
  Future<Response> getRecommendations(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readOptionalJsonObject(request);
    final dto = AssistantRecommendationRequestDto.fromJson(
      body,
      maxPromptLength: service.config.maxPromptLength,
      defaultLimit: service.config.recommendationLimit,
    );
    final payload = await service.getRecommendations(userId: userId, dto: dto);
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/assistant/recommendations/feed?limit=6&page=1&category=<optional>`
  Future<Response> getRecommendationFeed(Request request) async {
    final userId = _requireUserId(request);
    final limit = _parsePositiveIntParam(
      request.url.queryParameters['limit'],
      name: 'limit',
      defaultValue: service.config.recommendationLimit,
      max: 20,
    );
    final page = _parsePositiveIntParam(
      request.url.queryParameters['page'],
      name: 'page',
      defaultValue: 1,
      max: 50,
    );
    final category = request.url.queryParameters['category'];

    final payload = await service.getRecommendationFeed(
      userId: userId,
      category: category,
      limit: limit,
      page: page,
    );
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/assistant/recommendations/similar/<trackId>?limit=6&page=1`
  Future<Response> getSimilarTracks(Request request, String trackId) async {
    final userId = _requireUserId(request);
    final limit = _parsePositiveIntParam(
      request.url.queryParameters['limit'],
      name: 'limit',
      defaultValue: service.config.recommendationLimit,
      max: 20,
    );
    final page = _parsePositiveIntParam(
      request.url.queryParameters['page'],
      name: 'page',
      defaultValue: 1,
      max: 50,
    );

    final payload = await service.getSimilarTracks(
      userId: userId,
      trackId: trackId,
      limit: limit,
      page: page,
    );
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/assistant/recommendations/mood-activity?mood=<id>&activity=<id>&limit=10&page=1`
  Future<Response> getMoodActivityDiscovery(Request request) async {
    final userId = _requireUserId(request);
    final limit = _parsePositiveIntParam(
      request.url.queryParameters['limit'],
      name: 'limit',
      defaultValue: 10,
      max: 20,
    );
    final page = _parsePositiveIntParam(
      request.url.queryParameters['page'],
      name: 'page',
      defaultValue: 1,
      max: 50,
    );
    final mood = request.url.queryParameters['mood'];
    final activity = request.url.queryParameters['activity'];

    final payload = await service.getMoodActivityDiscovery(
      userId: userId,
      mood: mood,
      activity: activity,
      limit: limit,
      page: page,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/assistant/personalization/events`
  Future<Response> recordPersonalizationEvents(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = RecordListeningEventsDto.fromJson(body);
    final payload = await service.recordPersonalizationEvents(
      userId: userId,
      dto: dto,
    );
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/assistant/personalization/profile`
  Future<Response> getUserMusicProfile(Request request) async {
    final userId = _requireUserId(request);
    final payload = await service.getUserMusicProfile(userId: userId);
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/assistant/personalization/insights?days=30`
  Future<Response> getPersonalMusicInsights(Request request) async {
    final userId = _requireUserId(request);
    final days = _parsePositiveIntParam(
      request.url.queryParameters['days'],
      name: 'days',
      defaultValue: 30,
      max: 365,
    );
    final payload = await service.getPersonalMusicInsights(
      userId: userId,
      windowDays: days,
    );
    return ApiResponse.ok(payload);
  }

  /// `DELETE /api/v1/assistant/personalization/history`
  Future<Response> clearPersonalizationHistory(Request request) async {
    final userId = _requireUserId(request);
    final payload = await service.clearPersonalizationHistory(userId: userId);
    return ApiResponse.ok(payload);
  }

  int _parsePositiveIntParam(
    String? raw, {
    required String name,
    required int defaultValue,
    required int max,
  }) {
    if (raw == null || raw.trim().isEmpty) return defaultValue;
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed <= 0 || parsed > max) {
      throw BadRequestException(
        'Query parameter "$name" must be an integer between 1 and $max.',
      );
    }
    return parsed;
  }

  String _requireUserId(Request request) {
    final claims = request.context[authContextKey];
    if (claims is! Map<String, Object?>) {
      throw const UnauthorizedException('Authentication is required.');
    }
    final userId = claims['sub'];
    if (userId is! String || userId.isEmpty) {
      throw const UnauthorizedException('Authenticated user ID is missing.');
    }
    return userId;
  }

  Future<Map<String, dynamic>> _readJsonObject(Request request) async {
    final raw = await request.readAsString();
    if (raw.trim().isEmpty) {
      throw const BadRequestException('Request body cannot be empty.');
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const BadRequestException('Request body must be a JSON object.');
      }
      return decoded;
    } on FormatException {
      throw const BadRequestException('Invalid JSON payload.');
    }
  }

  Future<Map<String, dynamic>> _readOptionalJsonObject(Request request) async {
    final raw = await request.readAsString();
    if (raw.trim().isEmpty) {
      return const <String, dynamic>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const BadRequestException('Request body must be a JSON object.');
      }
      return decoded;
    } on FormatException {
      throw const BadRequestException('Invalid JSON payload.');
    }
  }
}
