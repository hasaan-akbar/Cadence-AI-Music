import 'package:shelf/shelf.dart';

import '../../../src/shared/exceptions/api_exception.dart';
import '../../../src/shared/responses/api_response.dart';
import '../services/jamendo_service.dart';

/// REST controller for online Jamendo music discovery, search, track details,
/// and genre browsing under `/api/v1/music/online/*`.
class MusicController {
  const MusicController({required JamendoService jamendoService})
    : _jamendoService = jamendoService;

  static const int _maxQueryLength = 120;
  static const int _maxGenreLength = 60;

  final JamendoService _jamendoService;

  /// `GET /api/v1/music/online/search?q=<query>&limit=20&offset=0`
  Future<Response> searchOnlineMusic(Request request) async {
    final params = request.url.queryParameters;
    final query = (params['q'] ?? '').trim();
    if (query.isEmpty) {
      throw const BadRequestException(
        'Query parameter "q" is required and cannot be empty.',
        code: 'invalid_query',
      );
    }
    if (query.length > _maxQueryLength) {
      throw const BadRequestException(
        'Query parameter "q" must be $_maxQueryLength characters or fewer.',
        code: 'invalid_query',
      );
    }

    final limit = _parseLimit(params['limit']);
    final offset = _parseOffset(params['offset']);

    final page = await _jamendoService.searchTracks(
      query: query,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'query': query,
      'tracks': page.tracks.map((t) => t.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.tracks.length,
        'hasMore': page.hasMore,
      },
    });
  }

  /// `GET /api/v1/music/online/trending?limit=20&offset=0&order=popularity_week`
  Future<Response> getTrendingOnlineMusic(Request request) async {
    final params = request.url.queryParameters;
    final limit = _parseLimit(params['limit']);
    final offset = _parseOffset(params['offset']);
    final rawOrder = (params['order'] ?? 'popularity_week').trim().toLowerCase();

    if (!JamendoService.supportedTrendingOrders.contains(rawOrder)) {
      throw BadRequestException(
        'Unsupported order "$rawOrder". Allowed values: '
        '${JamendoService.supportedTrendingOrders.join(', ')}.',
        code: 'invalid_order',
      );
    }

    final page = await _jamendoService.getTrendingTracks(
      order: rawOrder,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'sortBy': rawOrder,
      'tracks': page.tracks.map((t) => t.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.tracks.length,
        'hasMore': page.hasMore,
      },
    });
  }

  /// `GET /api/v1/music/online/track/<id>`
  Future<Response> getOnlineTrackDetails(Request request, String id) async {
    final trimmedId = id.trim();
    if (trimmedId.isEmpty || !RegExp(r'^\d{1,12}$').hasMatch(trimmedId)) {
      throw const BadRequestException(
        'Track ID must be a valid numeric Jamendo track ID.',
        code: 'invalid_track_id',
      );
    }

    final track = await _jamendoService.getTrackById(trimmedId);
    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'track': track.toJson(),
    });
  }

  /// `GET /api/v1/music/online/genres`
  /// `GET /api/v1/music/online/genres?genre=<tag>&limit=20&offset=0`
  Future<Response> getOnlineGenres(Request request) async {
    final params = request.url.queryParameters;
    final requestedGenre = (params['genre'] ?? params['tag'] ?? '').trim();

    if (requestedGenre.length > _maxGenreLength) {
      throw const BadRequestException(
        'Genre parameter must be $_maxGenreLength characters or fewer.',
        code: 'invalid_genre',
      );
    }
    if (requestedGenre.isNotEmpty &&
        !RegExp(r'^[a-zA-Z0-9\s\-_]+$').hasMatch(requestedGenre)) {
      throw const BadRequestException(
        'Genre parameter contains unsupported characters.',
        code: 'invalid_genre',
      );
    }

    final genres = await _jamendoService.getGenres();

    if (requestedGenre.isEmpty) {
      return ApiResponse.ok(<String, Object?>{
        'provider': 'jamendo',
        'genres': genres.map((g) => g.toJson()).toList(growable: false),
        'count': genres.length,
      });
    }

    final limit = _parseLimit(params['limit']);
    final offset = _parseOffset(params['offset']);
    final page = await _jamendoService.getTracksByGenre(
      genre: requestedGenre,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'selectedGenre': requestedGenre.toLowerCase(),
      'genres': genres.map((g) => g.toJson()).toList(growable: false),
      'tracks': page.tracks.map((t) => t.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.tracks.length,
        'hasMore': page.hasMore,
      },
    });
  }

  int _parseLimit(String? raw) {
    if (raw == null || raw.trim().isEmpty) return JamendoService.defaultLimit;
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 1 || parsed > JamendoService.maxLimit) {
      throw const BadRequestException(
        'Parameter "limit" must be an integer between 1 and '
        '${JamendoService.maxLimit}.',
        code: 'invalid_pagination',
      );
    }
    return parsed;
  }

  int _parseOffset(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 0;
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 0 || parsed > 10000) {
      throw const BadRequestException(
        'Parameter "offset" must be a non-negative integer.',
        code: 'invalid_pagination',
      );
    }
    return parsed;
  }
}
