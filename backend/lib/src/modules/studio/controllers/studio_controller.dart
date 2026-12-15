import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../dto/studio_dto.dart';
import '../services/studio_service.dart';

/// HTTP controller for Cadence AI Studio endpoints (`/api/v1/studio`).
class StudioController {
  const StudioController({required this.service, required this.sessionService});

  final StudioService service;
  final AuthSessionService sessionService;

  /// `GET /api/v1/studio/overview` (optional Bearer JWT).
  Future<Response> getOverview(Request request) async {
    final userId = await _resolveOptionalUserId(request);
    final payload = await service.getOverview(userId: userId);
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/studio/tasks` (authenticated).
  Future<Response> listTasks(Request request) async {
    final userId = _requireUserId(request);
    final limit =
        int.tryParse(request.url.queryParameters['limit'] ?? '') ?? 20;
    final payload = await service.listTasks(userId: userId, limit: limit);
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/studio/tasks/<taskId>` (authenticated, owner-only).
  Future<Response> getTask(Request request, String taskId) async {
    final userId = _requireUserId(request);
    final payload = await service.getTask(userId: userId, taskId: taskId);
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/studio/synthesize` (authenticated).
  Future<Response> synthesize(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final headerKey = request.headers['idempotency-key']?.trim();
    final dto = SynthesizeStudioDto.fromJson(
      body,
      headerIdempotencyKey: headerKey,
    );
    final result = await service.synthesize(userId: userId, dto: dto);
    final payload = <String, Object?>{
      'task': result.task.toApiJson(),
      'replayed': result.replayed,
    };
    if (result.replayed) return ApiResponse.ok(payload);
    return result.task.isInProgress
        ? ApiResponse.accepted(payload)
        : ApiResponse.created(payload);
  }

  /// `POST /api/v1/studio/stems` (authenticated).
  Future<Response> isolateStems(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final headerKey = request.headers['idempotency-key']?.trim();
    final dto = IsolateStemsDto.fromJson(body, headerIdempotencyKey: headerKey);
    final result = await service.isolateStems(userId: userId, dto: dto);
    final payload = <String, Object?>{
      'task': result.task.toApiJson(),
      'replayed': result.replayed,
    };
    if (result.replayed) return ApiResponse.ok(payload);
    return result.task.isInProgress
        ? ApiResponse.accepted(payload)
        : ApiResponse.created(payload);
  }

  /// `POST /api/v1/studio/tasks/<taskId>/cancel` (authenticated, owner-only).
  Future<Response> cancelTask(Request request, String taskId) async {
    final userId = _requireUserId(request);
    final payload = await service.cancelTask(userId: userId, taskId: taskId);
    return ApiResponse.ok(payload);
  }

  /// `DELETE /api/v1/studio/tasks/<taskId>` (authenticated, owner-only).
  Future<Response> deleteTask(Request request, String taskId) async {
    final userId = _requireUserId(request);
    final payload = await service.deleteTask(userId: userId, taskId: taskId);
    return ApiResponse.ok(payload);
  }

  Future<String?> _resolveOptionalUserId(Request request) async {
    final header = request.headers['authorization'];
    if (header == null || header.trim().isEmpty) return null;
    if (!header.startsWith('Bearer ')) {
      throw const UnauthorizedException('Invalid Authorization header format.');
    }
    final token = header.substring('Bearer '.length).trim();
    if (token.isEmpty) {
      throw const UnauthorizedException('Bearer token is empty.');
    }
    final claims = await sessionService.verifyBearerToken(token);
    final userId = claims['sub'];
    if (userId is! String || userId.isEmpty) {
      throw const UnauthorizedException('Authenticated user ID is missing.');
    }
    return userId;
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
      throw const BadRequestException('Request body is required.');
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const BadRequestException('Request body must be a JSON object.');
      }
      return decoded;
    } on FormatException {
      throw const BadRequestException('Request body must be valid JSON.');
    }
  }
}
