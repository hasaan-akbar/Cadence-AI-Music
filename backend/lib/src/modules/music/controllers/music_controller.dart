import 'package:shelf/shelf.dart';

import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../models/online_track.dart';
import '../services/audius_service.dart';
import '../services/jamendo_service.dart';

/// REST controller for online Jamendo and Audius music discovery, search,
/// track details, stream resolution, and catalog browsing under
/// `/api/v1/music/online/*`.
class MusicController {
  const MusicController({
    required this._jamendoService,
    this._audiusService,
  });

  static const int _maxQueryLength = 120;
  static const int _maxGenreLength = 60;
  static const Set<String> _supportedProviders = <String>{
    'jamendo',
    'audius',
    'all',
  };

  final JamendoService _jamendoService;
  final AudiusService? _audiusService;

  /// `GET /api/v1/music/online/search?q=<query>&provider=jamendo|audius|all&field=all|title|artist|album&limit=20&offset=0`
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

    final provider = _parseProvider(params['provider']);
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

    if (provider == 'audius') {
      final audius = _requireAudiusService();
      final page = await audius.searchTracks(
        query: query,
        limit: limit,
        offset: offset,
      );
      return ApiResponse.ok(<String, Object?>{
        'provider': 'audius',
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

    if (provider == 'all') {
      return _searchAllProviders(
        query: query,
        field: field,
        limit: limit,
        offset: offset,
      );
    }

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

  Future<Response> _searchAllProviders({
    required String query,
    required String field,
    required int limit,
    required int offset,
  }) async {
    final perProviderLimit = (limit / 2).ceil().clamp(1, JamendoService.maxLimit);
    List<OnlineTrack> jamendoTracks = const <OnlineTrack>[];
    List<OnlineTrack> audiusTracks = const <OnlineTrack>[];
    var jamendoHasMore = false;
    var audiusHasMore = false;
    var jamendoStatus = 'ok';
    var audiusStatus = _audiusService == null || !_audiusService.isConfigured
        ? 'unconfigured'
        : 'ok';
    Object? jamendoError;
    Object? audiusError;

    final futures = <Future<void>>[
      () async {
        try {
          final page = await _jamendoService.searchTracks(
            query: query,
            field: field,
            limit: perProviderLimit,
            offset: offset,
          );
          jamendoTracks = page.tracks;
          jamendoHasMore = page.hasMore;
        } catch (e) {
          jamendoStatus = 'error';
          jamendoError = e;
        }
      }(),
      if (_audiusService != null && _audiusService.isConfigured)
        () async {
          try {
            final page = await _audiusService.searchTracks(
              query: query,
              limit: perProviderLimit,
              offset: offset,
            );
            audiusTracks = page.tracks;
            audiusHasMore = page.hasMore;
          } catch (e) {
            audiusStatus = 'error';
            audiusError = e;
          }
        }(),
    ];

    await Future.wait<void>(futures);

    // If every attempted provider failed, propagate the primary error.
    if (jamendoStatus == 'error' &&
        (audiusStatus == 'error' || audiusStatus == 'unconfigured')) {
      if (jamendoError is ApiException) throw jamendoError!;
      if (audiusError is ApiException) throw audiusError!;
      throw const ServiceUnavailableException(
        'Online music providers are temporarily unavailable.',
        'online_providers_unavailable',
      );
    }

    // Interleave results so both catalogs are represented fairly.
    final combined = <OnlineTrack>[];
    final maxLen = jamendoTracks.length > audiusTracks.length
        ? jamendoTracks.length
        : audiusTracks.length;
    for (var i = 0; i < maxLen && combined.length < limit; i++) {
      if (i < jamendoTracks.length && combined.length < limit) {
        combined.add(jamendoTracks[i]);
      }
      if (i < audiusTracks.length && combined.length < limit) {
        combined.add(audiusTracks[i]);
      }
    }

    return ApiResponse.ok(<String, Object?>{
      'provider': 'all',
      'query': query,
      if (field != 'all') 'field': field,
      'providerStatus': <String, String>{
        'jamendo': jamendoStatus,
        'audius': audiusStatus,
      },
      'tracks': combined.map((t) => t.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': limit,
        'offset': offset,
        'count': combined.length,
        'hasMore': jamendoHasMore || audiusHasMore,
      },
    });
  }

  /// `GET /api/v1/music/online/trending?provider=jamendo|audius|all&limit=20&offset=0&order=popularity_week`
  Future<Response> getTrendingOnlineMusic(Request request) async {
    final params = request.url.queryParameters;
    final provider = _parseProvider(params['provider']);
    final limit = _parseLimit(params['limit']);
    final offset = _parseOffset(params['offset']);
    final rawOrder = (params['order'] ?? 'popularity_week').trim().toLowerCase();

    if (provider == 'audius') {
      final audius = _requireAudiusService();
      final time = AudiusService.normalizeTrendingTime(
        params['time'] ?? rawOrder,
      );
      final genre = params['genre']?.trim();
      final page = await audius.getTrendingTracks(
        time: time,
        genre: genre,
        limit: limit,
        offset: offset,
      );
      return ApiResponse.ok(<String, Object?>{
        'provider': 'audius',
        'sortBy': time,
        'tracks': page.tracks.map((t) => t.toJson()).toList(growable: false),
        'pagination': <String, Object?>{
          'limit': page.limit,
          'offset': page.offset,
          'count': page.tracks.length,
          'hasMore': page.hasMore,
        },
      });
    }

    if (!JamendoService.supportedTrendingOrders.contains(rawOrder)) {
      throw BadRequestException(
        'Unsupported order "$rawOrder". Allowed values: '
        '${JamendoService.supportedTrendingOrders.join(', ')}.',
        code: 'invalid_order',
      );
    }

    if (provider == 'all') {
      final perProviderLimit = (limit / 2).ceil().clamp(
        1,
        JamendoService.maxLimit,
      );
      List<OnlineTrack> jamendoTracks = const <OnlineTrack>[];
      List<OnlineTrack> audiusTracks = const <OnlineTrack>[];
      var jamendoHasMore = false;
      var audiusHasMore = false;
      var jamendoStatus = 'ok';
      var audiusStatus = _audiusService == null || !_audiusService.isConfigured
          ? 'unconfigured'
          : 'ok';

      await Future.wait<void>(<Future<void>>[
        () async {
          try {
            final page = await _jamendoService.getTrendingTracks(
              order: rawOrder,
              limit: perProviderLimit,
              offset: offset,
            );
            jamendoTracks = page.tracks;
            jamendoHasMore = page.hasMore;
          } catch (_) {
            jamendoStatus = 'error';
          }
        }(),
        if (_audiusService != null && _audiusService.isConfigured)
          () async {
            try {
              final page = await _audiusService.getTrendingTracks(
                time: AudiusService.normalizeTrendingTime(rawOrder),
                limit: perProviderLimit,
                offset: offset,
              );
              audiusTracks = page.tracks;
              audiusHasMore = page.hasMore;
            } catch (_) {
              audiusStatus = 'error';
            }
          }(),
      ]);

      final combined = <OnlineTrack>[];
      final maxLen = jamendoTracks.length > audiusTracks.length
          ? jamendoTracks.length
          : audiusTracks.length;
      for (var i = 0; i < maxLen && combined.length < limit; i++) {
        if (i < jamendoTracks.length && combined.length < limit) {
          combined.add(jamendoTracks[i]);
        }
        if (i < audiusTracks.length && combined.length < limit) {
          combined.add(audiusTracks[i]);
        }
      }

      return ApiResponse.ok(<String, Object?>{
        'provider': 'all',
        'sortBy': rawOrder,
        'providerStatus': <String, String>{
          'jamendo': jamendoStatus,
          'audius': audiusStatus,
        },
        'tracks': combined.map((t) => t.toJson()).toList(growable: false),
        'pagination': <String, Object?>{
          'limit': limit,
          'offset': offset,
          'count': combined.length,
          'hasMore': jamendoHasMore || audiusHasMore,
        },
      });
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

  // ---------------------------------------------------------------------------
  // Audius REST API v1 Endpoints (`/api/v1/music/online/audius/*`)
  // ---------------------------------------------------------------------------

  /// `GET /api/v1/music/online/audius/search?q=<query>&limit=20&offset=0`
  Future<Response> searchAudiusTracks(Request request) async {
    final audius = _requireAudiusService();
    final params = request.url.queryParameters;
    final query = AudiusService.normalizeSearchQuery(
      params['q'] ?? params['query'] ?? '',
    );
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

    final page = await audius.searchTracks(
      query: query,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'audius',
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

  /// `GET /api/v1/music/online/audius/trending?time=week|month|year|allTime&genre=...&limit=20&offset=0`
  Future<Response> getTrendingAudiusTracks(Request request) async {
    final audius = _requireAudiusService();
    final params = request.url.queryParameters;
    final limit = _parseLimit(params['limit']);
    final offset = _parseOffset(params['offset']);
    final time = AudiusService.normalizeTrendingTime(
      params['time'] ?? params['order'],
    );
    final genre = params['genre']?.trim();

    final page = await audius.getTrendingTracks(
      time: time,
      genre: genre,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'audius',
      'sortBy': time,
      'tracks': page.tracks.map((t) => t.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.tracks.length,
        'hasMore': page.hasMore,
      },
    });
  }

  /// `GET /api/v1/music/online/audius/tracks/<id>`
  Future<Response> getAudiusTrackDetails(Request request, String id) async {
    final audius = _requireAudiusService();
    final trimmedId = _validateAudiusId(
      id,
      label: 'Track',
      code: 'invalid_track_id',
    );
    final track = await audius.getTrackById(trimmedId);
    return ApiResponse.ok(<String, Object?>{
      'provider': 'audius',
      'track': track.toJson(),
    });
  }

  /// `GET /api/v1/music/online/audius/tracks/<id>/stream`
  ///
  /// Resolves a fresh, on-demand Audius stream URL using the server-side
  /// `x-api-key` without exposing credentials to Flutter or persisting
  /// temporary CDN URLs. Returns `302 Found` with `Location` by default, or
  /// JSON when `?format=json` is supplied.
  Future<Response> streamAudiusTrack(Request request, String id) async {
    final audius = _requireAudiusService();
    final trimmedId = _validateAudiusId(
      id,
      label: 'Track',
      code: 'invalid_track_id',
    );
    final resolved = await audius.resolveStreamUrl(trimmedId);
    final format = (request.url.queryParameters['format'] ?? '')
        .trim()
        .toLowerCase();

    if (format == 'json') {
      return ApiResponse.ok(<String, Object?>{
        'provider': 'audius',
        'trackId': resolved.trackId,
        'streamUrl': resolved.streamUrl,
        if (resolved.contentType != null) 'contentType': resolved.contentType,
      }).change(headers: const <String, String>{'cache-control': 'no-store'});
    }

    return Response.found(
      resolved.streamUrl,
      headers: const <String, String>{'cache-control': 'no-store'},
    );
  }

  /// `GET /api/v1/music/online/audius/artists/search?q=<query>&limit=20&offset=0`
  Future<Response> searchAudiusArtists(Request request) async {
    final audius = _requireAudiusService();
    final params = request.url.queryParameters;
    final query = AudiusService.normalizeSearchQuery(
      params['q'] ?? params['query'] ?? '',
    );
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
    final page = await audius.searchArtists(
      query: query,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'audius',
      'query': query,
      'artists': page.artists.map((a) => a.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.artists.length,
        'hasMore': page.hasMore,
      },
    });
  }

  /// `GET /api/v1/music/online/audius/artists/<id>`
  Future<Response> getAudiusArtistDetails(Request request, String id) async {
    final audius = _requireAudiusService();
    final trimmedId = _validateAudiusId(
      id,
      label: 'Artist',
      code: 'invalid_artist_id',
    );
    final artist = await audius.getArtistById(trimmedId);
    return ApiResponse.ok(<String, Object?>{
      'provider': 'audius',
      'artist': artist.toJson(),
    });
  }

  /// `GET /api/v1/music/online/audius/artists/<id>/tracks?limit=20&offset=0`
  Future<Response> getAudiusArtistTracks(Request request, String id) async {
    final audius = _requireAudiusService();
    final trimmedId = _validateAudiusId(
      id,
      label: 'Artist',
      code: 'invalid_artist_id',
    );
    final params = request.url.queryParameters;
    final limit = _parseLimit(params['limit']);
    final offset = _parseOffset(params['offset']);

    final page = await audius.getArtistTracks(
      userId: trimmedId,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'audius',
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

  /// `GET /api/v1/music/online/audius/playlists/search?q=<query>&limit=20&offset=0`
  Future<Response> searchAudiusPlaylists(Request request) async {
    final audius = _requireAudiusService();
    final params = request.url.queryParameters;
    final query = AudiusService.normalizeSearchQuery(
      params['q'] ?? params['query'] ?? '',
    );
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
    final page = await audius.searchPlaylists(
      query: query,
      limit: limit,
      offset: offset,
    );

    return ApiResponse.ok(<String, Object?>{
      'provider': 'audius',
      'query': query,
      'playlists': page.playlists
          .map((p) => p.toJson())
          .toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.playlists.length,
        'hasMore': page.hasMore,
      },
    });
  }

  /// `GET /api/v1/music/online/audius/playlists/<id>`
  Future<Response> getAudiusPlaylistDetails(Request request, String id) async {
    final audius = _requireAudiusService();
    final trimmedId = _validateAudiusId(
      id,
      label: 'Playlist',
      code: 'invalid_playlist_id',
    );
    final playlist = await audius.getPlaylistById(trimmedId);
    return ApiResponse.ok(<String, Object?>{
      'provider': 'audius',
      'playlist': playlist.toJson(),
    });
  }

  /// `GET /api/v1/music/online/audius/playlists/<id>/tracks`
  Future<Response> getAudiusPlaylistTracks(Request request, String id) async {
    final audius = _requireAudiusService();
    final trimmedId = _validateAudiusId(
      id,
      label: 'Playlist',
      code: 'invalid_playlist_id',
    );
    final page = await audius.getPlaylistTracks(trimmedId);
    return ApiResponse.ok(<String, Object?>{
      'provider': 'audius',
      'playlistId': trimmedId,
      'tracks': page.tracks.map((t) => t.toJson()).toList(growable: false),
      'pagination': <String, Object?>{
        'limit': page.limit,
        'offset': page.offset,
        'count': page.tracks.length,
        'hasMore': page.hasMore,
      },
    });
  }

  AudiusService _requireAudiusService() {
    final service = _audiusService;
    if (service == null || !service.isConfigured) {
      throw const ServiceUnavailableException(
        'Audius music service is not configured on the server.',
        'audius_not_configured',
      );
    }
    return service;
  }

  String _parseProvider(String? raw) {
    final normalized = (raw ?? 'jamendo').trim().toLowerCase();
    if (normalized.isEmpty) return 'jamendo';
    if (!_supportedProviders.contains(normalized)) {
      throw BadRequestException(
        'Unsupported provider "$normalized". Allowed values: '
        '${_supportedProviders.join(', ')}.',
        code: 'invalid_provider',
      );
    }
    return normalized;
  }

  String _validateAudiusId(
    String raw, {
    required String label,
    required String code,
  }) {
    final trimmed = raw.trim();
    if (!AudiusService.isValidAudiusId(trimmed)) {
      throw BadRequestException(
        '$label ID must be a valid Audius identifier.',
        code: code,
      );
    }
    return trimmed;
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
