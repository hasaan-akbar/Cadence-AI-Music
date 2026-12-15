import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../dto/radio_station_dto.dart';
import '../services/radio_service.dart';

/// HTTP controller for Cadence AI Radio endpoints (`/api/v1/radio`).
class RadioController {
  const RadioController({required this.service, required this.sessionService});

  final RadioService service;
  final AuthSessionService sessionService;

  /// `GET /api/v1/radio/stations?category=<all|curated|artist_radio|focus|generative|custom>&q=<optional>`
  ///
  /// Optional Bearer JWT: guests receive public stations; signed-in users also
  /// receive their private custom stations. Invalid tokens return HTTP 401.
  Future<Response> listStations(Request request) async {
    final userId = await _resolveOptionalUserId(request);
    final query = RadioStationsQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final payload = await service.listStations(query: query, userId: userId);
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/radio/stations/<stationId>` (optional Bearer JWT).
  Future<Response> getStationDetails(Request request, String stationId) async {
    final userId = await _resolveOptionalUserId(request);
    final payload = await service.getStationDetails(
      stationId: stationId,
      userId: userId,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/radio/stations` (strictly authenticated).
  Future<Response> createCustomStation(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = CreateCustomStationDto.fromJson(body);
    final payload = await service.createCustomStation(userId: userId, dto: dto);
    return ApiResponse.created(payload);
  }

  /// `DELETE /api/v1/radio/stations/<stationId>` (strictly authenticated & owner-only).
  Future<Response> deleteCustomStation(
    Request request,
    String stationId,
  ) async {
    final userId = _requireUserId(request);
    final payload = await service.deleteCustomStation(
      userId: userId,
      stationId: stationId,
    );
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
