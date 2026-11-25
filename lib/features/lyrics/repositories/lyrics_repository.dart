import '../models/lyrics_model.dart';
import '../services/lyrics_service.dart';

/// Repository providing track lyrics to providers.
class LyricsRepository {
  LyricsRepository({LyricsService? service})
    : _service = service ?? LyricsService();

  final LyricsService _service;

  Future<LyricsModel?> getLyricsForTrack(String trackId) async {
    final data = await _service.fetchLyrics(trackId);
    if (data == null) return null;
    return LyricsModel.fromMap(data);
  }
}
