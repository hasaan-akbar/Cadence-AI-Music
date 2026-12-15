import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../services/lyrics_service.dart';

/// HTTP controller for Cadence AI Lyrics endpoints (`/api/v1/lyrics`).
class LyricsController {
  const LyricsController({required this.service, required this.sessionService});

  final LyricsService service;
  final AuthSessionService sessionService;

  /// `GET /api/v1/lyrics/tracks/<trackId>?mode=<source|roman|translation>`
  ///
  /// Optional Bearer JWT: guests receive canonical track lyrics; signed-in
  /// users receive their latest personal version if one exists, otherwise
  /// canonical lyrics. Invalid Bearer tokens return HTTP 401.
  Future<Response> getTrackLyrics(Request request, String trackId) async {
    final userId = await _resolveOptionalUserId(request);
    final mode = request.url.queryParameters['mode'];
    final payload = await service.getTrackLyrics(
      trackId: trackId,
      userId: userId,
      mode: mode,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/lyrics/tracks/<trackId>/versions` (strictly authenticated).
  Future<Response> savePersonalVersion(Request request, String trackId) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final payload = await service.savePersonalVersion(
      trackId: trackId,
      userId: userId,
      body: body,
    );
    return ApiResponse.created(payload);
  }

  /// `GET /api/v1/lyrics/tracks/<trackId>/versions` (strictly authenticated).
  Future<Response> listPersonalVersions(Request request, String trackId) async {
    final userId = _requireUserId(request);
    final payload = await service.listPersonalVersions(
      trackId: trackId,
      userId: userId,
    );
    return ApiResponse.ok(payload);
  }

  /// `PUT /api/v1/lyrics/tracks/<trackId>/versions/<lyricsId>`
  /// (strictly authenticated & owner-only; canonical lyrics are immutable).
  Future<Response> updatePersonalVersion(
    Request request,
    String trackId,
    String lyricsId,
  ) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final payload = await service.updatePersonalVersion(
      trackId: trackId,
      lyricsId: lyricsId,
      userId: userId,
      body: body,
    );
    return ApiResponse.ok(payload);
  }

  /// `PATCH /api/v1/lyrics/tracks/<trackId>/versions/<lyricsId>`
  /// (strictly authenticated & owner-only).
  Future<Response> renamePersonalVersion(
    Request request,
    String trackId,
    String lyricsId,
  ) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final versionName = body['versionName'] as String? ?? '';
    final payload = await service.renamePersonalVersion(
      trackId: trackId,
      lyricsId: lyricsId,
      userId: userId,
      versionName: versionName,
    );
    return ApiResponse.ok(payload);
  }

  /// `DELETE /api/v1/lyrics/tracks/<trackId>/versions/<lyricsId>`
  /// (strictly authenticated & owner-only).
  Future<Response> deletePersonalVersion(
    Request request,
    String trackId,
    String lyricsId,
  ) async {
    final userId = _requireUserId(request);
    final payload = await service.deletePersonalVersion(
      trackId: trackId,
      lyricsId: lyricsId,
      userId: userId,
    );
    return ApiResponse.ok(payload);
  }

  Future<String?> _resolveOptionalUserId(Request request) async {
    final authHeader = request.headers['authorization'];
    if (authHeader == null || authHeader.trim().isEmpty) {
      return null;
    }
    const prefix = 'Bearer ';
    if (!authHeader.startsWith(prefix)) {
      throw const UnauthorizedException('Invalid Authorization header format.');
    }
    final token = authHeader.substring(prefix.length).trim();
    if (token.isEmpty) {
      throw const UnauthorizedException('Bearer token is missing.');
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
