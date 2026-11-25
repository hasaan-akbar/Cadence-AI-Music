import 'package:flutter/foundation.dart';

import '../models/search_result_model.dart';
import '../repositories/search_repository.dart';

/// Manages search query input, active filters, and result lists.
class SearchProvider extends ChangeNotifier {
  SearchProvider({SearchRepository? repository})
    : _repository = repository ?? SearchRepository();

  final SearchRepository _repository;

  String _query = '';
  List<SearchResultModel> _results = const <SearchResultModel>[];
  bool _isLoading = false;

  String get query => _query;
  List<SearchResultModel> get results => _results;
  bool get isLoading => _isLoading;

  Future<void> updateQuery(String newQuery) async {
    _query = newQuery;
    _isLoading = true;
    notifyListeners();
    try {
      _results = await _repository.search(newQuery);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
