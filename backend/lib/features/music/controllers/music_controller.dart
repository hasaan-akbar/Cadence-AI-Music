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

  /// `GET /api/v1/music/online/search?q=<query>&field=all|title|artist|album&limit=20&offset=0`
  Future<Response> searchOnlineMusic(Request request) async {
    final params = request.url.queryParameters;
    final query = JamendoService.normalizeSearchQuery(params['q'] ?? '');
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

    final field = (params['field'] ?? 'all').trim().toLowerCase();
    if (!JamendoService.supportedSearchFields.contains(field)) {
      throw BadRequestException(
        'Unsupported search field "$field". Allowed values: '
        '${JamendoService.supportedSearchFields.join(', ')}.',
        code: 'invalid_search_field',
      );
    }

    final limit = _parseLimit(params['limit']);
    final offset = _parseOffset(params['offset']);

    final page = await _jamendoService.searchTracks(
      query: query,
      field: field,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'query': query,
      if (field != 'all') 'field': field,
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

  /// `GET /api/v1/music/online/artists?limit=20&offset=0&order=popularity_week`
  Future<Response> getPopularOnlineArtists(Request request) async {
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

    final page = await _jamendoService.getPopularArtists(
      order: rawOrder,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'sortBy': rawOrder,
      'rankingSource': 'jamendo',
      'artists': page.artists.map((a) => a.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.artists.length,
        'hasMore': page.hasMore,
      },
    });
  }

  /// `GET /api/v1/music/online/artists/<id>`
  Future<Response> getOnlineArtistDetails(Request request, String id) async {
    final trimmedId = _validateNumericId(id, label: 'Artist', code: 'invalid_artist_id');
    final artist = await _jamendoService.getArtistById(trimmedId);
    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'artist': artist.toJson(),
    });
  }

  /// `GET /api/v1/music/online/artists/<id>/tracks?limit=20&offset=0`
  Future<Response> getOnlineArtistTracks(Request request, String id) async {
    final trimmedId = _validateNumericId(id, label: 'Artist', code: 'invalid_artist_id');
    final params = request.url.queryParameters;
    final limit = _parseLimit(params['limit']);
    final offset = _parseOffset(params['offset']);

    final page = await _jamendoService.getArtistTracks(
      artistId: trimmedId,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'artistId': trimmedId,
      'tracks': page.tracks.map((t) => t.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.tracks.length,
        'hasMore': page.hasMore,
      },
    });
  }

  /// `GET /api/v1/music/online/albums?limit=20&offset=0&order=popularity_week`
  Future<Response> getFeaturedOnlineAlbums(Request request) async {
    final params = request.url.queryParameters;
    final limit = _parseLimit(params['limit']);
    final offset = _parseOffset(params['offset']);
    final rawOrder = (params['order'] ?? 'popularity_week').trim().toLowerCase();

    if (!JamendoService.supportedAlbumOrders.contains(rawOrder)) {
      throw BadRequestException(
        'Unsupported order "$rawOrder". Allowed values: '
        '${JamendoService.supportedAlbumOrders.join(', ')}.',
        code: 'invalid_order',
      );
    }

    final page = await _jamendoService.getFeaturedAlbums(
      order: rawOrder,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'sortBy': rawOrder,
      'rankingSource': 'jamendo',
      'albums': page.albums.map((a) => a.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.albums.length,
        'hasMore': page.hasMore,
      },
    });
  }

  /// `GET /api/v1/music/online/albums/<id>`
  Future<Response> getOnlineAlbumDetails(Request request, String id) async {
    final trimmedId = _validateNumericId(id, label: 'Album', code: 'invalid_album_id');
    final album = await _jamendoService.getAlbumById(trimmedId);
    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'album': album.toJson(),
    });
  }

  /// `GET /api/v1/music/online/albums/<id>/tracks?limit=20&offset=0`
  Future<Response> getOnlineAlbumTracks(Request request, String id) async {
    final trimmedId = _validateNumericId(id, label: 'Album', code: 'invalid_album_id');
    final params = request.url.queryParameters;
    final limit = _parseLimit(params['limit']);
    final offset = _parseOffset(params['offset']);

    final page = await _jamendoService.getAlbumTracks(
      albumId: trimmedId,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'jamendo',
      'albumId': trimmedId,
      'tracks': page.tracks.map((t) => t.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.tracks.length,
        'hasMore': page.hasMore,
      },
    });
  }

  String _validateNumericId(
    String raw, {
    required String label,
    required String code,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || !RegExp(r'^\d{1,12}$').hasMatch(trimmed)) {
      throw BadRequestException(
        '$label ID must be a valid numeric Jamendo identifier.',
        code: code,
      );
    }
    return trimmed;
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
