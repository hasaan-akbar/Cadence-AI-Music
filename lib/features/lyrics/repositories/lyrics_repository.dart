import '../models/lyrics_model.dart';
import '../services/lyrics_service.dart';

/// Repository providing track lyrics retrieval and personal version saving via
/// the Dart backend REST API.
class LyricsRepository {
  LyricsRepository({LyricsService? service})
    : _service = service ?? LyricsService();

  final LyricsService _service;

  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    final data = await _service.fetchLyrics(
      trackId,
      mode: mode?.apiValue,
      accessToken: accessToken,
    );
    if (data == null) return null;
    return LyricsModel.fromMap(data);
  }

  Future<LyricsModel> savePersonalVersion({
    required String trackId,
    required LyricsModel draft,
    required String accessToken,
  }) async {
    final data = await _service.savePersonalVersion(
      trackId: trackId,
      payload: draft.toMap(),
      accessToken: accessToken,
    );
    return LyricsModel.fromMap(data);
  }
}
