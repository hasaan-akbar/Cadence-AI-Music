import '../models/playlist_generation_model.dart';
import '../services/ai_playlist_service.dart';

/// Repository coordinating AI playlist proposal generation with the Dart backend.
class AiPlaylistRepository {
  AiPlaylistRepository({AiPlaylistService? service})
    : _service = service ?? AiPlaylistService();

  final AiPlaylistService _service;

  Future<PlaylistGenerationModel> generate(
    PlaylistGenerationModel request, {
    String? accessToken,
  }) async {
    final response = await _service.generatePlaylist(
      request.toMap(),
      accessToken: accessToken,
    );
    return PlaylistGenerationModel.fromMap(_unwrapData(response));
  }

  Map<String, dynamic> _unwrapData(Map<String, dynamic> envelope) {
    final data = envelope['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return envelope;
  }
}
