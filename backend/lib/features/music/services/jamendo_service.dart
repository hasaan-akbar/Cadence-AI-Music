import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../config/environment.dart';
import '../../../src/shared/exceptions/api_exception.dart';
import '../models/online_track.dart';

/// Lightweight HTTP response container used by [JamendoService] so tests can
/// stub Jamendo API responses without touching the network.
class JamendoRawResponse {
  const JamendoRawResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

typedef JamendoHttpFetcher = Future<JamendoRawResponse> Function(Uri uri);

/// Paginated result returned by [JamendoService] track queries.
class JamendoTrackPage {
  const JamendoTrackPage({
    required this.tracks,
    required this.limit,
    required this.offset,
    required this.hasMore,
    this.resultsCount = 0,
  });

  final List<OnlineTrack> tracks;
  final int limit;
  final int offset;
  final bool hasMore;
  final int resultsCount;
}

class _CacheEntry<T> {
  const _CacheEntry({required this.value, required this.expiresAt});

  final T value;
  final DateTime expiresAt;

  bool get isFresh => DateTime.now().toUtc().isBefore(expiresAt);
}

/// Dedicated server-side client for the official Jamendo API v3.0
/// (`https://api.jamendo.com/v3.0`).
///
/// Keeps `JAMENDO_CLIENT_ID` strictly on the backend, enforces request timeouts,
/// validates Jamendo response headers, filters non-streamable tracks, and uses
/// short-TTL in-memory caching to avoid redundant upstream requests.
class JamendoService {
  JamendoService({
    required JamendoEnvironment environment,
    JamendoHttpFetcher? fetcher,
    HttpClient? httpClient,
    Duration cacheTtl = const Duration(minutes: 5),
    Duration genresCacheTtl = const Duration(minutes: 15),
  }) : _environment = environment,
       _fetcher = fetcher,
       _httpClient = httpClient,
       _cacheTtl = cacheTtl,
       _genresCacheTtl = genresCacheTtl;

  static const int defaultLimit = 20;
  static const int maxLimit = 50;
  static const int _maxTransientRetries = 2;
  static const Set<String> supportedTrendingOrders = <String>{
    'popularity_week',
    'popularity_month',
    'popularity_total',
  };

  /// Validates that [rawUrl] is a well-formed HTTPS streaming URL hosted on
  /// an official Jamendo domain (`jamendo.com` or `*.jamendo.com`).
  static bool isValidJamendoStreamUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.scheme.toLowerCase() != 'https') {
      return false;
    }
    final host = uri.host.trim().toLowerCase();
    if (host.isEmpty) return false;
    return host == 'jamendo.com' || host.endsWith('.jamendo.com');
  }

  final JamendoEnvironment _environment;
  final JamendoHttpFetcher? _fetcher;
  final HttpClient? _httpClient;
  final Duration _cacheTtl;
  final Duration _genresCacheTtl;

  final Map<String, _CacheEntry<JamendoTrackPage>> _pageCache =
      <String, _CacheEntry<JamendoTrackPage>>{};
  final Map<String, _CacheEntry<OnlineTrack>> _trackCache =
      <String, _CacheEntry<OnlineTrack>>{};
  _CacheEntry<List<OnlineGenre>>? _genresCache;

  bool get isConfigured => _environment.isConfigured;

  /// Searches streamable Jamendo tracks matching [query] (track title, artist,
  /// album, or tags).
  Future<JamendoTrackPage> searchTracks({
    required String query,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'Search query parameter "q" must not be empty.',
        code: 'invalid_query',
      );
    }

    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;

    final uri = _buildTracksUri(<String, String>{
      'search': trimmed,
      'order': 'relevance',
      'limit': '$safeLimit',
      'offset': '$safeOffset',
    });

    return _fetchTrackPage(uri, limit: safeLimit, offset: safeOffset);
  }

  /// Fetches popular tracks using Jamendo's documented `order` parameter
  /// (`popularity_week`, `popularity_month`, or `popularity_total`).
  Future<JamendoTrackPage> getTrendingTracks({
    String order = 'popularity_week',
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final normalizedOrder = supportedTrendingOrders.contains(order)
        ? order
        : 'popularity_week';
    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;

    final cacheKey = 'trending:$normalizedOrder:$safeLimit:$safeOffset';
    final cached = _pageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildTracksUri(<String, String>{
      'order': normalizedOrder,
      'limit': '$safeLimit',
      'offset': '$safeOffset',
    });

    final page = await _fetchTrackPage(
      uri,
      limit: safeLimit,
      offset: safeOffset,
    );
    _storePageCache(cacheKey, page);
    return page;
  }

  /// Fetches full metadata for a single track by Jamendo track [trackId].
  ///
  /// Throws [NotFoundException] when Jamendo returns no matching track.
  Future<OnlineTrack> getTrackById(String trackId) async {
    final trimmed = trackId.trim();
    if (trimmed.isEmpty || !RegExp(r'^\d{1,12}$').hasMatch(trimmed)) {
      throw const BadRequestException(
        'Track ID must be a valid numeric Jamendo identifier.',
        code: 'invalid_track_id',
      );
    }

    final cached = _trackCache[trimmed];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildTracksUri(<String, String>{
      'id': trimmed,
      'limit': '1',
      'include': 'musicinfo+licenses',
    });

    final payload = await _getJson(uri);
    final results = payload['results'];
    if (results is! List || results.isEmpty) {
      throw NotFoundException('Online track "$trimmed" was not found.');
    }

    final first = results.first;
    if (first is! Map<String, dynamic>) {
      throw NotFoundException('Online track "$trimmed" was not found.');
    }

    final track = OnlineTrack.fromJamendoJson(first);
    if (track.id.isEmpty) {
      throw NotFoundException('Online track "$trimmed" was not found.');
    }

    _trackCache[trimmed] = _CacheEntry<OnlineTrack>(
      value: track,
      expiresAt: DateTime.now().toUtc().add(_cacheTtl),
    );
    return track;
  }

  /// Discovers real Jamendo genre tags from live Jamendo track `musicinfo`
  /// metadata without fabricating genres.
  Future<List<OnlineGenre>> getGenres() async {
    final cached = _genresCache;
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildTracksUri(<String, String>{
      'order': 'popularity_total',
      'limit': '$maxLimit',
      'offset': '0',
      'include': 'musicinfo',
    });

    final page = await _fetchTrackPage(uri, limit: maxLimit, offset: 0);
    final counts = <String, int>{};
    final displayNames = <String, String>{};
    final sampleArt = <String, String>{};

    for (final track in page.tracks) {
      for (final rawGenre in track.genres) {
        final slug = rawGenre.trim().toLowerCase();
        if (slug.isEmpty) continue;
        counts[slug] = (counts[slug] ?? 0) + 1;
        displayNames.putIfAbsent(slug, () => _formatGenreName(slug));
        if (!sampleArt.containsKey(slug) &&
            track.albumImage != null &&
            track.albumImage!.isNotEmpty) {
          sampleArt[slug] = track.albumImage!;
        }
      }
    }

    final sortedSlugs = counts.keys.toList()
      ..sort((a, b) {
        final countCmp = (counts[b] ?? 0).compareTo(counts[a] ?? 0);
        if (countCmp != 0) return countCmp;
        return a.compareTo(b);
      });

    final genres = sortedSlugs
        .map(
          (slug) => OnlineGenre(
            id: slug,
            name: displayNames[slug] ?? slug,
            trackCount: counts[slug] ?? 0,
            sampleArtworkUrl: sampleArt[slug],
          ),
        )
        .toList(growable: false);

    _genresCache = _CacheEntry<List<OnlineGenre>>(
      value: genres,
      expiresAt: DateTime.now().toUtc().add(_genresCacheTtl),
    );
    return genres;
  }

  /// Fetches Jamendo tracks matching a specific [genre] / tag using Jamendo's
  /// documented `tags` query parameter.
  Future<JamendoTrackPage> getTracksByGenre({
    required String genre,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final normalized = genre.trim().toLowerCase();
    if (normalized.isEmpty) {
      throw const BadRequestException(
        'Genre parameter must not be empty.',
        code: 'invalid_genre',
      );
    }

    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;

    final cacheKey = 'genre:$normalized:$safeLimit:$safeOffset';
    final cached = _pageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildTracksUri(<String, String>{
      'tags': normalized,
      'order': 'popularity_total',
      'limit': '$safeLimit',
      'offset': '$safeOffset',
    });

    final page = await _fetchTrackPage(
      uri,
      limit: safeLimit,
      offset: safeOffset,
    );
    _storePageCache(cacheKey, page);
    return page;
  }

  Uri _buildTracksUri(Map<String, String> params) {
    if (!_environment.isConfigured) {
      throw const ServiceUnavailableException(
        'Online music service is not configured on the server.',
        'jamendo_not_configured',
      );
    }

    final merged = <String, String>{
      'client_id': _environment.clientId,
      'format': 'json',
      'audioformat': 'mp32',
      'imagesize': '400',
      'include': 'musicinfo',
      ...params,
    };

    final base = Uri.parse('${_environment.apiBaseUrl}/tracks/');
    return base.replace(queryParameters: merged);
  }

  Future<JamendoTrackPage> _fetchTrackPage(
    Uri uri, {
    required int limit,
    required int offset,
  }) async {
    final payload = await _getJson(uri);
    final rawResults = payload['results'];
    final headers = payload['headers'];

    final resultsList = rawResults is List ? rawResults : const <dynamic>[];
    final tracks = <OnlineTrack>[];
    for (final item in resultsList) {
      if (item is Map<String, dynamic>) {
        final track = OnlineTrack.fromJamendoJson(item);
        if (track.id.isNotEmpty &&
            track.isStreamable &&
            isValidJamendoStreamUrl(track.audioUrl)) {
          tracks.add(track);
        }
      }
    }

    final rawCount = headers is Map ? headers['results_count'] : null;
    final resultsCount = rawCount is num ? rawCount.toInt() : resultsList.length;
    final hasMore = resultsList.length >= limit;

    return JamendoTrackPage(
      tracks: List<OnlineTrack>.unmodifiable(tracks),
      limit: limit,
      offset: offset,
      hasMore: hasMore,
      resultsCount: resultsCount,
    );
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    JamendoRawResponse? raw;
    ApiException? lastTransientError;

    for (var attempt = 0; attempt <= _maxTransientRetries; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(milliseconds: 250 * attempt));
      }
      try {
        final candidate = _fetcher != null
            ? await _fetcher(uri).timeout(_environment.requestTimeout)
            : await _defaultFetch(uri);

        if (candidate.statusCode == 429) {
          lastTransientError = const TooManyRequestsException(
            'Online music provider rate limit reached. Please wait a moment and try again.',
          );
          continue;
        }
        if (candidate.statusCode >= 500 && candidate.statusCode < 600) {
          lastTransientError = const ServiceUnavailableException(
            'Online music provider is temporarily unavailable. Please try again shortly.',
            'jamendo_upstream_5xx',
          );
          continue;
        }
        raw = candidate;
        break;
      } on TimeoutException {
        lastTransientError = const ServiceUnavailableException(
          'Online music provider timed out. Please try again shortly.',
          'jamendo_timeout',
        );
      } on SocketException {
        lastTransientError = const ServiceUnavailableException(
          'Unable to reach the online music provider right now.',
          'jamendo_unreachable',
        );
      } on HttpException {
        lastTransientError = const ServiceUnavailableException(
          'Connection to the online music provider was interrupted.',
          'jamendo_http_error',
        );
      } on TlsException {
        throw const ServiceUnavailableException(
          'Secure connection to the online music provider failed.',
          'jamendo_tls_error',
        );
      }
    }

    if (raw == null) {
      throw lastTransientError ??
          const ServiceUnavailableException(
            'Online music provider is temporarily unavailable.',
            'jamendo_unavailable',
          );
    }

    if (raw.statusCode == 401 || raw.statusCode == 403) {
      throw const ServiceUnavailableException(
        'Online music provider credentials are invalid or unauthorized.',
        'jamendo_invalid_credentials',
      );
    }
    if (raw.statusCode < 200 || raw.statusCode >= 300) {
      throw const ServiceUnavailableException(
        'Online music provider returned an unexpected error.',
        'jamendo_upstream_error',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(raw.body);
    } on FormatException {
      throw const ServiceUnavailableException(
        'Online music provider returned an invalid response.',
        'jamendo_invalid_json',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const ServiceUnavailableException(
        'Online music provider returned an unexpected payload.',
        'jamendo_invalid_payload',
      );
    }

    final headers = decoded['headers'];
    if (headers is Map) {
      final status = headers['status']?.toString().toLowerCase();
      final code = headers['code'] is num ? (headers['code'] as num).toInt() : 0;
      if ((status != null && status != 'success') || code != 0) {
        // Jamendo v3.0 code 5 = invalid client_id; code 22 = rate limit exceeded.
        if (code == 5) {
          throw const ServiceUnavailableException(
            'Online music provider credentials are invalid. Check JAMENDO_CLIENT_ID on the server.',
            'jamendo_invalid_credentials',
          );
        }
        if (code == 22) {
          throw const TooManyRequestsException(
            'Online music provider rate limit reached. Please try again shortly.',
          );
        }
        throw const ServiceUnavailableException(
          'Online music provider could not complete the request.',
          'jamendo_api_error',
        );
      }
    }

    return decoded;
  }

  Future<JamendoRawResponse> _defaultFetch(Uri uri) async {
    final ownedClient = _httpClient == null;
    final client = _httpClient ?? HttpClient();
    client.connectionTimeout = _environment.requestTimeout;
    try {
      final request = await client
          .getUrl(uri)
          .timeout(_environment.requestTimeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(
        _environment.requestTimeout,
      );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_environment.requestTimeout);
      return JamendoRawResponse(statusCode: response.statusCode, body: body);
    } finally {
      if (ownedClient) {
        client.close(force: true);
      }
    }
  }

  void _storePageCache(String key, JamendoTrackPage page) {
    if (_pageCache.length >= 64) {
      _pageCache.remove(_pageCache.keys.first);
    }
    _pageCache[key] = _CacheEntry<JamendoTrackPage>(
      value: page,
      expiresAt: DateTime.now().toUtc().add(_cacheTtl),
    );
  }

  static String _formatGenreName(String slug) {
    final parts = slug.split(RegExp(r'[-_\s]+'));
    return parts
        .where((p) => p.isNotEmpty)
        .map((p) => '${p[0].toUpperCase()}${p.substring(1)}')
        .join(' ');
  }
}
