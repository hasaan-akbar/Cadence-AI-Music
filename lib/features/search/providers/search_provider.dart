import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../../../core/utils/logger.dart';
import '../models/search_result_model.dart';
import '../repositories/search_repository.dart';

/// Manages debounced search input, category filters, catalog results,
/// suggestions, explore sections, and recent search history.
class SearchProvider extends ChangeNotifier {
  SearchProvider({
    SearchRepository? repository,
    this.readAccessToken,
    this.debounceDuration = const Duration(milliseconds: 300),
    this.pageSize = 20,
  }) : _repository = repository ?? SearchRepository();

  final SearchRepository _repository;
  final Future<String?> Function()? readAccessToken;
  final Duration debounceDuration;
  final int pageSize;

  Timer? _debounceTimer;
  int _requestSequence = 0;

  String _query = '';
  SearchFilterOptions _filters = const SearchFilterOptions();
  List<SearchResultModel> _results = const <SearchResultModel>[];
  List<String> _suggestions = const <String>[];
  List<RecentSearchItem> _recentSearches = const <RecentSearchItem>[];
  SearchExplorePayload _explore = const SearchExplorePayload();
  SearchResultCounts _counts = const SearchResultCounts();
  SearchPagination _pagination = const SearchPagination();

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _isLoadingRecentSearches = false;
  bool _hasLoadedExplore = false;
  Failure? _failure;
  Failure? _recentSearchesFailure;

  String get query => _query;
  SearchFilterOptions get filters => _filters;
  String get selectedFilter => _filters.type;
  int get activeFilterCount => _filters.advancedFilterCount;
  bool get hasAdvancedFilters => _filters.hasAdvancedFilters;
  bool get hasActiveQuery => _query.trim().isNotEmpty;
  bool get hasActiveSearchView =>
      hasActiveQuery || _filters.hasQueryableFilters;
  List<SearchResultModel> get results => _results;
  List<SearchResultModel> get trackResults => _results
      .where((r) => r.type.toLowerCase() == 'track')
      .toList(growable: false);
  List<SearchResultModel> get artistResults => _results
      .where((r) => r.type.toLowerCase() == 'artist')
      .toList(growable: false);
  List<SearchResultModel> get albumResults => _results
      .where((r) => r.type.toLowerCase() == 'album')
      .toList(growable: false);
  List<SearchResultModel> get playlistResults => _results
      .where((r) => r.type.toLowerCase() == 'playlist')
      .toList(growable: false);
  SearchResultModel? get topResult => _results.isEmpty ? null : _results.first;
  List<String> get suggestions => _suggestions;
  List<RecentSearchItem> get recentSearches => _recentSearches;
  SearchExplorePayload get explore => _explore;
  SearchResultCounts get counts => _counts;
  SearchPagination get pagination => _pagination;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get isLoadingRecentSearches => _isLoadingRecentSearches;
  bool get hasMore => _pagination.hasMore;
  bool get hasLoadedExplore => _hasLoadedExplore;
  Failure? get failure => _failure;
  Failure? get recentSearchesFailure => _recentSearchesFailure;

  /// Loads Explore sections and recent searches from the Dart backend.
  Future<void> loadExplore() async {
    _hasLoadedExplore = true;
    try {
      final token = await readAccessToken?.call();
      final payload = await _repository.getExplore(accessToken: token);
      _explore = payload;
      if (payload.recentSearches.isNotEmpty) {
        _recentSearches = payload.recentSearches;
      }
      notifyListeners();
    } catch (e) {
      // Keep default explore archetypes/tags visible even if offline.
      AppLogger.warning('Unable to fetch explore payload: $e');
    }
  }

  /// Debounced query handler invoked as the user types in the search bar.
  void onQueryChanged(String newQuery) {
    _query = newQuery;
    _debounceTimer?.cancel();

    if (newQuery.trim().isEmpty && !_filters.hasQueryableFilters) {
      _clearResultsState();
      return;
    }

    _failure = null;
    notifyListeners();

    _debounceTimer = Timer(debounceDuration, () {
      _executeSearch(newQuery, saveHistory: false);
    });
  }

  /// Executes an immediate search (e.g. keyboard submit or chip tap) and
  /// records the query into recent searches.
  Future<void> submitQuery(String newQuery, {bool saveHistory = true}) async {
    _debounceTimer?.cancel();
    _query = newQuery;
    if (newQuery.trim().isEmpty && !_filters.hasQueryableFilters) {
      clearQuery();
      return;
    }
    await _executeSearch(newQuery, saveHistory: saveHistory);
  }

  /// Backward-compatible alias executing an immediate search.
  Future<void> updateQuery(String newQuery) =>
      submitQuery(newQuery, saveHistory: false);

  void clearQuery() {
    _debounceTimer?.cancel();
    _query = '';
    if (_filters.hasQueryableFilters) {
      _executeSearch('', saveHistory: false);
      return;
    }
    _clearResultsState();
  }

  Future<void> selectFilter(String filter) async {
    if (filter == _filters.type && (_filters.contentTypes.length <= 1)) {
      return;
    }
    _filters = _filters.copyWith(type: filter);
    notifyListeners();
    if (hasActiveSearchView) {
      await _executeSearch(_query, saveHistory: false);
    }
  }

  /// Applies advanced filter and sort options from `SearchFilterScreen` while
  /// preserving the active query text and recent search history.
  Future<void> applyFilters(SearchFilterOptions nextFilters) async {
    _filters = nextFilters;
    notifyListeners();
    if (hasActiveSearchView) {
      await _executeSearch(_query, saveHistory: false);
    } else {
      _clearResultsState();
    }
  }

  void _clearResultsState() {
    _requestSequence++;
    _results = const <SearchResultModel>[];
    _suggestions = const <String>[];
    _counts = const SearchResultCounts();
    _pagination = const SearchPagination();
    _failure = null;
    _isLoading = false;
    _isLoadingMore = false;
    notifyListeners();
  }

  /// Resets advanced filters & sort to defaults while keeping the query text.
  Future<void> resetFilters() => applyFilters(const SearchFilterOptions());

  /// Fetches the authenticated user's persisted search history from
  /// `GET /api/v1/search/recent`.
  Future<void> loadRecentSearches({int limit = 25}) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) {
      _recentSearchesFailure = null;
      _isLoadingRecentSearches = false;
      notifyListeners();
      return;
    }

    _isLoadingRecentSearches = true;
    _recentSearchesFailure = null;
    notifyListeners();

    try {
      _recentSearches = await _repository.getRecentSearches(
        accessToken: token,
        limit: limit,
      );
    } catch (e) {
      _recentSearchesFailure = ErrorHandler.handle(e);
      AppLogger.warning('Unable to fetch recent searches: $e');
    } finally {
      _isLoadingRecentSearches = false;
      notifyListeners();
    }
  }

  /// Removes a single recent search entry with optimistic UI update and
  /// rollback if the backend request fails.
  Future<bool> removeRecentSearch(RecentSearchItem item) async {
    final previous = List<RecentSearchItem>.from(_recentSearches);
    _recentSearches = _recentSearches
        .where((r) => r.id != item.id)
        .toList(growable: false);
    _recentSearchesFailure = null;
    notifyListeners();

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return true;

    try {
      await _repository.deleteRecentSearch(
        searchId: item.id,
        accessToken: token,
      );
      return true;
    } catch (e) {
      _recentSearches = previous;
      _recentSearchesFailure = ErrorHandler.handle(e);
      notifyListeners();
      AppLogger.warning('Could not delete recent search: $e');
      return false;
    }
  }

  /// Clears all persisted recent searches for the authenticated user with
  /// rollback on failure.
  Future<bool> clearAllRecentSearches() async {
    final previous = List<RecentSearchItem>.from(_recentSearches);
    _recentSearches = const <RecentSearchItem>[];
    _recentSearchesFailure = null;
    notifyListeners();

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return true;

    try {
      await _repository.clearRecentSearches(accessToken: token);
      return true;
    } catch (e) {
      _recentSearches = previous;
      _recentSearchesFailure = ErrorHandler.handle(e);
      notifyListeners();
      AppLogger.warning('Could not clear recent searches: $e');
      return false;
    }
  }

  /// Fetches the next page of search results using the active query & filters
  /// without writing to `recent_searches`.
  Future<void> loadNextPage() async {
    if (_isLoading || _isLoadingMore || !_pagination.hasMore) return;
    final trimmed = _query.trim();
    if (trimmed.isEmpty && !_filters.hasQueryableFilters) return;

    final sequence = _requestSequence;
    final nextPage = _pagination.page + 1;
    _isLoadingMore = true;
    notifyListeners();

    try {
      final token = await readAccessToken?.call();
      final response = await _repository.searchCatalog(
        query: trimmed,
        type: _filters.type.toLowerCase(),
        filters: _filters,
        page: nextPage,
        limit: pageSize,
        accessToken: token,
        saveHistory: false,
      );

      if (sequence != _requestSequence) return;

      final existingKeys = _results.map((r) => '${r.type}:${r.id}').toSet();
      final appended = <SearchResultModel>[
        ..._results,
        for (final item in response.results)
          if (existingKeys.add('${item.type}:${item.id}')) item,
      ];
      _results = appended;
      _counts = response.counts;
      _pagination = response.pagination;
    } catch (e) {
      if (sequence != _requestSequence) return;
      _failure = ErrorHandler.handle(e);
    } finally {
      if (sequence == _requestSequence) {
        _isLoadingMore = false;
        notifyListeners();
      }
    }
  }

  Future<void> _executeSearch(
    String rawQuery, {
    required bool saveHistory,
  }) async {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty && !_filters.hasQueryableFilters) return;

    final sequence = ++_requestSequence;
    _isLoading = true;
    _isLoadingMore = false;
    _failure = null;
    notifyListeners();

    try {
      final token = await readAccessToken?.call();
      final response = await _repository.searchCatalog(
        query: trimmed,
        type: _filters.type.toLowerCase(),
        filters: _filters,
        page: 1,
        limit: pageSize,
        accessToken: token,
        saveHistory: saveHistory && trimmed.isNotEmpty,
      );

      // Discard stale out-of-order responses.
      if (sequence != _requestSequence) return;

      _results = response.results;
      _suggestions = response.suggestions;
      _counts = response.counts;
      _pagination = response.pagination;

      if (saveHistory && trimmed.isNotEmpty) {
        _prependLocalRecent(trimmed, serverRecord: response.savedRecentSearch);
      }
    } catch (e) {
      if (sequence != _requestSequence) return;
      _failure = ErrorHandler.handle(e);
    } finally {
      if (sequence == _requestSequence) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  void _prependLocalRecent(
    String trimmedQuery, {
    RecentSearchItem? serverRecord,
  }) {
    final cleaned = (serverRecord?.query ?? trimmedQuery).trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    final lower = cleaned.toLowerCase();
    final entry =
        serverRecord ??
        RecentSearchItem(
          id: 'local_${DateTime.now().microsecondsSinceEpoch}',
          query: cleaned,
          category: _filters.type.toLowerCase(),
          createdAt: DateTime.now().toUtc(),
        );
    final updated = <RecentSearchItem>[
      entry,
      ..._recentSearches.where(
        (r) =>
            r.query.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase() !=
            lower,
      ),
    ].take(25).toList(growable: false);
    _recentSearches = updated;
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }
}
