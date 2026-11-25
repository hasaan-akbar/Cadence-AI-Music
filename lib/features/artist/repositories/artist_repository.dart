import '../models/artist_model.dart';
import '../services/artist_service.dart';

/// Repository managing artist profile data.
class ArtistRepository {
  ArtistRepository({ArtistService? service})
    : _service = service ?? ArtistService();

  final ArtistService _service;

  Future<ArtistModel?> getArtist(String artistId) async {
    final data = await _service.fetchArtist(artistId);
    if (data == null) return null;
    return ArtistModel.fromMap(data);
  }
}
