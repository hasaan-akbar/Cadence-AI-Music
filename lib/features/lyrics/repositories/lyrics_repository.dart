import '../../music_player/models/track_model.dart';
import '../models/lyrics_generation_models.dart';
import '../models/lyrics_identification_result.dart';
import '../models/lyrics_transliteration_models.dart';
import '../models/lyrics_model.dart';
import '../models/lyrics_version_model.dart';
import '../models/user_lyrics_model.dart';
import '../services/lyrics_service.dart';

/// Repository providing track lyrics retrieval and personal version management
/// via the Dart backend REST API.
class LyricsRepository {
  LyricsRepository({LyricsService? service})
    : _service = service ?? LyricsService();

  final LyricsService _service;

  Future<LyricsTransliterationResultModel> transliterateText({
    required LyricsTransliterationRequestModel request,
    required String accessToken,
  }) async {
    final data = await _service.transliterateLyrics(
      payload: request.toApiPayload(),
      accessToken: accessToken,
    );
    return LyricsTransliterationResultModel.fromMap(data);
  }

  Future<LyricsGenerationResultModel> generateOriginalLyrics({
    required LyricsGenerationRequestModel request,
    required String accessToken,
  }) async {
    final data = await _service.generateLyrics(
      payload: request.toApiPayload(),
      accessToken: accessToken,
    );
    return LyricsGenerationResultModel.fromMap(data);
  }

  /// Translates an eligible lyrics variant into a target language via
  /// `POST /api/v1/lyrics/translate` (Stage 10.5).
  Future<LyricsModel> translateLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    final data = await _service.translateLyrics(
      payload: payload,
      accessToken: accessToken,
    );
    return LyricsModel.fromMap(data);
  }

  static const Set<String> _supportedPreferredLanguages = <String>{
    'en',
    'ur',
    'hi',
    'ar',
    'pa',
    'es',
    'fr',
    'de',
    'tr',
    'pt',
  };

  Future<LyricsIdentificationResult> identifyLyricsForTrack({
    required TrackModel track,
    required String accessToken,
  }) async {
    final releaseYear = _extractReleaseYear(track.releaseDate);
    final langCode = track.language.code.trim().toLowerCase();
    final payload = <String, dynamic>{
      'trackId': track.id,
      'song': <String, dynamic>{
        'track_id': track.id,
        'title': track.title,
        'artist': track.artistName,
        if (track.albumTitle != null && track.albumTitle!.trim().isNotEmpty)
          'album': track.albumTitle!.trim(),
        if (track.durationSeconds > 0)
          'duration_seconds': track.durationSeconds.toDouble(),
        'release_year': ?releaseYear,
        if (track.sourceTrackId != null &&
            track.sourceTrackId!.trim().isNotEmpty)
          'source_id': track.sourceTrackId!.trim(),
        'source_provider': track.sourceType.name,
        'language': langCode,
      },
      if (_supportedPreferredLanguages.contains(langCode))
        'preferred_language': langCode,
    };

    final data = await _service.identifyLyrics(
      payload: payload,
      accessToken: accessToken,
    );
    return LyricsIdentificationResult.fromMap(data);
  }

  static int? _extractReleaseYear(String? rawDate) {
    if (rawDate == null || rawDate.trim().length < 4) return null;
    final parsed = int.tryParse(rawDate.trim().substring(0, 4));
    if (parsed != null && parsed >= 1900 && parsed <= 2100) {
      return parsed;
    }
    return null;
  }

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

  /// Fetches a specific persisted Stage 10.4 display-language variant for
  /// [trackId] (`GET /api/v1/lyrics/tracks/<trackId>?displayLanguage=<code>`).
  Future<LyricsModel?> getLyricsVariantForTrack({
    required String trackId,
    required String displayLanguage,
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    final data = await _service.fetchLyrics(
      trackId,
      mode: mode?.apiValue,
      displayLanguage: displayLanguage,
      accessToken: accessToken,
    );
    if (data == null) return null;
    return LyricsModel.fromMap(data);
  }

  Future<List<LyricsModel>> listTrackVariants({
    required String trackId,
    String? accessToken,
  }) async {
    final raw = await _service.listTrackVariants(
      trackId: trackId,
      accessToken: accessToken,
    );
    return raw.map(LyricsModel.fromMap).toList(growable: false);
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

  // ---------------------------------------------------------------------------
  // Stage 6: Personal Lyrics Library & Editor Persistence
  // ---------------------------------------------------------------------------

  Future<UserLyricsModel> createUserLyrics({
    required UserLyricsDraft draft,
    required String accessToken,
  }) async {
    final data = await _service.createUserLyrics(
      payload: draft.toApiPayload(),
      accessToken: accessToken,
    );
    return UserLyricsModel.fromMap(data);
  }

  Future<UserLyricsPageModel> listUserLyrics({
    required String accessToken,
    int page = 1,
    int limit = 20,
    String? search,
    String sort = 'updated_desc',
    bool favoritesOnly = false,
  }) async {
    final data = await _service.listUserLyrics(
      accessToken: accessToken,
      page: page,
      limit: limit,
      search: search,
      sort: sort,
      favoritesOnly: favoritesOnly,
    );
    return UserLyricsPageModel.fromMap(data);
  }

  Future<UserLyricsModel> getUserLyricsById({
    required String lyricsId,
    required String accessToken,
  }) async {
    final data = await _service.getUserLyricsById(
      lyricsId: lyricsId,
      accessToken: accessToken,
    );
    return UserLyricsModel.fromMap(data);
  }

  Future<UserLyricsModel> updateUserLyrics({
    required String lyricsId,
    required UserLyricsDraft draft,
    required String accessToken,
  }) async {
    final data = await _service.updateUserLyrics(
      lyricsId: lyricsId,
      payload: draft.toApiPayload(),
      accessToken: accessToken,
    );
    return UserLyricsModel.fromMap(data);
  }

  Future<void> deleteUserLyrics({
    required String lyricsId,
    required String accessToken,
  }) {
    return _service.deleteUserLyrics(
      lyricsId: lyricsId,
      accessToken: accessToken,
    );
  }

  Future<UserLyricsModel> updateUserLyricsFavorite({
    required String lyricsId,
    required bool isFavorite,
    required String accessToken,
  }) async {
    final data = await _service.updateUserLyricsFavorite(
      lyricsId: lyricsId,
      isFavorite: isFavorite,
      accessToken: accessToken,
    );
    return UserLyricsModel.fromMap(data);
  }
}
