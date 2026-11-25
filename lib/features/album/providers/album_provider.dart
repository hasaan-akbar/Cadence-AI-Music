import 'package:flutter/foundation.dart';

import '../models/album_model.dart';
import '../repositories/album_repository.dart';

/// Manages state for the album details screen.
class AlbumProvider extends ChangeNotifier {
  AlbumProvider({AlbumRepository? repository})
    : _repository = repository ?? AlbumRepository();

  final AlbumRepository _repository;

  AlbumModel? _album;
  bool _isLoading = false;

  AlbumModel? get album => _album;
  bool get isLoading => _isLoading;

  Future<void> loadAlbum(String albumId) async {
    _isLoading = true;
    notifyListeners();
    try {
      _album = await _repository.getAlbum(albumId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
