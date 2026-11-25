import 'package:flutter/foundation.dart';

import '../models/artist_model.dart';
import '../repositories/artist_repository.dart';

/// Manages state for the artist profile and discography views.
class ArtistProvider extends ChangeNotifier {
  ArtistProvider({ArtistRepository? repository})
    : _repository = repository ?? ArtistRepository();

  final ArtistRepository _repository;

  ArtistModel? _artist;
  bool _isLoading = false;

  ArtistModel? get artist => _artist;
  bool get isLoading => _isLoading;

  Future<void> loadArtist(String artistId) async {
    _isLoading = true;
    notifyListeners();
    try {
      _artist = await _repository.getArtist(artistId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
