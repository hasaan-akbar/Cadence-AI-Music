import 'package:flutter/foundation.dart';

import '../models/library_item_model.dart';
import '../repositories/library_repository.dart';

/// State provider for the user's personal music library.
class LibraryProvider extends ChangeNotifier {
  LibraryProvider({LibraryRepository? repository})
    : _repository = repository ?? LibraryRepository();

  final LibraryRepository _repository;

  List<LibraryItemModel> _items = const <LibraryItemModel>[];
  bool _isLoading = false;

  List<LibraryItemModel> get items => _items;
  bool get isLoading => _isLoading;

  Future<void> loadLibrary(String userId) async {
    _isLoading = true;
    notifyListeners();
    try {
      _items = await _repository.getLibraryItems(userId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
