import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/send_assistant_message_dto.dart';
import '../services/assistant_service.dart';

/// HTTP controller for Cadence AI Assistant endpoints (`/api/v1/assistant`).
///
/// Every endpoint strictly derives `userId` from the verified JWT `sub` claim
/// populated by `authenticationMiddleware` (SRS FR-SEC-01, BR-001, BR-002).
class AssistantController {
  const AssistantController({required this.service});

  final AssistantService service;

  /// `GET /api/v1/assistant/messages?limit=<1..100>`
  Future<Response> getHistory(Request request) async {
    final userId = _requireUserId(request);
    final rawLimit = request.url.queryParameters['limit'];
    final parsedLimit = rawLimit != null ? int.tryParse(rawLimit) : null;
    if (rawLimit != null && (parsedLimit == null || parsedLimit <= 0)) {
      throw const BadRequestException(
        'Query parameter "limit" must be a positive integer.',
      );
    }

    final payload = await service.getHistory(
      userId: userId,
      limit: parsedLimit ?? 50,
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

  /// `DELETE /api/v1/assistant/messages`
  Future<Response> clearHistory(Request request) async {
    final userId = _requireUserId(request);
    final payload = await service.clearHistory(userId: userId);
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
}
