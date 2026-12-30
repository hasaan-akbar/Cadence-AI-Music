import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../models/online_track_model.dart';
import '../services/online_music_service.dart';

/// State provider for online Jamendo music discovery, trending tracks, genre
/// browsing, debounced search, and track metadata details.
class OnlineMusicProvider extends ChangeNotifier {
  OnlineMusicProvider({
    OnlineMusicService? service,
    this.debounceDuration = const Duration(milliseconds: 350),
  }) : _service = service ?? OnlineMusicService();

  final OnlineMusicService _service;
  final Duration debounceDuration;

  Timer? _searchDebounce;
  int _searchSequence = 0;
  bool _isDisposed = false;

  // Discovery (Audius Trending + Jamendo Trending + Genres + Popular Artists + Featured Albums)
  List<OnlineTrackModel> _trendingTracks = const <OnlineTrackModel>[];
  List<OnlineTrackModel> _audiusTrendingTracks = const <OnlineTrackModel>[];
  String _trendingOrder = 'popularity_week';
  List<OnlineGenreModel> _genres = const <OnlineGenreModel>[];
  String? _selectedGenre;
  List<OnlineTrackModel> _genreTracks = const <OnlineTrackModel>[];
  List<OnlineArtistModel> _popularArtists = const <OnlineArtistModel>[];
  List<OnlineAlbumModel> _featuredAlbums = const <OnlineAlbumModel>[];
  bool _isLoadingDiscovery = false;
  bool _isLoadingAudiusTrending = false;
  bool _isLoadingMoreTrending = false;
  bool _hasMoreTrending = false;
  bool _isLoadingGenreTracks = false;
  bool _isLoadingMoreGenreTracks = false;
  bool _hasMoreGenreTracks = false;
  bool _isLoadingArtists = false;
  bool _isLoadingMoreArtists = false;
  bool _hasMoreArtists = false;
  bool _isLoadingAlbums = false;
  bool _isLoadingMoreAlbums = false;
  bool _hasMoreAlbums = false;
  bool _hasLoadedDiscovery = false;
  Failure? _discoveryFailure;
  Failure? _audiusTrendingFailure;
  Failure? _genreFailure;
  Failure? _artistsFailure;
  Failure? _albumsFailure;

  // Search & Multilingual Pashto Discovery
  String _searchQuery = '';
  String _searchProvider = 'all';
  List<OnlineTrackModel> _searchResults = const <OnlineTrackModel>[];
  bool _isSearching = false;
  bool _isLoadingMoreSearch = false;
  bool _hasMoreSearch = false;
  bool _isPashtoDiscoveryMode = false;
  Failure? _searchFailure;

  List<OnlineTrackModel> get trendingTracks => _trendingTracks;
  List<OnlineTrackModel> get audiusTrendingTracks => _audiusTrendingTracks;
  bool get isLoadingAudiusTrending => _isLoadingAudiusTrending;
  Failure? get audiusTrendingFailure => _audiusTrendingFailure;

  /// Combined trending catalog prioritizing Audius trending tracks with
  /// Jamendo trending tracks as a complementary source / fallback, deduplicated
  /// by canonical track ID.
  List<OnlineTrackModel> get combinedTrendingTracks {
    final seen = <String>{};
    final result = <OnlineTrackModel>[];
    for (final track in _audiusTrendingTracks) {
      if (track.isPlayable && seen.add(track.canonicalTrackId)) {
        result.add(track);
      }
    }
    for (final track in _trendingTracks) {
      if (track.isPlayable && seen.add(track.canonicalTrackId)) {
        result.add(track);
      }
    }
    return List<OnlineTrackModel>.unmodifiable(result);
  }

  String get trendingOrder => _trendingOrder;
  List<OnlineGenreModel> get genres => _genres;
  String? get selectedGenre => _selectedGenre;
  List<OnlineTrackModel> get genreTracks => _genreTracks;
  List<OnlineArtistModel> get popularArtists => _popularArtists;
  List<OnlineAlbumModel> get featuredAlbums => _featuredAlbums;
  bool get isLoadingDiscovery => _isLoadingDiscovery;
  bool get isLoadingMoreTrending => _isLoadingMoreTrending;
  bool get hasMoreTrending => _hasMoreTrending;
  bool get isLoadingGenreTracks => _isLoadingGenreTracks;
  bool get isLoadingMoreGenreTracks => _isLoadingMoreGenreTracks;
  bool get hasMoreGenreTracks => _hasMoreGenreTracks;
  bool get isLoadingArtists => _isLoadingArtists;
  bool get isLoadingMoreArtists => _isLoadingMoreArtists;
  bool get hasMoreArtists => _hasMoreArtists;
  bool get isLoadingAlbums => _isLoadingAlbums;
  bool get isLoadingMoreAlbums => _isLoadingMoreAlbums;
  bool get hasMoreAlbums => _hasMoreAlbums;
  bool get hasLoadedDiscovery => _hasLoadedDiscovery;
  Failure? get discoveryFailure => _discoveryFailure;
  Failure? get genreFailure => _genreFailure;
  Failure? get artistsFailure => _artistsFailure;
  Failure? get albumsFailure => _albumsFailure;

  String get searchQuery => _searchQuery;
  String get searchProvider => _searchProvider;
  List<OnlineTrackModel> get searchResults => _searchResults;
  bool get isSearching => _isSearching;
  bool get isLoadingMoreSearch => _isLoadingMoreSearch;
  bool get hasMoreSearch => _hasMoreSearch;
  bool get isPashtoDiscoveryMode => _isPashtoDiscoveryMode;
  Failure? get searchFailure => _searchFailure;

  /// Loads trending Jamendo tracks, genres, popular artists, and featured albums.
  /// Artists and albums load sequentially with isolated failures so an upstream
  /// error in one section never blocks trending tracks or triggers rate-limit bursts.
  Future<void> loadDiscovery({bool refresh = false}) async {
    if (_isLoadingDiscovery) return;
    if (_hasLoadedDiscovery && !refresh && _trendingTracks.isNotEmpty) return;

    _isLoadingDiscovery = true;
    _discoveryFailure = null;
    _safeNotify();

    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        _service.getTrendingTracks(limit: 12, order: _trendingOrder),
        _service.getGenres(),
      ]);
      final trendingPage = results[0] as OnlineTrackPageResult;
      final fetchedGenres = results[1] as List<OnlineGenreModel>;
      _trendingTracks = trendingPage.tracks;
      _hasMoreTrending = trendingPage.hasMore;
      _genres = fetchedGenres;
      _hasLoadedDiscovery = true;
    } catch (e) {
      _discoveryFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      _isLoadingDiscovery = false;
      _safeNotify();
    }

    // Load Audius trending independently so Audius failures never block Jamendo
    // and Jamendo failures never block Audius.
    await loadAudiusTrending(refresh: refresh);

    // Avoid cascading secondary Jamendo requests when primary Jamendo discovery failed.
    if (_discoveryFailure != null) return;

    // Load artists & albums after primary tracks/genres without failing discovery.
    await loadPopularArtists(refresh: refresh);
    await loadFeaturedAlbums(refresh: refresh);
  }

  /// Loads trending Audius tracks independently (`GET /api/v1/music/online/audius/trending`).
  Future<void> loadAudiusTrending({bool refresh = false}) async {
    if (_isLoadingAudiusTrending) return;
    if (!refresh && _audiusTrendingTracks.isNotEmpty) return;

    _isLoadingAudiusTrending = true;
    _audiusTrendingFailure = null;
    _safeNotify();

    try {
      final page = await _service.getAudiusTrendingTracks(limit: 12);
      _audiusTrendingTracks = page.tracks;
    } catch (e) {
      _audiusTrendingFailure = ErrorHandler.handle(
        e,
        tag: 'OnlineMusicProvider',
      );
    } finally {
      _isLoadingAudiusTrending = false;
      _safeNotify();
    }
  }

  /// Switches the Jamendo popularity chart window (`popularity_week`,
  /// `popularity_month`, or `popularity_total`) and reloads trending tracks.
  Future<void> setTrendingOrder(String order) async {
    final normalized = order.trim().toLowerCase();
    if (normalized == _trendingOrder && _trendingTracks.isNotEmpty) return;
    _trendingOrder = normalized;
    _isLoadingDiscovery = true;
    _discoveryFailure = null;
    _safeNotify();
    try {
      final page = await _service.getTrendingTracks(
        limit: 12,
        order: _trendingOrder,
      );
      _trendingTracks = page.tracks;
      _hasMoreTrending = page.hasMore;
    } catch (e) {
      _discoveryFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      _isLoadingDiscovery = false;
      _safeNotify();
    }
  }

  /// Loads popular Jamendo artists.
  Future<void> loadPopularArtists({bool refresh = false}) async {
    if (_isLoadingArtists) return;
    if (!refresh && _popularArtists.isNotEmpty) return;
    _isLoadingArtists = true;
    _artistsFailure = null;
    _safeNotify();
    try {
      final page = await _service.getPopularArtists(limit: 12);
      _popularArtists = page.artists;
      _hasMoreArtists = page.hasMore;
    } catch (e) {
      _artistsFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      _isLoadingArtists = false;
      _safeNotify();
    }
  }

  /// Loads the next page of popular artists, deduplicating by artist ID.
  Future<void> loadMoreArtists() async {
    if (_isLoadingArtists || _isLoadingMoreArtists || !_hasMoreArtists) return;
    _isLoadingMoreArtists = true;
    _safeNotify();
    try {
      final page = await _service.getPopularArtists(
        limit: 12,
        offset: _popularArtists.length,
      );
      final seen = _popularArtists.map((a) => a.id).toSet();
      _popularArtists = List<OnlineArtistModel>.unmodifiable(<OnlineArtistModel>[
        ..._popularArtists,
        for (final item in page.artists)
          if (seen.add(item.id)) item,
      ]);
      _hasMoreArtists = page.hasMore;
    } catch (e) {
      _artistsFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      _isLoadingMoreArtists = false;
      _safeNotify();
    }
  }

  /// Loads featured Jamendo albums.
  Future<void> loadFeaturedAlbums({bool refresh = false}) async {
    if (_isLoadingAlbums) return;
    if (!refresh && _featuredAlbums.isNotEmpty) return;
    _isLoadingAlbums = true;
    _albumsFailure = null;
    _safeNotify();
    try {
      final page = await _service.getFeaturedAlbums(limit: 12);
      _featuredAlbums = page.albums;
      _hasMoreAlbums = page.hasMore;
    } catch (e) {
      _albumsFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      _isLoadingAlbums = false;
      _safeNotify();
    }
  }

  /// Loads the next page of featured albums, deduplicating by album ID.
  Future<void> loadMoreAlbums() async {
    if (_isLoadingAlbums || _isLoadingMoreAlbums || !_hasMoreAlbums) return;
    _isLoadingMoreAlbums = true;
    _safeNotify();
    try {
      final page = await _service.getFeaturedAlbums(
        limit: 12,
        offset: _featuredAlbums.length,
      );
      final seen = _featuredAlbums.map((a) => a.id).toSet();
      _featuredAlbums = List<OnlineAlbumModel>.unmodifiable(<OnlineAlbumModel>[
        ..._featuredAlbums,
        for (final item in page.albums)
          if (seen.add(item.id)) item,
      ]);
      _hasMoreAlbums = page.hasMore;
    } catch (e) {
      _albumsFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      _isLoadingMoreAlbums = false;
      _safeNotify();
    }
  }

  /// Fetches artist metadata from `GET /api/v1/music/online/artists/:id`.
  Future<OnlineArtistModel?> fetchArtistDetails(String artistId) async {
    try {
      return await _service.getArtistDetails(artistId);
    } catch (e) {
      ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
      return null;
    }
  }

  /// Fetches paginated tracks for a specific Jamendo artist.
  Future<OnlineTrackPageResult> fetchArtistTracks(
    String artistId, {
    int limit = 20,
    int offset = 0,
  }) {
    return _service.getArtistTracks(
      artistId: artistId,
      limit: limit,
      offset: offset,
    );
  }

  /// Fetches album metadata from `GET /api/v1/music/online/albums/:id`.
  Future<OnlineAlbumModel?> fetchAlbumDetails(String albumId) async {
    try {
      return await _service.getAlbumDetails(albumId);
    } catch (e) {
      ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
      return null;
    }
  }

  /// Fetches paginated tracks for a specific Jamendo album.
  Future<OnlineTrackPageResult> fetchAlbumTracks(
    String albumId, {
    int limit = 20,
    int offset = 0,
  }) {
    return _service.getAlbumTracks(
      albumId: albumId,
      limit: limit,
      offset: offset,
    );
  }

  /// Loads the next page of trending tracks, deduplicating by track ID.
  Future<void> loadMoreTrending() async {
    if (_isLoadingDiscovery || _isLoadingMoreTrending || !_hasMoreTrending) {
      return;
    }
    _isLoadingMoreTrending = true;
    _safeNotify();
    try {
      final page = await _service.getTrendingTracks(
        limit: 12,
        offset: _trendingTracks.length,
        order: _trendingOrder,
      );
      _trendingTracks = _appendUnique(_trendingTracks, page.tracks);
      _hasMoreTrending = page.hasMore;
    } catch (e) {
      _discoveryFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      _isLoadingMoreTrending = false;
      _safeNotify();
    }
  }

  /// Selects a Jamendo genre tag and fetches matching tracks (or clears selection).
  Future<void> selectGenre(String? genreId) async {
    final normalized = genreId?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty || normalized == _selectedGenre) {
      _selectedGenre = null;
      _genreTracks = const <OnlineTrackModel>[];
      _genreFailure = null;
      _safeNotify();
      return;
    }

    _selectedGenre = normalized;
    _isLoadingGenreTracks = true;
    _genreFailure = null;
    _safeNotify();

    try {
      final page = await _service.getTracksByGenre(genre: normalized, limit: 15);
      if (_selectedGenre != normalized) return;
      _genreTracks = page.tracks;
      _hasMoreGenreTracks = page.hasMore;
    } catch (e) {
      if (_selectedGenre != normalized) return;
      _genreFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      if (_selectedGenre == normalized) {
        _isLoadingGenreTracks = false;
        _safeNotify();
      }
    }
  }

  /// Loads the next page of tracks for the currently selected genre.
  Future<void> loadMoreGenreTracks() async {
    final genre = _selectedGenre;
    if (genre == null ||
        _isLoadingGenreTracks ||
        _isLoadingMoreGenreTracks ||
        !_hasMoreGenreTracks) {
      return;
    }
    _isLoadingMoreGenreTracks = true;
    _safeNotify();
    try {
      final page = await _service.getTracksByGenre(
        genre: genre,
        limit: 15,
        offset: _genreTracks.length,
      );
      if (_selectedGenre != genre) return;
      _genreTracks = _appendUnique(_genreTracks, page.tracks);
      _hasMoreGenreTracks = page.hasMore;
    } catch (e) {
      if (_selectedGenre != genre) return;
      _genreFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      if (_selectedGenre == genre) {
        _isLoadingMoreGenreTracks = false;
        _safeNotify();
      }
    }
  }

  /// Debounced search invoked as the user types.
  void onSearchQueryChanged(String query) {
    _searchQuery = query;
    _searchDebounce?.cancel();
    if (query.trim().isEmpty) {
      clearSearch();
      return;
    }
    _searchDebounce = Timer(debounceDuration, () {
      unawaited(search(query));
    });
  }

  /// Switches the active online catalog search provider (`all`, `jamendo`, or
  /// `audius`) and re-runs the current search if a query is active.
  Future<void> setSearchProvider(String provider) async {
    final normalized = provider.trim().toLowerCase();
    if (normalized != 'all' &&
        normalized != 'jamendo' &&
        normalized != 'audius') {
      return;
    }
    if (normalized == _searchProvider) return;
    _searchProvider = normalized;
    _safeNotify();
    if (_searchQuery.trim().isNotEmpty && !_isPashtoDiscoveryMode) {
      await search(_searchQuery);
    }
  }

  /// Executes an online track search immediately using the selected provider
  /// (`all`, `jamendo`, or `audius`).
  Future<void> search(String query, {String? provider}) async {
    _searchDebounce?.cancel();
    final trimmed = query.trim();
    _searchQuery = query;
    if (provider != null) {
      final normalized = provider.trim().toLowerCase();
      if (normalized == 'all' ||
          normalized == 'jamendo' ||
          normalized == 'audius') {
        _searchProvider = normalized;
      }
    }
    if (trimmed.isEmpty) {
      clearSearch();
      return;
    }

    final seq = ++_searchSequence;
    _isSearching = true;
    _isLoadingMoreSearch = false;
    _isPashtoDiscoveryMode = false;
    _searchFailure = null;
    _safeNotify();

    try {
      final page = await _service.searchTracks(
        query: trimmed,
        provider: _searchProvider,
        limit: 20,
      );
      if (seq != _searchSequence) return;
      _searchResults = page.tracks;
      _hasMoreSearch = page.hasMore;
    } catch (e) {
      if (seq != _searchSequence) return;
      _searchFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      if (seq == _searchSequence) {
        _isSearching = false;
        _safeNotify();
      }
    }
  }

  /// Loads the next page of online search results, deduplicating by canonical track ID.
  Future<void> loadMoreSearchResults() async {
    final trimmed = _searchQuery.trim();
    if (trimmed.isEmpty ||
        _isSearching ||
        _isLoadingMoreSearch ||
        !_hasMoreSearch ||
        _isPashtoDiscoveryMode) {
      return;
    }
    final seq = _searchSequence;
    _isLoadingMoreSearch = true;
    _safeNotify();
    try {
      final page = await _service.searchTracks(
        query: trimmed,
        provider: _searchProvider,
        limit: 20,
        offset: _searchResults.length,
      );
      if (seq != _searchSequence) return;
      _searchResults = _appendUnique(_searchResults, page.tracks);
      _hasMoreSearch = page.hasMore;
    } catch (e) {
      if (seq != _searchSequence) return;
      _searchFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      if (seq == _searchSequence) {
        _isLoadingMoreSearch = false;
        _safeNotify();
      }
    }
  }

  /// Multilingual Pashto discovery combining romanized and Pashto-script
  /// queries, deduplicated by Jamendo track ID without fabricating results.
  Future<void> discoverPashtoMusic() async {
    _searchDebounce?.cancel();
    final seq = ++_searchSequence;
    _searchQuery = 'Pashto';
    _isPashtoDiscoveryMode = true;
    _isSearching = true;
    _hasMoreSearch = false;
    _searchFailure = null;
    _safeNotify();

    const queries = <String>['Pashto', 'Pushto', 'Pakhto', 'پښتو'];
    try {
      final pages = await Future.wait<OnlineTrackPageResult>(
        queries.map((q) => _service.searchTracks(query: q, limit: 15)),
      );
      if (seq != _searchSequence) return;
      var combined = const <OnlineTrackModel>[];
      for (final page in pages) {
        combined = _appendUnique(combined, page.tracks);
      }
      // Prioritize tracks with verified `ps` language metadata first.
      final sorted = List<OnlineTrackModel>.from(combined)
        ..sort((a, b) {
          if (a.isVerifiedPashto == b.isVerifiedPashto) return 0;
          return a.isVerifiedPashto ? -1 : 1;
        });
      _searchResults = List<OnlineTrackModel>.unmodifiable(sorted);
    } catch (e) {
      if (seq != _searchSequence) return;
      _searchFailure = ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
    } finally {
      if (seq == _searchSequence) {
        _isSearching = false;
        _safeNotify();
      }
    }
  }

  void clearSearch() {
    _searchDebounce?.cancel();
    _searchSequence++;
    _searchQuery = '';
    _searchResults = const <OnlineTrackModel>[];
    _hasMoreSearch = false;
    _isSearching = false;
    _isLoadingMoreSearch = false;
    _isPashtoDiscoveryMode = false;
    _searchFailure = null;
    _safeNotify();
  }

  static List<OnlineTrackModel> _appendUnique(
    List<OnlineTrackModel> existing,
    List<OnlineTrackModel> incoming,
  ) {
    final seen = existing.map((t) => t.canonicalTrackId).toSet();
    return List<OnlineTrackModel>.unmodifiable(<OnlineTrackModel>[
      ...existing,
      for (final item in incoming)
        if (seen.add(item.canonicalTrackId)) item,
    ]);
  }

  /// Fetches full track metadata from either Jamendo or Audius based on
  /// track ID prefix (`audius_` vs `jamendo_` / numeric).
  Future<OnlineTrackModel?> fetchTrackDetails(
    String trackId, {
    String? source,
  }) async {
    try {
      final isAudius =
          source?.trim().toLowerCase() == 'audius' ||
          trackId.trim().startsWith('audius_');
      if (isAudius) {
        return await _service.getAudiusTrackDetails(trackId);
      }
      return await _service.getTrackDetails(trackId);
    } catch (e) {
      ErrorHandler.handle(e, tag: 'OnlineMusicProvider');
      return null;
    }
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _searchDebounce?.cancel();
    super.dispose();
  }
}
