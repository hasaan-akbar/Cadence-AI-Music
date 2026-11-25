import '../models/playlist_generation_model.dart';
import '../services/ai_playlist_service.dart';

/// Repository coordinating AI playlist generation requests.
class AiPlaylistRepository {
  AiPlaylistRepository({AiPlaylistService? service})
    : _service = service ?? AiPlaylistService();

  final AiPlaylistService _service;

  Future<PlaylistGenerationModel> generate(
    PlaylistGenerationModel request,
  ) async {
    final response = await _service.generatePlaylist(request.toMap());
    return PlaylistGenerationModel.fromMap(response);
  }
}
