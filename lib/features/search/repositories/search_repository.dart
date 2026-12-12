import '../models/search_result_model.dart';
import '../services/search_service.dart';

/// Repository coordinating catalog search, explore sections, and recent search
/// persistence.
class SearchRepository {
  SearchRepository({SearchService? service})
    : _service = service ?? SearchService();

  final SearchService _service;

  Future<SearchQueryResponse> searchCatalog({
    required String query,
    String type = 'all',
    SearchFilterOptions filters = const SearchFilterOptions(),
    int page = 1,
    int limit = 20,
    String? accessToken,
    bool saveHistory = false,
  }) async {
    final effectiveType = filters.contentTypes.length == 1
        ? filters.type.toLowerCase()
        : type.toLowerCase();
    if (query.trim().isEmpty && !filters.hasQueryableFilters) {
      return SearchQueryResponse(query: '', type: effectiveType);
    }
    final raw = await _service.searchCatalog(
      query: query,
      type: effectiveType,
      types: filters.apiTypes,
      sort: filters.sort,
      genre: filters.hasGenreFilter ? filters.genre!.trim() : null,
      minBpm: filters.hasBpmFilter ? filters.minBpm : null,
      maxBpm: filters.hasBpmFilter ? filters.maxBpm : null,
      tuningHz: filters.tuningHz,
      aiOnly: filters.aiOnly,
      losslessOnly: filters.losslessOnly,
      instrumentalOnly: filters.instrumentalOnly,
      moods: filters.moods.toList(growable: false),
      timeline: filters.timeline,
      page: page,
      limit: limit,
      accessToken: accessToken,
      saveHistory: saveHistory,
    );
    return SearchQueryResponse.fromResponse(raw);
  }

  Future<List<SearchResultModel>> search(
    String query, {
    String type = 'all',
    String? accessToken,
  }) async {
    final response = await searchCatalog(
      query: query,
      type: type,
      accessToken: accessToken,
    );
    return response.results;
  }

  Future<SearchExplorePayload> getExplore({String? accessToken}) async {
    final raw = await _service.fetchExplore(accessToken: accessToken);
    return SearchExplorePayload.fromResponse(raw);
  }

  Future<List<RecentSearchItem>> getRecentSearches({
    required String accessToken,
    int limit = 25,
  }) async {
    final raw = await _service.fetchRecentSearches(
      accessToken: accessToken,
      limit: limit,
    );
    final data = raw['data'] is Map<String, dynamic>
        ? raw['data'] as Map<String, dynamic>
        : raw;
    final rawList = data['recentSearches'] as Iterable? ?? const <dynamic>[];
    return rawList
        .whereType<Map<String, dynamic>>()
        .map(RecentSearchItem.fromMap)
        .toList(growable: false);
  }

  Future<RecentSearchItem?> saveRecentSearch({
    required String query,
    required String accessToken,
    String category = 'all',
  }) async {
    final raw = await _service.saveRecentSearch(
      query: query,
      accessToken: accessToken,
      category: category,
    );
    final data = raw['data'];
    if (data is Map<String, dynamic>) {
      return RecentSearchItem.fromMap(data);
    }
    return null;
  }

  Future<void> deleteRecentSearch({
    required String searchId,
    required String accessToken,
  }) {
    return _service.deleteRecentSearch(
      searchId: searchId,
      accessToken: accessToken,
    );
  }

  Future<void> clearRecentSearches({required String accessToken}) {
    return _service.clearRecentSearches(accessToken: accessToken);
  }
}
