import '../models/library_item_model.dart';
import '../services/library_service.dart';

/// Repository managing saved tracks, albums, and followed artists.
class LibraryRepository {
  LibraryRepository({LibraryService? service})
    : _service = service ?? LibraryService();

  final LibraryService _service;

  Future<List<LibraryItemModel>> getLibraryItems(String userId) async {
    final raw = await _service.fetchSavedItems(userId);
    return raw.map(LibraryItemModel.fromMap).toList();
  }
}
