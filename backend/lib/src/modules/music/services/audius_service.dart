import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../config/audius_environment.dart';
import '../../../security/circuit_breaker.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../models/online_track.dart';

/// Lightweight HTTP response container used by [AudiusService] so tests can
/// stub Audius REST API responses without touching the network.
class AudiusRawResponse {
  const AudiusRawResponse({
    required this.statusCode,
    required this.body,
    this.headers = const <String, String>{},
  });

  final int statusCode;
  final String body;
  final Map<String, String> headers;
}

typedef AudiusHttpFetcher =
    Future<AudiusRawResponse> Function(
      Uri uri, {
      required Map<String, String> headers,
      required bool followRedirects,
    });

/// Paginated result returned by [AudiusService] track queries.
class AudiusTrackPage {
  const AudiusTrackPage({
    required this.tracks,
    required this.limit,
    required this.offset,
    required this.hasMore,
    this.rawResultsCount = 0,
  });

  final List<OnlineTrack> tracks;
  final int limit;
  final int offset;
  final bool hasMore;
  final int rawResultsCount;
}

/// Paginated result returned by [AudiusService] artist (user) queries.
class AudiusArtistPage {
  const AudiusArtistPage({
    required this.artists,
    required this.limit,
    required this.offset,
    required this.hasMore,
  });

  final List<OnlineArtist> artists;
  final int limit;
  final int offset;
  final bool hasMore;
}

/// Paginated result returned by [AudiusService] playlist queries.
class AudiusPlaylistPage {
  const AudiusPlaylistPage({
    required this.playlists,
    required this.limit,
    required this.offset,
    required this.hasMore,
  });

  final List<OnlinePlaylist> playlists;
  final int limit;
  final int offset;
  final bool hasMore;
}

/// On-demand resolved Audius audio stream target (never persisted permanently).
class AudiusResolvedStream {
  const AudiusResolvedStream({
    required this.trackId,
    required this.streamUrl,
    this.contentType,
  });

  final String trackId;
  final String streamUrl;
  final String? contentType;
}

class _CacheEntry<T> {
  const _CacheEntry({required this.value, required this.expiresAt});

  final T value;
  final DateTime expiresAt;

  bool get isFresh => DateTime.now().toUtc().isBefore(expiresAt);
}

/// Dedicated server-side client for the official Audius REST API v1
/// (`https://api.audius.co/v1`).
///
/// - Sends `x-api-key` exclusively from backend environment configuration.
/// - Never logs or exposes `AUDIUS_API_KEY` in errors or client responses.
/// - Does not require a Bearer token for read-only catalog operations.
/// - Isolates its own [CircuitBreaker] so Audius outages never impact Jamendo.
/// - Respects stream gating, deletion, and availability flags strictly.
/// - Resolves temporary stream URLs on demand without persisting them.
class AudiusService {
  AudiusService({
    required this._environment,
    this._fetcher,
    this._httpClient,
    CircuitBreaker? circuitBreaker,
    this._cacheTtl = const Duration(minutes: 5),
    this._searchCacheTtl = const Duration(minutes: 2),
  }) : _circuitBreaker = circuitBreaker ?? CircuitBreaker();

  static const int defaultLimit = 20;
  static const int maxLimit = 50;
  static const int _maxTransientRetries = 2;
  static const int _maxCacheEntries = 64;

  static const Set<String> supportedTrendingTimes = <String>{
    'week',
    'month',
    'year',
    'allTime',
  };

  /// Valid Audius hashid pattern (alphanumeric, 1..32 chars).
  static final RegExp _audiusIdPattern = RegExp(r'^[a-zA-Z0-9_-]{1,32}$');

  static String normalizeSearchQuery(String raw) =>
      raw.trim().replaceAll(RegExp(r'\s+'), ' ');

  static bool isValidAudiusId(String raw) =>
      _audiusIdPattern.hasMatch(raw.trim());

  /// Maps Jamendo-style order strings (`popularity_week`, `popularity_month`,
  /// `popularity_total`) or Audius `time` strings (`week`, `month`, `year`,
  /// `allTime`) to a valid Audius `/tracks/trending` `time` value.
  static String normalizeTrendingTime(String? raw) {
    final value = (raw ?? 'week').trim();
    switch (value.toLowerCase()) {
      case 'week':
      case 'popularity_week':
        return 'week';
      case 'month':
      case 'popularity_month':
        return 'month';
      case 'year':
        return 'year';
      case 'alltime':
      case 'all_time':
      case 'popularity_total':
        return 'allTime';
      default:
        return 'week';
    }
  }

  /// Validates that a resolved Audius CDN stream URL uses HTTPS with a non-empty
  /// public host (never loopback or private schemes).
  static bool isValidResolvedStreamUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.scheme.toLowerCase() != 'https') {
      return false;
    }
    final host = uri.host.trim().toLowerCase();
    if (host.isEmpty ||
        host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host == '0.0.0.0') {
      return false;
    }
    return true;
  }

  final AudiusEnvironment _environment;
  final AudiusHttpFetcher? _fetcher;
  final HttpClient? _httpClient;
  final CircuitBreaker _circuitBreaker;
  final Duration _cacheTtl;
  final Duration _searchCacheTtl;
  HttpClient? _ownedHttpClient;

  final Map<String, _CacheEntry<AudiusTrackPage>> _trackPageCache =
      <String, _CacheEntry<AudiusTrackPage>>{};
  final Map<String, _CacheEntry<AudiusArtistPage>> _artistPageCache =
      <String, _CacheEntry<AudiusArtistPage>>{};
  final Map<String, _CacheEntry<AudiusPlaylistPage>> _playlistPageCache =
      <String, _CacheEntry<AudiusPlaylistPage>>{};
  final Map<String, _CacheEntry<OnlineTrack>> _trackCache =
      <String, _CacheEntry<OnlineTrack>>{};
  final Map<String, _CacheEntry<OnlineArtist>> _artistCache =
      <String, _CacheEntry<OnlineArtist>>{};
  final Map<String, _CacheEntry<OnlinePlaylist>> _playlistCache =
      <String, _CacheEntry<OnlinePlaylist>>{};

  bool get isConfigured => _environment.isConfigured;

  /// Sanitized availability status safe for health checks and monitoring.
  Map<String, Object?> availabilityStatus() => <String, Object?>{
    'configured': isConfigured,
    'circuit': _circuitBreaker.toStatusJson(),
  };

  /// Closes the internally owned reusable [HttpClient] (if created).
  void close({bool force = false}) {
    final owned = _ownedHttpClient;
    if (owned != null) {
      owned.close(force: force);
      _ownedHttpClient = null;
    }
  }

  /// `GET /tracks/search?query=...&limit=...&offset=...`
  Future<AudiusTrackPage> searchTracks({
    required String query,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final normalized = normalizeSearchQuery(query);
    if (normalized.isEmpty) {
      throw const BadRequestException(
        'Search query parameter "q" must not be empty.',
        code: 'invalid_query',
      );
    }

    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;
    final cacheKey = 'search:${normalized.toLowerCase()}:$safeLimit:$safeOffset';
    final cached = _trackPageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildUri('/tracks/search', <String, String>{
      'query': normalized,
      'limit': '$safeLimit',
      'offset': '$safeOffset',
    });

    final page = await _fetchTrackPage(
      uri,
      limit: safeLimit,
      offset: safeOffset,
    );
    _storeBoundedCache(_trackPageCache, cacheKey, page, ttl: _searchCacheTtl);
    return page;
  }

  /// `GET /tracks/trending?time=week|month|year|allTime&genre=...&limit=...&offset=...`
  Future<AudiusTrackPage> getTrendingTracks({
    String time = 'week',
    String? genre,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final normalizedTime = normalizeTrendingTime(time);
    final cleanGenre = genre?.trim();
    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;
    final cacheKey =
        'trending:$normalizedTime:${cleanGenre?.toLowerCase() ?? ''}:$safeLimit:$safeOffset';
    final cached = _trackPageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final params = <String, String>{
      'time': normalizedTime,
      'limit': '$safeLimit',
      'offset': '$safeOffset',
      if (cleanGenre != null && cleanGenre.isNotEmpty) 'genre': cleanGenre,
    };
    final uri = _buildUri('/tracks/trending', params);

    final page = await _fetchTrackPage(
      uri,
      limit: safeLimit,
      offset: safeOffset,
    );
    _storeBoundedCache(_trackPageCache, cacheKey, page);
    return page;
  }

  /// `GET /tracks/{track_id}`
  Future<OnlineTrack> getTrackById(String trackId) async {
    final trimmed = trackId.trim();
    if (!isValidAudiusId(trimmed)) {
      throw const BadRequestException(
        'Track ID must be a valid Audius identifier.',
        code: 'invalid_track_id',
      );
    }

    final cached = _trackCache[trimmed];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildUri('/tracks/$trimmed', const <String, String>{});
    final payload = await _getJson(uri);
    final data = payload['data'];
    final Map<String, dynamic>? rawTrack = data is Map<String, dynamic>
        ? data
        : (data is List && data.isNotEmpty && data.first is Map<String, dynamic>
              ? data.first as Map<String, dynamic>
              : null);

    if (rawTrack == null) {
      throw NotFoundException('Audius track "$trimmed" was not found.');
    }

    final track = OnlineTrack.fromAudiusJson(rawTrack);
    if (track.id.isEmpty) {
      throw NotFoundException('Audius track "$trimmed" was not found.');
    }

    _storeBoundedCache(_trackCache, trimmed, track);
    return track;
  }

  /// Resolves a live, on-demand audio stream URL via `GET /tracks/{track_id}/stream`.
  ///
  /// Verifies the track is publicly streamable (not gated/deleted/unavailable)
  /// before resolving the redirect target. Never caches temporary CDN URLs.
  Future<AudiusResolvedStream> resolveStreamUrl(String trackId) async {
    final trimmed = trackId.trim();
    if (!isValidAudiusId(trimmed)) {
      throw const BadRequestException(
        'Track ID must be a valid Audius identifier.',
        code: 'invalid_track_id',
      );
    }

    // Verify access & gating restrictions via metadata before streaming.
    final track = await getTrackById(trimmed);
    if (!track.isStreamable) {
      throw const ForbiddenException(
        'This Audius track is restricted, gated, or unavailable for streaming.',
      );
    }

    final uri = _buildUri('/tracks/$trimmed/stream', const <String, String>{});
    final raw = await _sendRequest(uri, followRedirects: false);

    if (raw.statusCode == 301 ||
        raw.statusCode == 302 ||
        raw.statusCode == 303 ||
        raw.statusCode == 307 ||
        raw.statusCode == 308) {
      final location = _headerIgnoreCase(raw.headers, 'location')?.trim() ?? '';
      if (!isValidResolvedStreamUrl(location)) {
        throw const ServiceUnavailableException(
          'Audius returned an invalid stream redirect URL.',
          'audius_invalid_stream_url',
        );
      }
      return AudiusResolvedStream(
        trackId: trimmed,
        streamUrl: location,
        contentType: _headerIgnoreCase(raw.headers, 'content-type'),
      );
    }

    if (raw.statusCode == 404) {
      throw NotFoundException('Audius stream for track "$trimmed" was not found.');
    }
    if (raw.statusCode == 401 || raw.statusCode == 403) {
      throw const ForbiddenException(
        'This Audius track stream is restricted or unauthorized.',
      );
    }
    if (raw.statusCode == 429) {
      throw const TooManyRequestsException(
        'Audius rate limit reached while resolving stream. Please retry shortly.',
      );
    }

    throw const ServiceUnavailableException(
      'Unable to resolve Audius audio stream right now.',
      'audius_stream_resolution_failed',
    );
  }

  /// `GET /users/search?query=...&limit=...&offset=...`
  Future<AudiusArtistPage> searchArtists({
    required String query,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final normalized = normalizeSearchQuery(query);
    if (normalized.isEmpty) {
      throw const BadRequestException(
        'Search query parameter "q" must not be empty.',
        code: 'invalid_query',
      );
    }

    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;
    final cacheKey =
        'artists:${normalized.toLowerCase()}:$safeLimit:$safeOffset';
    final cached = _artistPageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildUri('/users/search', <String, String>{
      'query': normalized,
      'limit': '$safeLimit',
      'offset': '$safeOffset',
    });

    final payload = await _getJson(uri);
    final rawList = payload['data'] is List
        ? payload['data'] as List<dynamic>
        : const <dynamic>[];
    final seen = <String>{};
    final artists = <OnlineArtist>[];
    for (final item in rawList) {
      if (item is Map<String, dynamic>) {
        final artist = OnlineArtist.fromAudiusJson(item);
        if (artist.id.isNotEmpty && seen.add(artist.id)) {
          artists.add(artist);
        }
      }
    }

    final page = AudiusArtistPage(
      artists: List<OnlineArtist>.unmodifiable(artists),
      limit: safeLimit,
      offset: safeOffset,
      hasMore: rawList.length >= safeLimit,
    );
    _storeBoundedCache(
      _artistPageCache,
      cacheKey,
      page,
      ttl: _searchCacheTtl,
    );
    return page;
  }

  /// `GET /users/{user_id}`
  Future<OnlineArtist> getArtistById(String userId) async {
    final trimmed = userId.trim();
    if (!isValidAudiusId(trimmed)) {
      throw const BadRequestException(
        'Artist ID must be a valid Audius identifier.',
        code: 'invalid_artist_id',
      );
    }

    final cached = _artistCache[trimmed];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildUri('/users/$trimmed', const <String, String>{});
    final payload = await _getJson(uri);
    final data = payload['data'];
    final Map<String, dynamic>? rawUser = data is Map<String, dynamic>
        ? data
        : (data is List && data.isNotEmpty && data.first is Map<String, dynamic>
              ? data.first as Map<String, dynamic>
              : null);

    if (rawUser == null) {
      throw NotFoundException('Audius artist "$trimmed" was not found.');
    }

    final artist = OnlineArtist.fromAudiusJson(rawUser);
    if (artist.id.isEmpty) {
      throw NotFoundException('Audius artist "$trimmed" was not found.');
    }

    _storeBoundedCache(_artistCache, trimmed, artist);
    return artist;
  }

  /// `GET /users/{user_id}/tracks?limit=...&offset=...`
  Future<AudiusTrackPage> getArtistTracks({
    required String userId,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final trimmed = userId.trim();
    if (!isValidAudiusId(trimmed)) {
      throw const BadRequestException(
        'Artist ID must be a valid Audius identifier.',
        code: 'invalid_artist_id',
      );
    }

    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;
    final cacheKey = 'artist_tracks:$trimmed:$safeLimit:$safeOffset';
    final cached = _trackPageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildUri('/users/$trimmed/tracks', <String, String>{
      'limit': '$safeLimit',
      'offset': '$safeOffset',
    });

    final page = await _fetchTrackPage(
      uri,
      limit: safeLimit,
      offset: safeOffset,
    );
    _storeBoundedCache(_trackPageCache, cacheKey, page);
    return page;
  }

  /// `GET /playlists/search?query=...&limit=...&offset=...`
  Future<AudiusPlaylistPage> searchPlaylists({
    required String query,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final normalized = normalizeSearchQuery(query);
    if (normalized.isEmpty) {
      throw const BadRequestException(
        'Search query parameter "q" must not be empty.',
        code: 'invalid_query',
      );
    }

    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;
    final cacheKey =
        'playlists:${normalized.toLowerCase()}:$safeLimit:$safeOffset';
    final cached = _playlistPageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildUri('/playlists/search', <String, String>{
      'query': normalized,
      'limit': '$safeLimit',
      'offset': '$safeOffset',
    });

    final payload = await _getJson(uri);
    final rawList = payload['data'] is List
        ? payload['data'] as List<dynamic>
        : const <dynamic>[];
    final seen = <String>{};
    final playlists = <OnlinePlaylist>[];
    for (final item in rawList) {
      if (item is Map<String, dynamic>) {
        if (item['is_delete'] == true || item['is_private'] == true) continue;
        final playlist = OnlinePlaylist.fromAudiusJson(item);
        if (playlist.id.isNotEmpty && seen.add(playlist.id)) {
          playlists.add(playlist);
        }
      }
    }

    final page = AudiusPlaylistPage(
      playlists: List<OnlinePlaylist>.unmodifiable(playlists),
      limit: safeLimit,
      offset: safeOffset,
      hasMore: rawList.length >= safeLimit,
    );
    _storeBoundedCache(
      _playlistPageCache,
      cacheKey,
      page,
      ttl: _searchCacheTtl,
    );
    return page;
  }

  /// `GET /playlists/{playlist_id}`
  Future<OnlinePlaylist> getPlaylistById(String playlistId) async {
    final trimmed = playlistId.trim();
    if (!isValidAudiusId(trimmed)) {
      throw const BadRequestException(
        'Playlist ID must be a valid Audius identifier.',
        code: 'invalid_playlist_id',
      );
    }

    final cached = _playlistCache[trimmed];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildUri('/playlists/$trimmed', const <String, String>{});
    final payload = await _getJson(uri);
    final data = payload['data'];
    final Map<String, dynamic>? rawPlaylist = data is Map<String, dynamic>
        ? data
        : (data is List && data.isNotEmpty && data.first is Map<String, dynamic>
              ? data.first as Map<String, dynamic>
              : null);

    if (rawPlaylist == null) {
      throw NotFoundException('Audius playlist "$trimmed" was not found.');
    }

    final playlist = OnlinePlaylist.fromAudiusJson(rawPlaylist);
    if (playlist.id.isEmpty) {
      throw NotFoundException('Audius playlist "$trimmed" was not found.');
    }

    _storeBoundedCache(_playlistCache, trimmed, playlist);
    return playlist;
  }

  /// `GET /playlists/{playlist_id}/tracks`
  Future<AudiusTrackPage> getPlaylistTracks(String playlistId) async {
    final trimmed = playlistId.trim();
    if (!isValidAudiusId(trimmed)) {
      throw const BadRequestException(
        'Playlist ID must be a valid Audius identifier.',
        code: 'invalid_playlist_id',
      );
    }

    final cacheKey = 'playlist_tracks:$trimmed';
    final cached = _trackPageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildUri('/playlists/$trimmed/tracks', const <String, String>{});
    final page = await _fetchTrackPage(uri, limit: maxLimit, offset: 0);
    _storeBoundedCache(_trackPageCache, cacheKey, page);
    return page;
  }

  Uri _buildUri(String endpointPath, Map<String, String> params) {
    if (!_environment.isConfigured) {
      throw const ServiceUnavailableException(
        'Audius music service is not configured on the server.',
        'audius_not_configured',
      );
    }

    final base = Uri.parse('${_environment.apiBaseUrl}$endpointPath');
    if (params.isEmpty) return base;
    return base.replace(queryParameters: params);
  }

  Future<AudiusTrackPage> _fetchTrackPage(
    Uri uri, {
    required int limit,
    required int offset,
  }) async {
    final payload = await _getJson(uri);
    final rawData = payload['data'];
    final list = rawData is List ? rawData : const <dynamic>[];

    final seenIds = <String>{};
    final tracks = <OnlineTrack>[];
    for (final item in list) {
      if (item is Map<String, dynamic>) {
        if (!OnlineTrack.isAudiusTrackStreamable(item)) continue;
        final track = OnlineTrack.fromAudiusJson(item);
        if (track.id.isNotEmpty &&
            track.isStreamable &&
            seenIds.add(track.id)) {
          tracks.add(track);
        }
      }
    }

    return AudiusTrackPage(
      tracks: List<OnlineTrack>.unmodifiable(tracks),
      limit: limit,
      offset: offset,
      hasMore: list.length >= limit,
      rawResultsCount: list.length,
    );
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final raw = await _sendRequest(uri, followRedirects: true);

    if (raw.statusCode == 404) {
      throw const NotFoundException('Requested Audius resource was not found.');
    }
    if (raw.statusCode == 401 || raw.statusCode == 403) {
      throw const ServiceUnavailableException(
        'Audius API credentials are invalid or unauthorized.',
        'audius_invalid_credentials',
      );
    }
    if (raw.statusCode < 200 || raw.statusCode >= 300) {
      throw const ServiceUnavailableException(
        'Audius API returned an unexpected error.',
        'audius_upstream_error',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(raw.body);
    } on FormatException {
      throw const ServiceUnavailableException(
        'Audius API returned an invalid JSON response.',
        'audius_invalid_json',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const ServiceUnavailableException(
        'Audius API returned an unexpected payload.',
        'audius_invalid_payload',
      );
    }

    return decoded;
  }

  Future<AudiusRawResponse> _sendRequest(
    Uri uri, {
    required bool followRedirects,
  }) async {
    if (!_environment.isConfigured) {
      throw const ServiceUnavailableException(
        'Audius music service is not configured on the server.',
        'audius_not_configured',
      );
    }

    if (!_circuitBreaker.allowRequest()) {
      throw const ServiceUnavailableException(
        'Audius music provider is temporarily paused due to repeated upstream failures. Please retry shortly.',
        'audius_circuit_open',
      );
    }

    final requestHeaders = <String, String>{
      'Accept': 'application/json',
      'x-api-key': _environment.apiKey,
    };

    AudiusRawResponse? raw;
    ApiException? lastTransientError;

    for (var attempt = 0; attempt <= _maxTransientRetries; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(milliseconds: 250 * attempt));
      }
      try {
        final candidate = _fetcher != null
            ? await _fetcher(
                uri,
                headers: requestHeaders,
                followRedirects: followRedirects,
              ).timeout(_environment.requestTimeout)
            : await _defaultFetch(
                uri,
                headers: requestHeaders,
                followRedirects: followRedirects,
              );

        if (candidate.statusCode == 429) {
          lastTransientError = const TooManyRequestsException(
            'Audius API rate limit reached. Please wait a moment and try again.',
          );
          continue;
        }
        if (candidate.statusCode >= 500 && candidate.statusCode < 600) {
          lastTransientError = const ServiceUnavailableException(
            'Audius API is temporarily unavailable. Please try again shortly.',
            'audius_upstream_5xx',
          );
          continue;
        }
        raw = candidate;
        break;
      } on TimeoutException {
        lastTransientError = const ServiceUnavailableException(
          'Audius API request timed out. Please try again shortly.',
          'audius_timeout',
        );
      } on SocketException {
        lastTransientError = const ServiceUnavailableException(
          'Unable to reach the Audius API right now.',
          'audius_unreachable',
        );
      } on HttpException {
        lastTransientError = const ServiceUnavailableException(
          'Connection to the Audius API was interrupted.',
          'audius_http_error',
        );
      } on TlsException {
        _circuitBreaker.recordFailure();
        throw const ServiceUnavailableException(
          'Secure connection to the Audius API failed.',
          'audius_tls_error',
        );
      }
    }

    if (raw == null) {
      _circuitBreaker.recordFailure();
      throw lastTransientError ??
          const ServiceUnavailableException(
            'Audius API is temporarily unavailable.',
            'audius_unavailable',
          );
    }

    _circuitBreaker.recordSuccess();
    return raw;
  }

  HttpClient _acquireHttpClient() {
    final injected = _httpClient;
    if (injected != null) {
      injected.connectionTimeout = _environment.requestTimeout;
      return injected;
    }
    final existing = _ownedHttpClient;
    if (existing != null) return existing;
    final created = HttpClient()
      ..connectionTimeout = _environment.requestTimeout
      ..idleTimeout = const Duration(seconds: 15)
      ..maxConnectionsPerHost = 6;
    _ownedHttpClient = created;
    return created;
  }

  Future<AudiusRawResponse> _defaultFetch(
    Uri uri, {
    required Map<String, String> headers,
    required bool followRedirects,
  }) async {
    final client = _acquireHttpClient();
    final request = await client
        .getUrl(uri)
        .timeout(_environment.requestTimeout);
    request.followRedirects = followRedirects;
    headers.forEach((key, value) => request.headers.set(key, value));

    final response = await request.close().timeout(_environment.requestTimeout);
    final responseHeaders = <String, String>{};
    response.headers.forEach((name, values) {
      if (values.isNotEmpty) {
        responseHeaders[name.toLowerCase()] = values.join(', ');
      }
    });

    final String body;
    if (!followRedirects &&
        response.statusCode >= 300 &&
        response.statusCode < 400) {
      await response.drain<void>().timeout(_environment.requestTimeout);
      body = '';
    } else {
      body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_environment.requestTimeout);
    }

    return AudiusRawResponse(
      statusCode: response.statusCode,
      body: body,
      headers: responseHeaders,
    );
  }

  static String? _headerIgnoreCase(Map<String, String> headers, String name) {
    final target = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == target) return entry.value;
    }
    return null;
  }

  void _storeBoundedCache<T>(
    Map<String, _CacheEntry<T>> cache,
    String key,
    T value, {
    Duration? ttl,
  }) {
    if (cache.length >= _maxCacheEntries) {
      cache.removeWhere((_, entry) => !entry.isFresh);
    }
    if (cache.length >= _maxCacheEntries) {
      cache.remove(cache.keys.first);
    }
    cache[key] = _CacheEntry<T>(
      value: value,
      expiresAt: DateTime.now().toUtc().add(ttl ?? _cacheTtl),
    );
  }
}
