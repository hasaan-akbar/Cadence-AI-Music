import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/user_security_dto.dart';
import '../services/user_security_service.dart';

/// HTTP controller for `/api/v1/users/me/security/*` endpoints
/// (SRS FR-AUTH-06, FR-SEC-01, FR-SEC-02, Screen 39).
class UserSecurityController {
  const UserSecurityController(this._service);

  final UserSecurityService _service;

  Future<Response> getSecurityOverview(Request request) async {
    final ctx = _requireAuthContext(request);
    final overview = await _service.getSecurityOverview(
      userId: ctx.userId,
      currentSessionId: ctx.sessionId,
    );
    return ApiResponse.ok(overview.toJson());
  }

  Future<Response> changePassword(Request request) async {
    final ctx = _requireAuthContext(request);
    final body = await _readJsonObject(request);
    final dto = ChangePasswordDto.fromJson(body);
    final result = await _service.changePassword(
      userId: ctx.userId,
      currentSessionId: ctx.sessionId,
      dto: dto,
    );
    return ApiResponse.ok(result);
  }

  Future<Response> revokeSession(Request request, String sessionId) async {
    final ctx = _requireAuthContext(request);
    final result = await _service.revokeSession(
      userId: ctx.userId,
      currentSessionId: ctx.sessionId,
      targetSessionId: sessionId,
    );
    return ApiResponse.ok(result);
  }

  Future<Response> revokeOtherSessions(Request request) async {
    final ctx = _requireAuthContext(request);
    final result = await _service.revokeOtherSessions(
      userId: ctx.userId,
      currentSessionId: ctx.sessionId,
    );
    return ApiResponse.ok(result);
  }

  Future<Response> exportAccountData(Request request) async {
    final ctx = _requireAuthContext(request);
    final exportBundle = await _service.exportAccountData(ctx.userId);
    return ApiResponse.ok(exportBundle.toJson());
  }

  Future<Response> clearListeningHistory(Request request) async {
    final ctx = _requireAuthContext(request);
    final result = await _service.clearListeningHistory(ctx.userId);
    return ApiResponse.ok(result);
  }

  Future<Response> clearSearchHistory(Request request) async {
    final ctx = _requireAuthContext(request);
    final result = await _service.clearSearchHistory(ctx.userId);
    return ApiResponse.ok(result);
  }

  Future<Response> deleteAccount(Request request) async {
    final ctx = _requireAuthContext(request);
    final body = await _readJsonObject(request);
    final dto = DeleteAccountDto.fromJson(body);
    final result = await _service.deleteAccount(userId: ctx.userId, dto: dto);
    return ApiResponse.ok(result);
  }

  static ({String userId, String? sessionId}) _requireAuthContext(
    Request request,
  ) {
    final claims = request.context[authContextKey];
    if (claims is! Map<String, Object?>) {
      throw const UnauthorizedException('Authentication context is missing.');
    }
    final userId = claims['sub'];
    if (userId is! String || userId.isEmpty) {
      throw const UnauthorizedException('Authenticated user ID is missing.');
    }
    final sid = claims['sid'];
    return (
      userId: userId,
      sessionId: (sid is String && sid.isNotEmpty) ? sid : null,
    );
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
