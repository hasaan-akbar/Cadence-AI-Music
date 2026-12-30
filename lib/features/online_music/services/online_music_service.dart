import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../models/online_track_model.dart';

/// Client service communicating exclusively with the Cadence AI Dart backend's
/// `/api/v1/music/online/*` Jamendo proxy endpoints.
///
/// Jamendo API credentials never exist in Flutter.
class OnlineMusicService {
  OnlineMusicService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// `GET /api/v1/music/online/search?q=<query>&provider=<provider>&limit=<limit>&offset=<offset>`
  Future<OnlineTrackPageResult> searchTracks({
    required String query,
    String provider = 'jamendo',
    int limit = 20,
    int offset = 0,
  }) async {
    final normalizedProvider = provider.trim().toLowerCase();
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicSearch,
      queryParameters: <String, String>{
        'q': query.trim(),
        'limit': '$limit',
        'offset': '$offset',
        if (normalizedProvider.isNotEmpty && normalizedProvider != 'jamendo')
          'provider': normalizedProvider,
      },
    );
    return _parseTrackPage(response, limit: limit, offset: offset);
  }

  /// `GET /api/v1/music/online/trending?limit=<limit>&offset=<offset>`
  Future<OnlineTrackPageResult> getTrendingTracks({
    int limit = 20,
    int offset = 0,
    String order = 'popularity_week',
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicTrending,
      queryParameters: <String, String>{
        'limit': '$limit',
        'offset': '$offset',
        'order': order,
      },
    );
    return _parseTrackPage(response, limit: limit, offset: offset);
  }

  /// `GET /api/v1/music/online/audius/trending?time=<time>&limit=<limit>&offset=<offset>`
  Future<OnlineTrackPageResult> getAudiusTrendingTracks({
    int limit = 20,
    int offset = 0,
    String time = 'week',
    String? genre,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicAudiusTrending,
      queryParameters: <String, String>{
        'limit': '$limit',
        'offset': '$offset',
        'time': time,
        if (genre != null && genre.trim().isNotEmpty) 'genre': genre.trim(),
      },
    );
    return _parseTrackPage(response, limit: limit, offset: offset);
  }

  /// `GET /api/v1/music/online/track/<id>`
  Future<OnlineTrackModel?> getTrackDetails(String trackId) async {
    final cleaned = trackId.replaceFirst('jamendo_', '').trim();
    if (cleaned.isEmpty) return null;
    final response = await _apiClient.get(ApiEndpoints.onlineMusicTrack(cleaned));
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawTrack = data['track'];
    if (rawTrack is! Map<String, dynamic>) return null;
    final parsed = OnlineTrackModel.fromMap(rawTrack);
    return parsed.id.isNotEmpty ? parsed : null;
  }

  /// `GET /api/v1/music/online/genres`
  Future<List<OnlineGenreModel>> getGenres() async {
    final response = await _apiClient.get(ApiEndpoints.onlineMusicGenres);
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawGenres = data['genres'];
    if (rawGenres is! List) return const <OnlineGenreModel>[];
    return rawGenres
        .whereType<Map<String, dynamic>>()
        .map(OnlineGenreModel.fromMap)
        .where((g) => g.id.isNotEmpty)
        .toList(growable: false);
  }

  /// `GET /api/v1/music/online/genres?genre=<genre>&limit=<limit>&offset=<offset>`
  Future<OnlineTrackPageResult> getTracksByGenre({
    required String genre,
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicGenres,
      queryParameters: <String, String>{
        'genre': genre.trim().toLowerCase(),
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    return _parseTrackPage(response, limit: limit, offset: offset);
  }

  /// `GET /api/v1/music/online/artists?limit=<limit>&offset=<offset>&order=<order>`
  Future<OnlineArtistPageResult> getPopularArtists({
    int limit = 12,
    int offset = 0,
    String order = 'popularity_week',
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicArtists,
      queryParameters: <String, String>{
        'limit': '$limit',
        'offset': '$offset',
        'order': order,
      },
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawArtists = data['artists'];
    final artists = rawArtists is List
        ? rawArtists
              .whereType<Map<String, dynamic>>()
              .map(OnlineArtistModel.fromMap)
              .where((a) => a.id.isNotEmpty)
              .toList(growable: false)
        : const <OnlineArtistModel>[];
    final pagination = data['pagination'] is Map<String, dynamic>
        ? data['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return OnlineArtistPageResult(
      artists: artists,
      limit: (pagination['limit'] as num?)?.toInt() ?? limit,
      offset: (pagination['offset'] as num?)?.toInt() ?? offset,
      hasMore: pagination['hasMore'] as bool? ?? false,
    );
  }

  /// `GET /api/v1/music/online/artists/<id>`
  Future<OnlineArtistModel?> getArtistDetails(String artistId) async {
    final cleaned = artistId.replaceFirst('jamendo_artist_', '').trim();
    if (cleaned.isEmpty) return null;
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicArtist(cleaned),
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawArtist = data['artist'];
    if (rawArtist is! Map<String, dynamic>) return null;
    final parsed = OnlineArtistModel.fromMap(rawArtist);
    return parsed.id.isNotEmpty ? parsed : null;
  }

  /// `GET /api/v1/music/online/artists/<id>/tracks?limit=<limit>&offset=<offset>`
  Future<OnlineTrackPageResult> getArtistTracks({
    required String artistId,
    int limit = 20,
    int offset = 0,
  }) async {
    final cleaned = artistId.replaceFirst('jamendo_artist_', '').trim();
    if (cleaned.isEmpty) {
      return OnlineTrackPageResult(limit: limit, offset: offset);
    }
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicArtistTracks(cleaned),
      queryParameters: <String, String>{
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    return _parseTrackPage(response, limit: limit, offset: offset);
  }

  /// `GET /api/v1/music/online/albums?limit=<limit>&offset=<offset>&order=<order>`
  Future<OnlineAlbumPageResult> getFeaturedAlbums({
    int limit = 12,
    int offset = 0,
    String order = 'popularity_week',
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicAlbums,
      queryParameters: <String, String>{
        'limit': '$limit',
        'offset': '$offset',
        'order': order,
      },
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawAlbums = data['albums'];
    final albums = rawAlbums is List
        ? rawAlbums
              .whereType<Map<String, dynamic>>()
              .map(OnlineAlbumModel.fromMap)
              .where((a) => a.id.isNotEmpty)
              .toList(growable: false)
        : const <OnlineAlbumModel>[];
    final pagination = data['pagination'] is Map<String, dynamic>
        ? data['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return OnlineAlbumPageResult(
      albums: albums,
      limit: (pagination['limit'] as num?)?.toInt() ?? limit,
      offset: (pagination['offset'] as num?)?.toInt() ?? offset,
      hasMore: pagination['hasMore'] as bool? ?? false,
    );
  }

  /// `GET /api/v1/music/online/albums/<id>`
  Future<OnlineAlbumModel?> getAlbumDetails(String albumId) async {
    final cleaned = albumId.replaceFirst('jamendo_album_', '').trim();
    if (cleaned.isEmpty) return null;
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicAlbum(cleaned),
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawAlbum = data['album'];
    if (rawAlbum is! Map<String, dynamic>) return null;
    final parsed = OnlineAlbumModel.fromMap(rawAlbum);
    return parsed.id.isNotEmpty ? parsed : null;
  }

  /// `GET /api/v1/music/online/albums/<id>/tracks?limit=<limit>&offset=<offset>`
  Future<OnlineTrackPageResult> getAlbumTracks({
    required String albumId,
    int limit = 20,
    int offset = 0,
  }) async {
    final cleaned = albumId.replaceFirst('jamendo_album_', '').trim();
    if (cleaned.isEmpty) {
      return OnlineTrackPageResult(limit: limit, offset: offset);
    }
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicAlbumTracks(cleaned),
      queryParameters: <String, String>{
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    return _parseTrackPage(response, limit: limit, offset: offset);
  }

  /// `GET /api/v1/music/online/audius/tracks/<id>`
  Future<OnlineTrackModel?> getAudiusTrackDetails(String trackId) async {
    final cleaned = trackId.replaceFirst('audius_', '').trim();
    if (cleaned.isEmpty) return null;
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicAudiusTrack(cleaned),
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawTrack = data['track'];
    if (rawTrack is! Map<String, dynamic>) return null;
    final parsed = OnlineTrackModel.fromMap(rawTrack);
    return parsed.id.isNotEmpty ? parsed : null;
  }

  /// `GET /api/v1/music/online/audius/tracks/<id>/stream?format=json`
  ///
  /// Resolves a fresh, on-demand Audius stream URL from the backend without
  /// persisting temporary CDN URLs or exposing `AUDIUS_API_KEY` in Flutter.
  Future<String?> resolveAudiusStreamUrl(String trackId) async {
    final cleaned = trackId.replaceFirst('audius_', '').trim();
    if (cleaned.isEmpty) return null;
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicAudiusTrackStream(cleaned),
      queryParameters: const <String, String>{'format': 'json'},
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final url = (data['streamUrl'] as String?)?.trim();
    if (url == null || url.isEmpty) return null;
    return url;
  }

  /// `GET /api/v1/music/online/audius/artists/search?q=<query>&limit=<limit>&offset=<offset>`
  Future<OnlineArtistPageResult> searchAudiusArtists({
    required String query,
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicAudiusArtistsSearch,
      queryParameters: <String, String>{
        'q': query.trim(),
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawArtists = data['artists'];
    final artists = rawArtists is List
        ? rawArtists
              .whereType<Map<String, dynamic>>()
              .map(OnlineArtistModel.fromMap)
              .where((a) => a.id.isNotEmpty)
              .toList(growable: false)
        : const <OnlineArtistModel>[];
    final pagination = data['pagination'] is Map<String, dynamic>
        ? data['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return OnlineArtistPageResult(
      artists: artists,
      limit: (pagination['limit'] as num?)?.toInt() ?? limit,
      offset: (pagination['offset'] as num?)?.toInt() ?? offset,
      hasMore: pagination['hasMore'] as bool? ?? false,
    );
  }

  /// `GET /api/v1/music/online/audius/playlists/search?q=<query>&limit=<limit>&offset=<offset>`
  Future<OnlinePlaylistPageResult> searchAudiusPlaylists({
    required String query,
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicAudiusPlaylistsSearch,
      queryParameters: <String, String>{
        'q': query.trim(),
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawPlaylists = data['playlists'];
    final playlists = rawPlaylists is List
        ? rawPlaylists
              .whereType<Map<String, dynamic>>()
              .map(OnlinePlaylistModel.fromMap)
              .where((p) => p.id.isNotEmpty)
              .toList(growable: false)
        : const <OnlinePlaylistModel>[];
    final pagination = data['pagination'] is Map<String, dynamic>
        ? data['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return OnlinePlaylistPageResult(
      playlists: playlists,
      limit: (pagination['limit'] as num?)?.toInt() ?? limit,
      offset: (pagination['offset'] as num?)?.toInt() ?? offset,
      hasMore: pagination['hasMore'] as bool? ?? false,
    );
  }

  /// `GET /api/v1/music/online/audius/playlists/<id>/tracks`
  Future<OnlineTrackPageResult> getAudiusPlaylistTracks(
    String playlistId,
  ) async {
    final cleaned = playlistId.replaceFirst('audius_playlist_', '').trim();
    if (cleaned.isEmpty) return const OnlineTrackPageResult();
    final response = await _apiClient.get(
      ApiEndpoints.onlineMusicAudiusPlaylistTracks(cleaned),
    );
    return _parseTrackPage(response, limit: 50, offset: 0);
  }

  static OnlineTrackPageResult _parseTrackPage(
    Map<String, dynamic> response, {
    required int limit,
    required int offset,
  }) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawTracks = data['tracks'];
    final tracks = rawTracks is List
        ? rawTracks
              .whereType<Map<String, dynamic>>()
              .map(OnlineTrackModel.fromMap)
              .where((t) => t.id.isNotEmpty && t.isPlayable)
              .toList(growable: false)
        : const <OnlineTrackModel>[];

    final pagination = data['pagination'] is Map<String, dynamic>
        ? data['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};

    return OnlineTrackPageResult(
      tracks: tracks,
      limit: (pagination['limit'] as num?)?.toInt() ?? limit,
      offset: (pagination['offset'] as num?)?.toInt() ?? offset,
      hasMore: pagination['hasMore'] as bool? ?? false,
    );
  }
}
