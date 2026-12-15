import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../dto/sponsored_audio_dto.dart';
import '../services/sponsored_audio_service.dart';

/// HTTP controller for `/api/v1/sponsored-audio/*` (SRS Screen 44).
class SponsoredAudioController {
  const SponsoredAudioController({
    required this.service,
    required this.sessionService,
  });

  final SponsoredAudioService service;
  final AuthSessionService sessionService;

  /// `GET /api/v1/sponsored-audio/status` (guest-safe; checks verified
  /// MongoDB subscription entitlement & consent when Bearer JWT is supplied).
  Future<Response> getStatus(Request request) async {
    final userId = await _optionalUserId(request);
    final payload = await service.getStatus(userId: userId);
    return ApiResponse.ok(payload);
  }

  /// `PATCH /api/v1/sponsored-audio/consent` (strictly authenticated).
  Future<Response> updateConsent(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = UpdateSponsoredConsentDto.fromJson(body);
    final payload = await service.updateConsent(userId: userId, dto: dto);
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/sponsored-audio/offers/<campaignId>/save` (authenticated).
  Future<Response> saveOffer(Request request, String campaignId) async {
    final userId = _requireUserId(request);
    final payload = await service.saveOffer(
      userId: userId,
      campaignId: campaignId,
    );
    return ApiResponse.ok(payload);
  }

  /// `DELETE /api/v1/sponsored-audio/offers/<campaignId>` (authenticated).
  Future<Response> removeOffer(Request request, String campaignId) async {
    final userId = _requireUserId(request);
    final payload = await service.removeOffer(
      userId: userId,
      campaignId: campaignId,
    );
    return ApiResponse.ok(payload);
  }

  Future<String?> _optionalUserId(Request request) async {
    final authHeader = request.headers['authorization'];
    if (authHeader == null || !authHeader.startsWith('Bearer ')) {
      return null;
    }
    final token = authHeader.substring('Bearer '.length).trim();
    if (token.isEmpty) return null;
    final claims = await sessionService.verifyBearerToken(token);
    final sub = claims['sub'];
    return sub is String && sub.isNotEmpty ? sub : null;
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
