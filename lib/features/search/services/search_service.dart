import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// REST client for Cadence AI Search & Explore endpoints (`/api/v1/search/*`).
class SearchService {
  SearchService({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Queries catalog entities (`GET /api/v1/search`).
  Future<Map<String, dynamic>> searchCatalog({
    required String query,
    String type = 'all',
    List<String> types = const <String>[],
    String sort = 'relevance',
    String? genre,
    int? minBpm,
    int? maxBpm,
    int? tuningHz,
    bool aiOnly = false,
    bool losslessOnly = false,
    bool instrumentalOnly = false,
    List<String> moods = const <String>[],
    String timeline = 'anytime',
    int page = 1,
    int limit = 20,
    String? accessToken,
    bool saveHistory = false,
  }) {
    final params = <String, String>{
      'q': query.trim(),
      'type': type.toLowerCase(),
      if (types.isNotEmpty) 'types': types.join(','),
      if (sort != 'relevance') 'sort': sort.toLowerCase(),
      if (genre != null && genre.trim().isNotEmpty && genre != 'All')
        'genre': genre.trim(),
      if (minBpm != null) 'minBpm': '$minBpm',
      if (maxBpm != null) 'maxBpm': '$maxBpm',
      if (tuningHz != null) 'tuningHz': '$tuningHz',
      if (aiOnly) 'aiOnly': 'true',
      if (losslessOnly) 'losslessOnly': 'true',
      if (instrumentalOnly) 'instrumentalOnly': 'true',
      if (moods.isNotEmpty) 'moods': moods.join(','),
      if (timeline.isNotEmpty && timeline != 'anytime') 'timeline': timeline,
      if (page > 1) 'page': '$page',
      if (limit != 20) 'limit': '$limit',
      if (saveHistory) 'save': 'true',
    };
    final headers = (accessToken != null && accessToken.isNotEmpty)
        ? ApiClient.bearerHeaders(accessToken)
        : null;
    return _apiClient.get(
      ApiEndpoints.search,
      queryParameters: params,
      headers: headers,
    );
  }

  /// Legacy helper delegating to [searchCatalog].
  Future<List<Map<String, dynamic>>> queryCatalog(String query) async {
    final response = await searchCatalog(query: query);
    final data = response['data'];
    if (data is Map<String, dynamic> && data['results'] is List) {
      return (data['results'] as List).whereType<Map<String, dynamic>>().toList(
        growable: false,
      );
    }
    return const <Map<String, dynamic>>[];
  }

  /// Fetches Explore metadata & recent searches (`GET /api/v1/search/explore`).
  Future<Map<String, dynamic>> fetchExplore({String? accessToken}) {
    final headers = (accessToken != null && accessToken.isNotEmpty)
        ? ApiClient.bearerHeaders(accessToken)
        : null;
    return _apiClient.get(ApiEndpoints.searchExplore, headers: headers);
  }

  /// Fetches the authenticated user's recent search history (`GET /api/v1/search/recent`).
  Future<Map<String, dynamic>> fetchRecentSearches({
    required String accessToken,
    int limit = 25,
  }) {
    return _apiClient.get(
      ApiEndpoints.searchRecent,
      queryParameters: <String, String>{if (limit != 25) 'limit': '$limit'},
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Persists a recent search entry (`POST /api/v1/search/recent`).
  Future<Map<String, dynamic>> saveRecentSearch({
    required String query,
    required String accessToken,
    String category = 'all',
  }) {
    return _apiClient.post(
      ApiEndpoints.searchRecent,
      headers: ApiClient.bearerHeaders(accessToken),
      body: <String, dynamic>{'query': query.trim(), 'category': category},
    );
  }

  /// Deletes a single recent search item (`DELETE /api/v1/search/recent/:id`).
  Future<void> deleteRecentSearch({
    required String searchId,
    required String accessToken,
  }) async {
    await _apiClient.delete(
      ApiEndpoints.searchRecentItem(searchId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Clears all recent searches (`DELETE /api/v1/search/recent`).
  Future<void> clearRecentSearches({required String accessToken}) async {
    await _apiClient.delete(
      ApiEndpoints.searchRecent,
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }
}
