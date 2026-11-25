import 'package:flutter/foundation.dart';

import '../models/playlist_generation_model.dart';
import '../repositories/ai_playlist_repository.dart';

/// Manages state for the AI playlist generator workflow.
class AiPlaylistProvider extends ChangeNotifier {
  AiPlaylistProvider({AiPlaylistRepository? repository})
    : _repository = repository ?? AiPlaylistRepository();

  final AiPlaylistRepository _repository;

  PlaylistGenerationModel? _result;
  bool _isGenerating = false;

  PlaylistGenerationModel? get result => _result;
  bool get isGenerating => _isGenerating;

  Future<void> generatePlaylist(PlaylistGenerationModel request) async {
    _isGenerating = true;
    notifyListeners();
    try {
      _result = await _repository.generate(request);
    } finally {
      _isGenerating = false;
      notifyListeners();
    }
  }
}
