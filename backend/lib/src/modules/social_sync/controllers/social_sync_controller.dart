import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/social_sync_dto.dart';
import '../services/social_sync_service.dart';

/// HTTP controller for strictly authenticated `/api/v1/social-sync/*` routes.
class SocialSyncController {
  const SocialSyncController(this._service);

  final SocialSyncService _service;

  Future<Response> getOverview(Request request) async {
    final userId = _requireUserId(request);
    final payload = await _service.getOverview(userId);
    return ApiResponse.ok(payload);
  }

  Future<Response> createSession(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = CreateSyncSessionDto.fromJson(body);
    final payload = await _service.createSession(userId: userId, dto: dto);
    return ApiResponse.created(payload);
  }

  Future<Response> joinSession(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = JoinSyncSessionDto.fromJson(body);
    final payload = await _service.joinByInviteCode(userId: userId, dto: dto);
    return ApiResponse.ok(payload);
  }

  Future<Response> getSession(Request request, String sessionId) async {
    final userId = _requireUserId(request);
    final payload = await _service.getSession(
      userId: userId,
      sessionId: sessionId,
    );
    return ApiResponse.ok(payload);
  }

  Future<Response> updatePlayback(Request request, String sessionId) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = UpdateSyncPlaybackDto.fromJson(body);
    final payload = await _service.updatePlayback(
      userId: userId,
      sessionId: sessionId,
      dto: dto,
    );
    return ApiResponse.ok(payload);
  }

  Future<Response> leaveSession(Request request, String sessionId) async {
    final userId = _requireUserId(request);
    final payload = await _service.leaveSession(
      userId: userId,
      sessionId: sessionId,
    );
    return ApiResponse.ok(payload);
  }

  Future<Response> endSession(Request request, String sessionId) async {
    final userId = _requireUserId(request);
    final payload = await _service.endSession(
      userId: userId,
      sessionId: sessionId,
    );
    return ApiResponse.ok(payload);
  }

  static String _requireUserId(Request request) {
    final claims = request.context[authContextKey];
    if (claims is! Map<String, Object?>) {
      throw const UnauthorizedException('Authentication context is missing.');
    }
    final userId = claims['sub'];
    if (userId is! String || userId.isEmpty) {
      throw const UnauthorizedException('Authenticated user ID is missing.');
    }
    return userId;
  }

  static Future<Map<String, Object?>> _readJsonObject(Request request) async {
    final raw = await request.readAsString();
    if (raw.trim().isEmpty) {
      throw const BadRequestException('Request body must not be empty.');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const BadRequestException('Request body must be valid JSON.');
    }
    if (decoded is! Map<String, Object?>) {
      throw const BadRequestException('Request body must be a JSON object.');
    }
    return decoded;
  }
}
