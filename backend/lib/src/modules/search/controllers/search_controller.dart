import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../dto/save_recent_search_dto.dart';
import '../services/search_service.dart';

/// HTTP controller for Search & Explore endpoints (`/api/v1/search/*`).
class SearchController {
  const SearchController({
    required this.searchService,
    required this.sessionService,
  });

  final SearchService searchService;
  final AuthSessionService sessionService;

  /// `GET /api/v1/search?q=<query>&type=<...>&types=<csv>&sort=<...>&genre=<...>&minBpm=<int>&maxBpm=<int>&tuningHz=<int>&aiOnly=<bool>&losslessOnly=<bool>&instrumentalOnly=<bool>&moods=<csv>&timeline=<...>&save=<bool>`
  Future<Response> queryCatalog(Request request) async {
    final userId = await _optionalUserId(request);
    final qp = request.url.queryParameters;
    final q = qp['q'] ?? '';
    final type = qp['type'];
    final types = _splitCsv(qp['types']);
    final sort = qp['sort'];
    final genre = qp['genre'];
    final minBpm = int.tryParse(qp['minBpm'] ?? '');
    final maxBpm = int.tryParse(qp['maxBpm'] ?? '');
    final tuningHz = int.tryParse(qp['tuningHz'] ?? '');
    final aiOnly = qp['aiOnly'] == 'true';
    final losslessOnly = qp['losslessOnly'] == 'true';
    final instrumentalOnly = qp['instrumentalOnly'] == 'true';
    final moods = _splitCsv(qp['moods']);
    final timeline = qp['timeline'];
    final page = int.tryParse(qp['page'] ?? '') ?? 1;
    final limit = int.tryParse(qp['limit'] ?? '') ?? 20;
    final save = qp['save'] == 'true';

    final result = await searchService.search(
      rawQuery: q,
      type: type,
      types: types,
      sort: sort,
      genre: genre,
      minBpm: minBpm,
      maxBpm: maxBpm,
      tuningHz: tuningHz,
      aiOnly: aiOnly,
      losslessOnly: losslessOnly,
      instrumentalOnly: instrumentalOnly,
      moods: moods,
      timeline: timeline,
      userId: userId,
      page: page,
      limit: limit,
      saveHistory: save,
    );
    return ApiResponse.ok(result);
  }

  static List<String> _splitCsv(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String>[];
    return raw
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }

  /// `GET /api/v1/search/explore`
  Future<Response> getExplore(Request request) async {
    final userId = await _optionalUserId(request);
    final payload = await searchService.getExplorePayload(userId: userId);
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/search/recent?limit=<int>` (Bearer JWT required)
  Future<Response> getRecentSearches(Request request) async {
    final userId = _requireUserId(request);
    final limit =
        int.tryParse(request.url.queryParameters['limit'] ?? '') ?? 25;
    final items = await searchService.listRecentSearches(userId, limit: limit);
    return ApiResponse.ok(<String, Object?>{'recentSearches': items});
  }

  /// `POST /api/v1/search/recent` (Bearer JWT required)
  Future<Response> saveRecentSearch(Request request) async {
    final userId = _requireUserId(request);
    final decoded = await _decodeJsonObject(request);
    final dto = SaveRecentSearchDto.fromJson(decoded);
    final saved = await searchService.saveRecentSearch(
      userId: userId,
      dto: dto,
    );
    return ApiResponse.created(saved);
  }

  /// `DELETE /api/v1/search/recent/<searchId>` (Bearer JWT required)
  Future<Response> deleteRecentSearch(Request request, String searchId) async {
    final userId = _requireUserId(request);
    await searchService.deleteRecentSearch(userId: userId, searchId: searchId);
    return ApiResponse.ok(<String, Object?>{'deleted': true});
  }

  /// `DELETE /api/v1/search/recent` (Bearer JWT required)
  Future<Response> clearRecentSearches(Request request) async {
    final userId = _requireUserId(request);
    await searchService.clearRecentSearches(userId);
    return ApiResponse.ok(<String, Object?>{'cleared': true});
  }

  Future<String?> _optionalUserId(Request request) async {
    final authHeader = request.headers['authorization'];
    if (authHeader == null || authHeader.trim().isEmpty) return null;
    if (!authHeader.startsWith('Bearer ')) {
      throw const UnauthorizedException('Invalid Authorization header.');
    }
    final token = authHeader.substring('Bearer '.length).trim();
    final claims = await sessionService.verifyBearerToken(token);
    final sub = claims['sub'];
    return (sub is String && sub.isNotEmpty) ? sub : null;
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
