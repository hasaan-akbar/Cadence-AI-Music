import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../config/jamendo_environment.dart';
import '../../../security/circuit_breaker.dart';
import '../../../shared/exceptions/api_exception.dart';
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

/// Paginated result returned by [JamendoService] artist discovery queries.
class JamendoArtistPage {
  const JamendoArtistPage({
    required this.artists,
    required this.limit,
    required this.offset,
    required this.hasMore,
    this.resultsCount = 0,
  });

  final List<OnlineArtist> artists;
  final int limit;
  final int offset;
  final bool hasMore;
  final int resultsCount;
}

/// Paginated result returned by [JamendoService] album discovery queries.
class JamendoAlbumPage {
  const JamendoAlbumPage({
    required this.albums,
    required this.limit,
    required this.offset,
    required this.hasMore,
    this.resultsCount = 0,
  });

  final List<OnlineAlbum> albums;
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
    required this._environment,
    this._fetcher,
    this._httpClient,
    CircuitBreaker? circuitBreaker,
    this._cacheTtl = const Duration(minutes: 5),
    this._searchCacheTtl = const Duration(minutes: 2),
    this._genresCacheTtl = const Duration(minutes: 15),
  }) : _circuitBreaker = circuitBreaker ?? CircuitBreaker();

  static const int defaultLimit = 20;
  static const int maxLimit = 50;
  static const int _maxTransientRetries = 2;
  static const int _maxPageCacheEntries = 64;
  static const Set<String> supportedTrendingOrders = <String>{
    'popularity_week',
    'popularity_month',
    'popularity_total',
  };
  static const Set<String> supportedAlbumOrders = <String>{
    'popularity_week',
    'popularity_month',
    'popularity_total',
    'releasedate_desc',
  };
  static const Set<String> supportedSearchFields = <String>{
    'all',
    'title',
    'artist',
    'album',
  };

  /// Normalizes a user search string by trimming and collapsing whitespace.
  static String normalizeSearchQuery(String raw) =>
      raw.trim().replaceAll(RegExp(r'\s+'), ' ');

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
  final CircuitBreaker _circuitBreaker;
  final Duration _cacheTtl;
  final Duration _searchCacheTtl;
  final Duration _genresCacheTtl;
  HttpClient? _ownedHttpClient;

  final Map<String, _CacheEntry<JamendoTrackPage>> _pageCache =
      <String, _CacheEntry<JamendoTrackPage>>{};
  final Map<String, _CacheEntry<JamendoArtistPage>> _artistPageCache =
      <String, _CacheEntry<JamendoArtistPage>>{};
  final Map<String, _CacheEntry<JamendoAlbumPage>> _albumPageCache =
      <String, _CacheEntry<JamendoAlbumPage>>{};
  final Map<String, _CacheEntry<OnlineTrack>> _trackCache =
      <String, _CacheEntry<OnlineTrack>>{};
  final Map<String, _CacheEntry<OnlineArtist>> _artistCache =
      <String, _CacheEntry<OnlineArtist>>{};
  final Map<String, _CacheEntry<OnlineAlbum>> _albumCache =
      <String, _CacheEntry<OnlineAlbum>>{};
  _CacheEntry<List<OnlineGenre>>? _genresCache;

  bool get isConfigured => _environment.isConfigured;

  /// Sanitized availability status safe for health checks and monitoring.
  Map<String, Object?> availabilityStatus() => <String, Object?>{
    'configured': isConfigured,
    'circuit': _circuitBreaker.toStatusJson(),
  };

  /// Closes the internally owned reusable [HttpClient] (if created).
  /// Never closes an externally injected `httpClient`.
  void close({bool force = false}) {
    final owned = _ownedHttpClient;
    if (owned != null) {
      owned.close(force: force);
      _ownedHttpClient = null;
    }
  }

  /// Searches streamable Jamendo tracks matching [query] across title, artist,
  /// album, and genres (or a specific [field]: `title`, `artist`, `album`).
  ///
  /// Applies token-level relevance validation to reject Jamendo's loose
  /// `search=` OR-tokenization false positives (e.g., alphanumeric gibberish
  /// matching only its numeric suffix) and caches successful pages with a short
  /// TTL ([_searchCacheTtl]).
  Future<JamendoTrackPage> searchTracks({
    required String query,
    String field = 'all',
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final normalizedDisplay = normalizeSearchQuery(query);
    if (normalizedDisplay.isEmpty) {
      throw const BadRequestException(
        'Search query parameter "q" must not be empty.',
        code: 'invalid_query',
      );
    }

    final normalizedField = field.trim().toLowerCase();
    if (!supportedSearchFields.contains(normalizedField)) {
      throw BadRequestException(
        'Unsupported search field "$normalizedField". Allowed values: '
        '${supportedSearchFields.join(', ')}.',
        code: 'invalid_search_field',
      );
    }

    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;
    final normalizedLower = normalizedDisplay.toLowerCase();

    final cacheKey =
        'search:$normalizedField:$normalizedLower:$safeLimit:$safeOffset';
    final cached = _pageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final queryParams = <String, String>{
      'limit': '$safeLimit',
      'offset': '$safeOffset',
    };
    switch (normalizedField) {
      case 'title':
        queryParams['namesearch'] = normalizedDisplay;
        queryParams['order'] = 'popularity_total';
      case 'artist':
        queryParams['artist_name'] = normalizedDisplay;
        queryParams['order'] = 'popularity_total';
      case 'album':
        queryParams['album_name'] = normalizedDisplay;
        queryParams['order'] = 'popularity_total';
      default:
        queryParams['search'] = normalizedDisplay;
        queryParams['order'] = 'relevance';
    }

    final uri = _buildTracksUri(queryParams);
    final rawPage = await _fetchTrackPage(
      uri,
      limit: safeLimit,
      offset: safeOffset,
    );

    final validated = rawPage.tracks
        .where(
          (track) => _matchesSearchQuery(
            track,
            normalizedQueryLower: normalizedLower,
            field: normalizedField,
          ),
        )
        .toList(growable: false);

    final filteredPage = JamendoTrackPage(
      tracks: List<OnlineTrack>.unmodifiable(validated),
      limit: rawPage.limit,
      offset: rawPage.offset,
      hasMore: validated.isNotEmpty && rawPage.hasMore,
      resultsCount: validated.length,
    );

    _storePageCache(cacheKey, filteredPage, ttl: _searchCacheTtl);
    return filteredPage;
  }

  static bool _matchesSearchQuery(
    OnlineTrack track, {
    required String normalizedQueryLower,
    required String field,
  }) {
    final tokens = normalizedQueryLower
        .split(' ')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList(growable: false);
    if (tokens.isEmpty) return false;

    final String haystack;
    switch (field) {
      case 'title':
        haystack = track.name.toLowerCase();
      case 'artist':
        haystack = track.artistName.toLowerCase();
      case 'album':
        haystack = (track.albumName ?? '').toLowerCase();
      default:
        haystack = <String>[
          track.name,
          track.artistName,
          if (track.albumName != null) track.albumName!,
          if (track.genre != null) track.genre!,
          ...track.genres,
        ].join(' ').toLowerCase();
    }

    if (haystack.trim().isEmpty) return false;
    final compactHaystack = haystack.replaceAll(RegExp(r'[^a-z0-9]'), '');

    for (final token in tokens) {
      if (haystack.contains(token)) continue;
      final compactToken = token.replaceAll(RegExp(r'[^a-z0-9]'), '');
      if (compactToken.isNotEmpty && compactHaystack.contains(compactToken)) {
        continue;
      }
      return false;
    }
    return true;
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

  /// Fetches popular artists from Jamendo's `/artists/` endpoint ordered by
  /// source-provided popularity (`popularity_week`, `popularity_month`, or
  /// `popularity_total`).
  Future<JamendoArtistPage> getPopularArtists({
    String order = 'popularity_week',
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final normalizedOrder = supportedTrendingOrders.contains(order)
        ? order
        : 'popularity_week';
    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;

    final cacheKey = 'artists:$normalizedOrder:$safeLimit:$safeOffset';
    final cached = _artistPageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildEndpointUri('/artists/', <String, String>{
      'order': normalizedOrder,
      'limit': '$safeLimit',
      'offset': '$safeOffset',
      'hasimage': 'true',
    });

    final payload = await _getJson(uri);
    final rawResults = payload['results'];
    final headers = payload['headers'];
    final resultsList = rawResults is List ? rawResults : const <dynamic>[];
    final seenIds = <String>{};
    final artists = <OnlineArtist>[];
    for (final item in resultsList) {
      if (item is Map<String, dynamic>) {
        final artist = OnlineArtist.fromJamendoJson(item);
        if (artist.id.isNotEmpty && seenIds.add(artist.id)) {
          artists.add(artist);
        }
      }
    }

    final rawCount = headers is Map ? headers['results_count'] : null;
    final resultsCount = rawCount is num
        ? rawCount.toInt()
        : resultsList.length;
    final page = JamendoArtistPage(
      artists: List<OnlineArtist>.unmodifiable(artists),
      limit: safeLimit,
      offset: safeOffset,
      hasMore: resultsList.length >= safeLimit,
      resultsCount: resultsCount,
    );
    _storeBoundedCache(_artistPageCache, cacheKey, page);
    return page;
  }

  /// Fetches a single Jamendo artist by numeric [artistId].
  Future<OnlineArtist> getArtistById(String artistId) async {
    final trimmed = artistId.trim();
    if (trimmed.isEmpty || !RegExp(r'^\d{1,12}$').hasMatch(trimmed)) {
      throw const BadRequestException(
        'Artist ID must be a valid numeric Jamendo identifier.',
        code: 'invalid_artist_id',
      );
    }

    final cached = _artistCache[trimmed];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildEndpointUri('/artists/', <String, String>{
      'id': trimmed,
      'limit': '1',
    });
    final payload = await _getJson(uri);
    final results = payload['results'];
    if (results is! List ||
        results.isEmpty ||
        results.first is! Map<String, dynamic>) {
      throw NotFoundException('Online artist "$trimmed" was not found.');
    }

    final artist = OnlineArtist.fromJamendoJson(
      results.first as Map<String, dynamic>,
    );
    if (artist.id.isEmpty) {
      throw NotFoundException('Online artist "$trimmed" was not found.');
    }

    _storeBoundedCache(_artistCache, trimmed, artist);
    return artist;
  }

  /// Fetches streamable Jamendo tracks for a specific numeric [artistId].
  Future<JamendoTrackPage> getArtistTracks({
    required String artistId,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final trimmed = artistId.trim();
    if (trimmed.isEmpty || !RegExp(r'^\d{1,12}$').hasMatch(trimmed)) {
      throw const BadRequestException(
        'Artist ID must be a valid numeric Jamendo identifier.',
        code: 'invalid_artist_id',
      );
    }

    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;
    final cacheKey = 'artist_tracks:$trimmed:$safeLimit:$safeOffset';
    final cached = _pageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildTracksUri(<String, String>{
      'artist_id': trimmed,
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

  /// Fetches featured/popular albums from Jamendo's `/albums/` endpoint.
  Future<JamendoAlbumPage> getFeaturedAlbums({
    String order = 'popularity_week',
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final normalizedOrder = supportedAlbumOrders.contains(order)
        ? order
        : 'popularity_week';
    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;

    final cacheKey = 'albums:$normalizedOrder:$safeLimit:$safeOffset';
    final cached = _albumPageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildEndpointUri('/albums/', <String, String>{
      'order': normalizedOrder,
      'limit': '$safeLimit',
      'offset': '$safeOffset',
      'imagesize': '400',
    });

    final payload = await _getJson(uri);
    final rawResults = payload['results'];
    final headers = payload['headers'];
    final resultsList = rawResults is List ? rawResults : const <dynamic>[];
    final seenIds = <String>{};
    final albums = <OnlineAlbum>[];
    for (final item in resultsList) {
      if (item is Map<String, dynamic>) {
        final album = OnlineAlbum.fromJamendoJson(item);
        if (album.id.isNotEmpty && seenIds.add(album.id)) {
          albums.add(album);
        }
      }
    }

    final rawCount = headers is Map ? headers['results_count'] : null;
    final resultsCount = rawCount is num
        ? rawCount.toInt()
        : resultsList.length;
    final page = JamendoAlbumPage(
      albums: List<OnlineAlbum>.unmodifiable(albums),
      limit: safeLimit,
      offset: safeOffset,
      hasMore: resultsList.length >= safeLimit,
      resultsCount: resultsCount,
    );
    _storeBoundedCache(_albumPageCache, cacheKey, page);
    return page;
  }

  /// Fetches a single Jamendo album by numeric [albumId].
  Future<OnlineAlbum> getAlbumById(String albumId) async {
    final trimmed = albumId.trim();
    if (trimmed.isEmpty || !RegExp(r'^\d{1,12}$').hasMatch(trimmed)) {
      throw const BadRequestException(
        'Album ID must be a valid numeric Jamendo identifier.',
        code: 'invalid_album_id',
      );
    }

    final cached = _albumCache[trimmed];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildEndpointUri('/albums/', <String, String>{
      'id': trimmed,
      'limit': '1',
      'imagesize': '400',
    });
    final payload = await _getJson(uri);
    final results = payload['results'];
    if (results is! List ||
        results.isEmpty ||
        results.first is! Map<String, dynamic>) {
      throw NotFoundException('Online album "$trimmed" was not found.');
    }

    final album = OnlineAlbum.fromJamendoJson(
      results.first as Map<String, dynamic>,
    );
    if (album.id.isEmpty) {
      throw NotFoundException('Online album "$trimmed" was not found.');
    }

    _storeBoundedCache(_albumCache, trimmed, album);
    return album;
  }

  /// Fetches streamable Jamendo tracks belonging to a specific numeric [albumId].
  Future<JamendoTrackPage> getAlbumTracks({
    required String albumId,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final trimmed = albumId.trim();
    if (trimmed.isEmpty || !RegExp(r'^\d{1,12}$').hasMatch(trimmed)) {
      throw const BadRequestException(
        'Album ID must be a valid numeric Jamendo identifier.',
        code: 'invalid_album_id',
      );
    }

    final safeLimit = limit.clamp(1, maxLimit);
    final safeOffset = offset < 0 ? 0 : offset;
    final cacheKey = 'album_tracks:$trimmed:$safeLimit:$safeOffset';
    final cached = _pageCache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.value;
    }

    final uri = _buildTracksUri(<String, String>{
      'album_id': trimmed,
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

  Uri _buildEndpointUri(String endpointPath, Map<String, String> params) {
    if (!_environment.isConfigured) {
      throw const ServiceUnavailableException(
        'Online music service is not configured on the server.',
        'jamendo_not_configured',
      );
    }

    final merged = <String, String>{
      'client_id': _environment.clientId,
      'format': 'json',
      ...params,
    };

    final base = Uri.parse('${_environment.apiBaseUrl}$endpointPath');
    return base.replace(queryParameters: merged);
  }

  Uri _buildTracksUri(Map<String, String> params) {
    return _buildEndpointUri('/tracks/', <String, String>{
      'audioformat': 'mp32',
      'imagesize': '400',
      'include': 'musicinfo',
      ...params,
    });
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
    final seenIds = <String>{};
    final tracks = <OnlineTrack>[];
    for (final item in resultsList) {
      if (item is Map<String, dynamic>) {
        final track = OnlineTrack.fromJamendoJson(item);
        if (track.id.isNotEmpty &&
            track.isStreamable &&
            isValidJamendoStreamUrl(track.audioUrl) &&
            seenIds.add(track.id)) {
          tracks.add(track);
        }
      }
    }

    final rawCount = headers is Map ? headers['results_count'] : null;
    final resultsCount = rawCount is num
        ? rawCount.toInt()
        : resultsList.length;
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
    if (!_circuitBreaker.allowRequest()) {
      throw const ServiceUnavailableException(
        'Online music provider is temporarily paused due to repeated upstream failures. Please retry shortly.',
        'jamendo_circuit_open',
      );
    }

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
        _circuitBreaker.recordFailure();
        throw const ServiceUnavailableException(
          'Secure connection to the online music provider failed.',
          'jamendo_tls_error',
        );
      }
    }

    if (raw == null) {
      _circuitBreaker.recordFailure();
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
      final code = headers['code'] is num
          ? (headers['code'] as num).toInt()
          : 0;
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

    _circuitBreaker.recordSuccess();
    return decoded;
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

  Future<JamendoRawResponse> _defaultFetch(Uri uri) async {
    final client = _acquireHttpClient();
    final request = await client
        .getUrl(uri)
        .timeout(_environment.requestTimeout);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(_environment.requestTimeout);
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(_environment.requestTimeout);
    return JamendoRawResponse(statusCode: response.statusCode, body: body);
  }

  void _storePageCache(String key, JamendoTrackPage page, {Duration? ttl}) {
    _storeBoundedCache(_pageCache, key, page, ttl: ttl);
  }

  void _storeBoundedCache<T>(
    Map<String, _CacheEntry<T>> cache,
    String key,
    T value, {
    Duration? ttl,
  }) {
    // Evict expired entries first, then oldest entry if still at capacity.
    if (cache.length >= _maxPageCacheEntries) {
      cache.removeWhere((_, entry) => !entry.isFresh);
    }
    if (cache.length >= _maxPageCacheEntries) {
      cache.remove(cache.keys.first);
    }
    cache[key] = _CacheEntry<T>(
      value: value,
      expiresAt: DateTime.now().toUtc().add(ttl ?? _cacheTtl),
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
