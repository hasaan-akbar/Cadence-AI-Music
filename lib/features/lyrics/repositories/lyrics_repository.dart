import '../models/lyrics_model.dart';
import '../models/lyrics_version_model.dart';
import '../services/lyrics_service.dart';

/// Repository providing track lyrics retrieval and personal version management
/// via the Dart backend REST API.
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

  Future<List<LyricsVersionModel>> listPersonalVersions({
    required String trackId,
    required String accessToken,
  }) async {
    final raw = await _service.listPersonalVersions(
      trackId: trackId,
      accessToken: accessToken,
    );
    return raw.map(LyricsVersionModel.fromMap).toList(growable: false);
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

  Future<LyricsModel> updatePersonalVersion({
    required String trackId,
    required String lyricsId,
    required LyricsModel draft,
    required String accessToken,
  }) async {
    final data = await _service.updatePersonalVersion(
      trackId: trackId,
      lyricsId: lyricsId,
      payload: draft.toMap(),
      accessToken: accessToken,
    );
    return LyricsModel.fromMap(data);
  }

  Future<LyricsVersionModel> renamePersonalVersion({
    required String trackId,
    required String lyricsId,
    required String versionName,
    required String accessToken,
  }) async {
    final data = await _service.renamePersonalVersion(
      trackId: trackId,
      lyricsId: lyricsId,
      versionName: versionName,
      accessToken: accessToken,
    );
    return LyricsVersionModel.fromMap(data);
  }

  Future<void> deletePersonalVersion({
    required String trackId,
    required String lyricsId,
    required String accessToken,
  }) {
    return _service.deletePersonalVersion(
      trackId: trackId,
      lyricsId: lyricsId,
      accessToken: accessToken,
    );
  }
}
