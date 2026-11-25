import 'package:flutter/foundation.dart';

import '../models/playlist_model.dart';
import '../repositories/playlist_repository.dart';

/// Manages user playlists and active playlist details.
class PlaylistProvider extends ChangeNotifier {
  PlaylistProvider({PlaylistRepository? repository})
    : _repository = repository ?? PlaylistRepository();

  final PlaylistRepository _repository;

  final List<PlaylistModel> _playlists = <PlaylistModel>[];
  PlaylistModel? _selectedPlaylist;
  bool _isLoading = false;

  List<PlaylistModel> get playlists => List.unmodifiable(_playlists);
  PlaylistModel? get selectedPlaylist => _selectedPlaylist;
  bool get isLoading => _isLoading;

  Future<void> loadPlaylist(String playlistId) async {
    _isLoading = true;
    notifyListeners();
    try {
      _selectedPlaylist = await _repository.getPlaylist(playlistId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
