import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../dto/record_play_dto.dart';
import '../services/home_discovery_service.dart';

/// HTTP controller for Home / Music Discovery endpoints (`/api/v1/home/*`).
class HomeController {
  const HomeController({
    required this.discoveryService,
    required this.sessionService,
  });

  final HomeDiscoveryService discoveryService;
  final AuthSessionService sessionService;

  /// `GET /api/v1/home/feed?category=<optional>`
  ///
  /// Supports both authenticated listeners (personalized using Bearer JWT)
  /// and unauthenticated guests (public catalogue feed).
  Future<Response> getHomeFeed(Request request) async {
    String? userId;
    final authHeader = request.headers['authorization'];
    if (authHeader != null && authHeader.trim().isNotEmpty) {
      if (!authHeader.startsWith('Bearer ')) {
        throw const UnauthorizedException('Invalid Authorization header.');
      }
      final token = authHeader.substring('Bearer '.length).trim();
      final claims = await sessionService.verifyBearerToken(token);
      final sub = claims['sub'];
      if (sub is String && sub.isNotEmpty) {
        userId = sub;
      }
    }

    final category = request.url.queryParameters['category'];
    final feed = await discoveryService.getHomeFeed(
      userId: userId,
      category: category,
    );
    return ApiResponse.ok(feed.toJson());
  }

  /// `GET /api/v1/discovery/recommendations?category=<optional>&limit=<optional>`
  ///
  /// Returns personalized track recommendations with explanations derived from
  /// user preferences, liked tracks, and listening history (SRS FR-DISC-01/02).
  Future<Response> getDiscoveryRecommendations(Request request) async {
    String? userId;
    final authHeader = request.headers['authorization'];
    if (authHeader != null && authHeader.trim().isNotEmpty) {
      if (!authHeader.startsWith('Bearer ')) {
        throw const UnauthorizedException('Invalid Authorization header.');
      }
      final token = authHeader.substring('Bearer '.length).trim();
      final claims = await sessionService.verifyBearerToken(token);
      final sub = claims['sub'];
      if (sub is String && sub.isNotEmpty) {
        userId = sub;
      }
    }

    final category = request.url.queryParameters['category'];
    final mood = request.url.queryParameters['mood'];
    final rawLimit = request.url.queryParameters['limit'];
    final limit = int.tryParse(rawLimit ?? '') ?? 20;
    final payload = await discoveryService.getDiscoveryRecommendations(
      userId: userId,
      category: category,
      mood: mood,
      limit: limit,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/home/recently-played` (Bearer JWT required)
  Future<Response> recordRecentlyPlayed(Request request) async {
    final userId = _requireUserId(request);
    final decoded = await _decodeJsonObject(request);
    final dto = RecordPlayDto.fromJson(decoded);
    final recorded = await discoveryService.recordPlay(
      userId: userId,
      dto: dto,
    );
    return ApiResponse.created(<String, Object?>{
      'recorded': recorded,
      'trackId': dto.trackId,
    });
  }

  /// `POST /api/v1/home/tracks/<trackId>/like` (Bearer JWT required)
  Future<Response> toggleTrackLike(Request request, String trackId) async {
    final userId = _requireUserId(request);
    final isLiked = await discoveryService.toggleLike(
      userId: userId,
      trackId: trackId,
    );
    return ApiResponse.ok(<String, Object?>{
      'trackId': trackId,
      'isLiked': isLiked,
    });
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

  static Future<Map<String, Object?>> _decodeJsonObject(Request request) async {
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
    return decoded;
  }
}
