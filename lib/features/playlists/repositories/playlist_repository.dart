import '../models/playlist_model.dart';
import '../services/playlist_service.dart';

/// Repository managing playlist CRUD operations.
class PlaylistRepository {
  PlaylistRepository({PlaylistService? service})
    : _service = service ?? PlaylistService();

  final PlaylistService _service;

  Future<PlaylistModel?> getPlaylist(String playlistId) async {
    final data = await _service.fetchPlaylist(playlistId);
    if (data == null) return null;
    return PlaylistModel.fromMap(data);
  }

  Future<void> savePlaylist(PlaylistModel playlist) {
    return _service.savePlaylist(playlist.id, playlist.toMap());
  }
}
