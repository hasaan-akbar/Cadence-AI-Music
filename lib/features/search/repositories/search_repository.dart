import '../models/search_result_model.dart';
import '../services/search_service.dart';

/// Repository coordinating catalog search and recent query history.
class SearchRepository {
  SearchRepository({SearchService? service})
    : _service = service ?? SearchService();

  final SearchService _service;

  Future<List<SearchResultModel>> search(String query) async {
    if (query.trim().isEmpty) return const <SearchResultModel>[];
    final raw = await _service.queryCatalog(query);
    return raw.map(SearchResultModel.fromMap).toList();
  }
}
