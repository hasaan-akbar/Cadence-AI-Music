import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/update_profile_dto.dart';
import '../services/user_profile_service.dart';

/// HTTP controller for `GET` and `PATCH /api/v1/users/me` (SRS FR-AUTH-05, §11.2).
class UserProfileController {
  const UserProfileController(this._service);

  final UserProfileService _service;

  Future<Response> getMyProfile(Request request) async {
    final userId = _requireAuthenticatedUserId(request);
    final profile = await _service.getProfile(userId);
    return ApiResponse.ok(profile.toJson());
  }

  Future<Response> updateMyProfile(Request request) async {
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

    final dto = UpdateProfileDto.fromJson(decoded);
    final updated = await _service.updateProfile(userId: userId, update: dto);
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
