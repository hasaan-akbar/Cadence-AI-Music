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

  // Discovery (Trending + Genres)
  List<OnlineTrackModel> _trendingTracks = const <OnlineTrackModel>[];
  List<OnlineGenreModel> _genres = const <OnlineGenreModel>[];
  String? _selectedGenre;
  List<OnlineTrackModel> _genreTracks = const <OnlineTrackModel>[];
  bool _isLoadingDiscovery = false;
  bool _isLoadingMoreTrending = false;
  bool _hasMoreTrending = false;
  bool _isLoadingGenreTracks = false;
  bool _isLoadingMoreGenreTracks = false;
  bool _hasMoreGenreTracks = false;
  bool _hasLoadedDiscovery = false;
  Failure? _discoveryFailure;
  Failure? _genreFailure;

  // Search & Multilingual Pashto Discovery
  String _searchQuery = '';
  List<OnlineTrackModel> _searchResults = const <OnlineTrackModel>[];
  bool _isSearching = false;
  bool _isLoadingMoreSearch = false;
  bool _hasMoreSearch = false;
  bool _isPashtoDiscoveryMode = false;
  Failure? _searchFailure;

  List<OnlineTrackModel> get trendingTracks => _trendingTracks;
  List<OnlineGenreModel> get genres => _genres;
  String? get selectedGenre => _selectedGenre;
  List<OnlineTrackModel> get genreTracks => _genreTracks;
  bool get isLoadingDiscovery => _isLoadingDiscovery;
  bool get isLoadingMoreTrending => _isLoadingMoreTrending;
  bool get hasMoreTrending => _hasMoreTrending;
  bool get isLoadingGenreTracks => _isLoadingGenreTracks;
  bool get isLoadingMoreGenreTracks => _isLoadingMoreGenreTracks;
  bool get hasMoreGenreTracks => _hasMoreGenreTracks;
  bool get hasLoadedDiscovery => _hasLoadedDiscovery;
  Failure? get discoveryFailure => _discoveryFailure;
  Failure? get genreFailure => _genreFailure;

  String get searchQuery => _searchQuery;
  List<OnlineTrackModel> get searchResults => _searchResults;
  bool get isSearching => _isSearching;
  bool get isLoadingMoreSearch => _isLoadingMoreSearch;
  bool get hasMoreSearch => _hasMoreSearch;
  bool get isPashtoDiscoveryMode => _isPashtoDiscoveryMode;
  Failure? get searchFailure => _searchFailure;

  /// Loads trending Jamendo tracks and real Jamendo genres in parallel.
  Future<void> loadDiscovery({bool refresh = false}) async {
    if (_isLoadingDiscovery) return;
    if (_hasLoadedDiscovery && !refresh && _trendingTracks.isNotEmpty) return;

    _isLoadingDiscovery = true;
    _discoveryFailure = null;
    _safeNotify();

    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        _service.getTrendingTracks(limit: 12),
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
  }

  /// Loads the next page of weekly trending tracks, deduplicating by track ID.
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

  /// Executes an online Jamendo track search immediately.
  Future<void> search(String query) async {
    _searchDebounce?.cancel();
    final trimmed = query.trim();
    _searchQuery = query;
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
      final page = await _service.searchTracks(query: trimmed, limit: 20);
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

  /// Loads the next page of Jamendo search results, deduplicating by track ID.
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
    final seen = existing.map((t) => t.id).toSet();
    return List<OnlineTrackModel>.unmodifiable(<OnlineTrackModel>[
      ...existing,
      for (final item in incoming)
        if (seen.add(item.id)) item,
    ]);
  }

  /// Fetches full track metadata from `GET /api/v1/music/online/track/:id`.
  Future<OnlineTrackModel?> fetchTrackDetails(String trackId) async {
    try {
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
