import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/notifications_dto.dart';
import '../services/notifications_service.dart';

/// HTTP controller for `/api/v1/notifications/*` endpoints
/// (SRS FR-NOT-01, Screen 26, §12.4).
class NotificationsController {
  const NotificationsController(this._service);

  final NotificationsService _service;

  Future<Response> listNotifications(Request request) async {
    final userId = _requireUserId(request);
    final query = ListNotificationsQueryDto.fromQuery(
      request.url.queryParameters,
    );
    final payload = await _service.getNotificationsInbox(
      userId: userId,
      query: query,
    );
    return ApiResponse.ok(payload);
  }

  Future<Response> markAsRead(Request request, String notificationId) async {
    final userId = _requireUserId(request);
    final updated = await _service.markAsRead(
      userId: userId,
      notificationId: notificationId,
    );
    return ApiResponse.ok(updated.toApiJson());
  }

  Future<Response> markAllAsRead(Request request) async {
    final userId = _requireUserId(request);
    final result = await _service.markAllAsRead(userId);
    return ApiResponse.ok(result);
  }

  Future<Response> deleteNotification(
    Request request,
    String notificationId,
  ) async {
    final userId = _requireUserId(request);
    final result = await _service.deleteNotification(
      userId: userId,
      notificationId: notificationId,
    );
    return ApiResponse.ok(result);
  }

  Future<Response> clearAll(Request request) async {
    final userId = _requireUserId(request);
    final result = await _service.clearAll(userId);
    return ApiResponse.ok(result);
  }

  Future<Response> getPreferences(Request request) async {
    final userId = _requireUserId(request);
    final prefs = await _service.getPreferences(userId);
    return ApiResponse.ok(prefs.toJson());
  }

  Future<Response> updatePreferences(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = UpdateNotificationPreferencesDto.fromJson(body);
    final updated = await _service.updatePreferences(
      userId: userId,
      update: dto,
    );
    return ApiResponse.ok(updated.toJson());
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
