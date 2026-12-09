import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/update_preferences_dto.dart';
import '../services/user_preferences_service.dart';

/// HTTP controller for `GET` and `PATCH /api/v1/users/me/preferences`.
class UserPreferencesController {
  const UserPreferencesController(this._service);

  final UserPreferencesService _service;

  Future<Response> getMyPreferences(Request request) async {
    final userId = _requireAuthenticatedUserId(request);
    final preferences = await _service.getPreferences(userId);
    return ApiResponse.ok(preferences.toJson());
  }

  Future<Response> updateMyPreferences(Request request) async {
    final userId = _requireAuthenticatedUserId(request);
    final bodyString = await request.readAsString();
    if (bodyString.trim().isEmpty) {
      throw const BadRequestException('Request body must not be empty.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(bodyString);
    } on FormatException {
      throw const BadRequestException('Request body must be valid JSON.');
    }
    if (decoded is! Map<String, Object?>) {
      throw const BadRequestException('Request body must be a JSON object.');
    }

    final dto = UpdatePreferencesDto.fromJson(decoded);
    final updated = await _service.updatePreferences(
      userId: userId,
      update: dto,
    );
    return ApiResponse.ok(updated.toJson());
  }

  static String _requireAuthenticatedUserId(Request request) {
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
}
