import '../../../shared/enums/music_language.dart';
import '../../music_player/models/track_model.dart';
import '../models/lyrics_generation_models.dart';

/// Lightweight on-device track metadata & audio-characteristic analyzer for
/// one-click intelligent AI lyrics generation.
///
/// Inspects only metadata and optional lightweight signal summaries (never
/// uploads audio binaries or assumes server access to local phone storage).
abstract final class TrackLyricsContextAnalyzer {
  static const Set<String> _placeholderValues = <String>{
    '',
    'unknown',
    'unknown artist',
    'unknown title',
    'unknown track',
    'untitled',
    'untitled track',
    'local device',
    'n/a',
    'null',
  };

  /// Builds an automatic [LyricsGenerationRequestModel] from [track] and any
  /// optional lightweight local audio features (e.g. energy or tempo).
  static LyricsGenerationRequestModel buildRequest(
    TrackModel track, {
    double? energy,
    double? tempoBpm,
    String? moodHint,
    Map<String, Object?>? audioFeatures,
  }) {
    final cleanedTitle = _cleanTitle(track);
    final cleanedArtist = _cleanOptional(track.artistName);
    final cleanedAlbum = _cleanOptional(track.albumTitle);
    final cleanedGenre = _cleanOptional(track.genre);
    final releaseYear = _extractReleaseYear(track.releaseDate);
    final resolvedLanguage = _inferLanguageCode(
      track: track,
      title: cleanedTitle,
      artist: cleanedArtist,
    );
    final resolvedLength = _inferLength(track.durationSeconds);
    final resolvedEnergy = energy?.clamp(0.0, 1.0);
    final resolvedMood = moodHint ?? _inferMoodHint(
      energy: resolvedEnergy,
      tempoBpm: tempoBpm,
      genre: cleanedGenre,
    );

    final context = TrackLyricsContextModel(
      trackId: track.id,
      title: cleanedTitle,
      artist: cleanedArtist,
      album: cleanedAlbum,
      genre: cleanedGenre,
      language: resolvedLanguage,
      durationSeconds: track.durationSeconds > 0
          ? track.durationSeconds.toDouble()
          : null,
      releaseYear: releaseYear,
      sourceType: track.sourceType.code,
      tempoBpm: tempoBpm != null && tempoBpm > 0 ? tempoBpm : null,
      energy: resolvedEnergy,
      moodHint: resolvedMood,
      audioFeatures: audioFeatures,
    );

    return LyricsGenerationRequestModel(
      theme: null,
      genre: cleanedGenre ?? 'Pop',
      mood: resolvedMood ?? 'Emotional',
      songTitle: cleanedTitle,
      length: resolvedLength,
      language: resolvedLanguage,
      trackContext: context,
      autoAnalyze: true,
    );
  }

  static String? _cleanTitle(TrackModel track) {
    var raw = track.title.trim();
    if (raw.isEmpty) return null;
    if (track.isLocal) {
      // Strip common audio file extensions & underscores from local filenames.
      raw = raw
          .replaceFirst(
            RegExp(
              r'\.(mp3|m4a|m4b|aac|wav|flac|ogg|oga|opus|amr|wma|aiff|webm)$',
              caseSensitive: false,
            ),
            '',
          )
          .replaceAll('_', ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }
    return _isPlaceholder(raw) ? null : raw;
  }

  static String? _cleanOptional(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (_isPlaceholder(trimmed)) return null;
    return trimmed;
  }

  static bool _isPlaceholder(String value) {
    return _placeholderValues.contains(value.trim().toLowerCase());
  }

  static int? _extractReleaseYear(String? rawDate) {
    if (rawDate == null || rawDate.trim().length < 4) return null;
    final parsed = int.tryParse(rawDate.trim().substring(0, 4));
    if (parsed != null && parsed >= 1900 && parsed <= 2100) {
      return parsed;
    }
    return null;
  }

  static String _inferLanguageCode({
    required TrackModel track,
    required String? title,
    required String? artist,
  }) {
    final sample = '${title ?? ''} ${artist ?? ''}'.trim();
    if (sample.isNotEmpty) {
      // Detect Devanagari (Hindi)
      if (RegExp(r'[\u0900-\u097F]').hasMatch(sample)) return 'hi';
      // Detect Gurmukhi (Punjabi)
      if (RegExp(r'[\u0A00-\u0A7F]').hasMatch(sample)) return 'pa';
      // Detect Urdu-specific Arabic script characters (ٹ ڈ ڑ ں ہ ے پ چ ژ گ ک ی)
      if (RegExp(r'[\u0679\u0688\u0691\u06BA\u06C1\u06D2\u067E\u0686\u0698\u06AF\u06A9\u06CC]').hasMatch(sample)) {
        return 'ur';
      }
      // Detect general Arabic script
      if (RegExp(r'[\u0600-\u06FF]').hasMatch(sample)) {
        return track.language == MusicLanguage.urdu ? 'ur' : 'ar';
      }
    }

    final code = track.language.code.trim().toLowerCase();
    const supported = <String>{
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
    return supported.contains(code) ? code : 'en';
  }

  static String _inferLength(int durationSeconds) {
    if (durationSeconds <= 0) return 'medium';
    if (durationSeconds < 135) return 'short';
    if (durationSeconds > 255) return 'long';
    return 'medium';
  }

  static String? _inferMoodHint({
    required double? energy,
    required double? tempoBpm,
    required String? genre,
  }) {
    if (energy != null) {
      if (energy >= 0.72) return 'Energetic';
      if (energy >= 0.55) return 'Uplifting';
      if (energy <= 0.28) return 'Melancholic';
      if (energy <= 0.42) return 'Chill';
    }
    if (tempoBpm != null) {
      if (tempoBpm >= 124) return 'Energetic';
      if (tempoBpm <= 82) return 'Reflective';
    }
    if (genre != null) {
      final lower = genre.toLowerCase();
      if (lower.contains('lo-fi') || lower.contains('lofi') || lower.contains('chill')) {
        return 'Chill';
      }
      if (lower.contains('ballad') || lower.contains('acoustic')) {
        return 'Emotional';
      }
      if (lower.contains('electronic') || lower.contains('dance') || lower.contains('edm')) {
        return 'Energetic';
      }
      if (lower.contains('indie') || lower.contains('folk')) {
        return 'Nostalgic';
      }
    }
    return null;
  }
}
