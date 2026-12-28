import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../services/lyrics_service.dart';
import '../services/user_lyrics_service.dart';

/// HTTP controller for Cadence AI Lyrics endpoints (`/api/v1/lyrics`).
class LyricsController {
  const LyricsController({
    required this.service,
    required this.sessionService,
    this.userLyricsService,
  });

  final LyricsService service;
  final AuthSessionService sessionService;
  final UserLyricsService? userLyricsService;

  /// `POST /api/v1/lyrics/translate` (strictly authenticated).
  ///
  /// Translates eligible lyrics into another supported language while preserving
  /// musical structure and persisting each translated variant independently.
  Future<Response> translateLyrics(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final requestId = request.headers['x-request-id'];
    final payload = await service.translateLyrics(
      body: body,
      userId: userId,
      requestId: requestId,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/lyrics/transliterate` (strictly authenticated).
  ///
  /// Forwards Urdu ↔ Roman Urdu transliteration requests to the Python Lyrics
  /// Service using server-side internal API credentials.
  Future<Response> transliterateLyrics(Request request) async {
    _requireUserId(request);
    final body = await _readJsonObject(request);
    final requestId = request.headers['x-request-id'];
    final payload = await service.transliterateLyrics(
      body: body,
      requestId: requestId,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/lyrics/generate` (strictly authenticated).
  ///
  /// Forwards original AI lyrics generation preferences to the Python Lyrics
  /// Service using server-side internal API credentials.
  Future<Response> generateLyrics(Request request) async {
    _requireUserId(request);
    final body = await _readJsonObject(request);
    final requestId = request.headers['x-request-id'];
    final payload = await service.generateLyrics(
      body: body,
      requestId: requestId,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/lyrics/identify` (strictly authenticated).
  ///
  /// Forwards currently playing song metadata to the Python Lyrics Service
  /// using server-side internal API credentials.
  Future<Response> identifyLyrics(Request request) async {
    _requireUserId(request);
    final body = await _readJsonObject(request);
    final requestId = request.headers['x-request-id'];
    final payload = await service.identifyLyrics(
      body: body,
      requestId: requestId,
    );
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/lyrics/tracks/<trackId>?mode=<source|roman|translation>&displayLanguage=<code|>&trackFingerprint=<fp>`
  ///
  /// Optional Bearer JWT: guests receive canonical / shared AI track lyrics;
  /// signed-in users receive their latest personal version if one exists,
  /// otherwise matching display-language variant or canonical lyrics.
  Future<Response> getTrackLyrics(Request request, String trackId) async {
    final userId = await _resolveOptionalUserId(request);
    final q = request.url.queryParameters;
    final payload = await service.getTrackLyrics(
      trackId: trackId,
      userId: userId,
      mode: q['mode'],
      displayLanguage: q['displayLanguage'] ?? q['display_language'],
      trackFingerprint: q['trackFingerprint'] ?? q['track_fingerprint'],
    );
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/lyrics/tracks/<trackId>/variants`
  ///
  /// Lists all saved shared display-language variants for [trackId] without
  /// ever exposing any user's private personal lyrics.
  Future<Response> listTrackVariants(Request request, String trackId) async {
    final q = request.url.queryParameters;
    final payload = await service.listTrackVariants(
      trackId: trackId,
      trackFingerprint: q['trackFingerprint'] ?? q['track_fingerprint'],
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

  // ---------------------------------------------------------------------------
  // Stage 6: Personal Lyrics Library & Editor Persistence (`/api/v1/lyrics`)
  // ---------------------------------------------------------------------------

  UserLyricsService _requireUserLyricsService() {
    final svc = userLyricsService;
    if (svc == null) {
      throw const ServiceUnavailableException(
        'Personal lyrics persistence is not configured.',
        'service_unavailable',
      );
    }
    return svc;
  }

  /// `POST /api/v1/lyrics` (strictly authenticated).
  Future<Response> createUserLyrics(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final payload = await _requireUserLyricsService().createUserLyrics(
      userId: userId,
      body: body,
    );
    return ApiResponse.created(payload);
  }

  /// `GET /api/v1/lyrics` (strictly authenticated, paginated).
  Future<Response> listUserLyrics(Request request) async {
    final userId = _requireUserId(request);
    final q = request.url.queryParameters;
    final payload = await _requireUserLyricsService().listUserLyrics(
      userId: userId,
      pageRaw: q['page'],
      limitRaw: q['limit'],
      search: q['search'],
      sortRaw: q['sort'],
      favoritesOnlyRaw: q['favorites'] ?? q['favorites_only'],
    );
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/lyrics/<id>` (strictly authenticated & owner-only).
  Future<Response> getUserLyricsById(Request request, String lyricsId) async {
    final userId = _requireUserId(request);
    final payload = await _requireUserLyricsService().getUserLyricsById(
      userId: userId,
      lyricsId: lyricsId,
    );
    return ApiResponse.ok(payload);
  }

  /// `PUT /api/v1/lyrics/<id>` (strictly authenticated & owner-only).
  Future<Response> updateUserLyrics(Request request, String lyricsId) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final payload = await _requireUserLyricsService().updateUserLyrics(
      userId: userId,
      lyricsId: lyricsId,
      body: body,
    );
    return ApiResponse.ok(payload);
  }

  /// `DELETE /api/v1/lyrics/<id>` (strictly authenticated & owner-only).
  Future<Response> deleteUserLyrics(Request request, String lyricsId) async {
    final userId = _requireUserId(request);
    final payload = await _requireUserLyricsService().deleteUserLyrics(
      userId: userId,
      lyricsId: lyricsId,
    );
    return ApiResponse.ok(payload);
  }

  /// `PATCH /api/v1/lyrics/<id>/favorite` (strictly authenticated & owner-only).
  Future<Response> updateUserLyricsFavorite(
    Request request,
    String lyricsId,
  ) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final payload = await _requireUserLyricsService().updateFavoriteStatus(
      userId: userId,
      lyricsId: lyricsId,
      body: body,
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
