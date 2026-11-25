import 'package:flutter/foundation.dart';

import '../models/lyrics_model.dart';
import '../repositories/lyrics_repository.dart';

/// Manages lyrics loading and active line synchronization state.
class LyricsProvider extends ChangeNotifier {
  LyricsProvider({LyricsRepository? repository})
    : _repository = repository ?? LyricsRepository();

  final LyricsRepository _repository;

  LyricsModel? _lyrics;
  int _activeLineIndex = -1;
  bool _isLoading = false;

  LyricsModel? get lyrics => _lyrics;
  int get activeLineIndex => _activeLineIndex;
  bool get isLoading => _isLoading;

  Future<void> loadLyrics(String trackId) async {
    _isLoading = true;
    notifyListeners();
    try {
      _lyrics = await _repository.getLyricsForTrack(trackId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void updateActiveLine(int index) {
    if (_activeLineIndex != index) {
      _activeLineIndex = index;
      notifyListeners();
    }
  }
}
