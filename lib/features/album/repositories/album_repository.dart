import '../models/album_model.dart';
import '../services/album_service.dart';

/// Repository providing album details and track lists.
class AlbumRepository {
  AlbumRepository({AlbumService? service})
    : _service = service ?? AlbumService();

  final AlbumService _service;

  Future<AlbumModel?> getAlbum(String albumId) async {
    final data = await _service.fetchAlbum(albumId);
    if (data == null) return null;
    return AlbumModel.fromMap(data);
  }
}
