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
  }) : _repository = repository ?? SearchRepository();

  final SearchRepository _repository;
  final Future<String?> Function()? readAccessToken;
  final Duration debounceDuration;

  Timer? _debounceTimer;
  int _requestSequence = 0;

  String _query = '';
  SearchFilterOptions _filters = const SearchFilterOptions();
  List<SearchResultModel> _results = const <SearchResultModel>[];
  List<String> _suggestions = const <String>[];
  List<RecentSearchItem> _recentSearches = const <RecentSearchItem>[];
  SearchExplorePayload _explore = const SearchExplorePayload();

  bool _isLoading = false;
  bool _hasLoadedExplore = false;
  Failure? _failure;

  String get query => _query;
  SearchFilterOptions get filters => _filters;
  String get selectedFilter => _filters.type;
  int get activeFilterCount => _filters.advancedFilterCount;
  bool get hasAdvancedFilters => _filters.hasAdvancedFilters;
  bool get hasActiveQuery => _query.trim().isNotEmpty;
  bool get hasActiveSearchView =>
      hasActiveQuery || _filters.hasQueryableFilters;
  List<SearchResultModel> get results => _results;
  List<String> get suggestions => _suggestions;
  List<RecentSearchItem> get recentSearches => _recentSearches;
  SearchExplorePayload get explore => _explore;
  bool get isLoading => _isLoading;
  bool get hasLoadedExplore => _hasLoadedExplore;
  Failure? get failure => _failure;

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
      _requestSequence++;
      _results = const <SearchResultModel>[];
      _suggestions = const <String>[];
      _failure = null;
      _isLoading = false;
      notifyListeners();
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
    _requestSequence++;
    _query = '';
    if (_filters.hasQueryableFilters) {
      _executeSearch('', saveHistory: false);
      return;
    }
    _results = const <SearchResultModel>[];
    _suggestions = const <String>[];
    _failure = null;
    _isLoading = false;
    notifyListeners();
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
      _requestSequence++;
      _results = const <SearchResultModel>[];
      _suggestions = const <String>[];
      _failure = null;
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Resets advanced filters & sort to defaults while keeping the query text.
  Future<void> resetFilters() => applyFilters(const SearchFilterOptions());

  Future<void> removeRecentSearch(RecentSearchItem item) async {
    final previous = List<RecentSearchItem>.from(_recentSearches);
    _recentSearches = _recentSearches
        .where((r) => r.id != item.id)
        .toList(growable: false);
    notifyListeners();

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return;

    try {
      await _repository.deleteRecentSearch(
        searchId: item.id,
        accessToken: token,
      );
    } catch (e) {
      _recentSearches = previous;
      notifyListeners();
      AppLogger.warning('Could not delete recent search: $e');
    }
  }

  Future<void> clearAllRecentSearches() async {
    final previous = List<RecentSearchItem>.from(_recentSearches);
    _recentSearches = const <RecentSearchItem>[];
    notifyListeners();

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return;

    try {
      await _repository.clearRecentSearches(accessToken: token);
    } catch (e) {
      _recentSearches = previous;
      notifyListeners();
      AppLogger.warning('Could not clear recent searches: $e');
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
    _failure = null;
    notifyListeners();

    try {
      final token = await readAccessToken?.call();
      final response = await _repository.searchCatalog(
        query: trimmed,
        type: _filters.type.toLowerCase(),
        filters: _filters,
        accessToken: token,
        saveHistory: saveHistory && trimmed.isNotEmpty,
      );

      // Discard stale out-of-order responses.
      if (sequence != _requestSequence) return;

      _results = response.results;
      _suggestions = response.suggestions;

      if (saveHistory && trimmed.isNotEmpty) {
        _prependLocalRecent(trimmed);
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

  void _prependLocalRecent(String trimmedQuery) {
    final lower = trimmedQuery.toLowerCase();
    final updated = <RecentSearchItem>[
      RecentSearchItem(
        id: 'local_${DateTime.now().microsecondsSinceEpoch}',
        query: trimmedQuery,
        category: _filters.type.toLowerCase(),
        createdAt: DateTime.now().toUtc(),
      ),
      ..._recentSearches.where((r) => r.query.toLowerCase() != lower),
    ].take(8).toList(growable: false);
    _recentSearches = updated;
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }
}
