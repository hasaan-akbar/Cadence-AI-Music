import 'package:flutter/foundation.dart' show immutable;

import '../../../shared/enums/music_language.dart';
import '../../music_player/models/track_model.dart';
import '../models/lyrics_generation_models.dart';

/// Outcome status of automatic song language detection (Stage 10.2).
enum LanguageDetectionStatus { detected, uncertain, userOverride }

/// Immutable resolution keeping [sourceLanguage] and [displayLanguage] strictly
/// separate, along with confidence and uncertainty indicators.
@immutable
class TrackLanguageResolution {
  const TrackLanguageResolution({
    required this.sourceLanguage,
    required this.displayLanguage,
    required this.confidence,
    required this.status,
    required this.needsUserSelection,
    required this.reason,
  });

  /// Detected or known original language of the song (never overwritten by
  /// user display-language overrides).
  final String? sourceLanguage;

  /// Effective language to display/generate lyrics in (`null` when uncertain
  /// and no user override has been chosen).
  final String? displayLanguage;

  /// Confidence in `[0.0, 1.0]`.
  final double confidence;
  final LanguageDetectionStatus status;

  /// True when detection confidence is insufficient and the app must request
  /// an explicit language choice rather than silently defaulting to English.
  final bool needsUserSelection;
  final String reason;

  bool get isUserOverride => status == LanguageDetectionStatus.userOverride;

  /// True when the active [displayLanguage] (or [sourceLanguage]) uses RTL
  /// script (Pashto, Urdu, Arabic). Roman Urdu and English are LTR.
  bool get isDisplayRtl {
    final active = displayLanguage ?? sourceLanguage;
    return MusicLanguage.tryFromCode(active)?.isRtl ?? false;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TrackLanguageResolution &&
            other.sourceLanguage == sourceLanguage &&
            other.displayLanguage == displayLanguage &&
            other.confidence == confidence &&
            other.status == status &&
            other.needsUserSelection == needsUserSelection &&
            other.reason == reason);
  }

  @override
  int get hashCode => Object.hash(
    sourceLanguage,
    displayLanguage,
    confidence,
    status,
    needsUserSelection,
    reason,
  );
}

/// Lightweight on-device track metadata & language-policy analyzer for
/// Stage 10.2 language detection and one-click AI lyrics generation.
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

  static const Set<String> supportedLanguageCodes = <String>{
    'en',
    'ur',
    'roman_ur',
    'hi',
    'pa',
    'ps',
    'ar',
    'es',
    'fr',
    'de',
    'tr',
    'pt',
  };

  /// Deterministic default display-language mapping (Stage 10.2):
  /// - `en` -> `en`
  /// - `hi` -> `roman_ur`
  /// - `pa` -> `roman_ur`
  /// - `ur` -> `roman_ur`
  /// - `ps` -> `ps`
  /// - Other supported languages -> original language code
  /// - `null` or unsupported -> `null` (never silently falls back to English)
  static String? defaultDisplayLanguageFor(String? sourceLanguage) {
    final resolved = MusicLanguage.tryFromCode(sourceLanguage);
    if (resolved == null || !supportedLanguageCodes.contains(resolved.code)) {
      return null;
    }
    switch (resolved.code) {
      case 'en':
        return 'en';
      case 'hi':
      case 'pa':
      case 'ur':
        return 'roman_ur';
      case 'ps':
        return 'ps';
      default:
        return resolved.code;
    }
  }

  /// Detects [TrackLanguageResolution] following Stage 10.2 priority:
  /// 1. Reliable existing source-language metadata.
  /// 2. Existing lyrics language identification (when available).
  /// 3. Reliable language detection from relevant text metadata (`title`,
  ///    `album`, `genre` — never relying on artist name alone).
  /// 4. Uncertain status requesting explicit user selection (never silently
  ///    falling back to English).
  ///
  /// [userDisplayLanguageOverride] takes priority over automatic display
  /// defaults while keeping [sourceLanguage] untouched.
  static TrackLanguageResolution detectLanguage(
    TrackModel track, {
    String? existingLyricsText,
    String? userDisplayLanguageOverride,
    bool metadataLanguageIsExplicit = false,
  }) {
    final validOverride = _validatedSupportedCode(userDisplayLanguageOverride);

    TrackLanguageResolution finalize(
      String? source,
      double confidence,
      String reason,
    ) {
      if (validOverride != null) {
        return TrackLanguageResolution(
          sourceLanguage: source,
          displayLanguage: validOverride,
          confidence: confidence,
          status: LanguageDetectionStatus.userOverride,
          needsUserSelection: false,
          reason: 'User selected display language "$validOverride" ($reason)',
        );
      }
      if (source == null || confidence < 0.70) {
        return TrackLanguageResolution(
          sourceLanguage: source,
          displayLanguage: null,
          confidence: confidence,
          status: LanguageDetectionStatus.uncertain,
          needsUserSelection: true,
          reason: reason,
        );
      }
      return TrackLanguageResolution(
        sourceLanguage: source,
        displayLanguage: defaultDisplayLanguageFor(source),
        confidence: confidence,
        status: LanguageDetectionStatus.detected,
        needsUserSelection: false,
        reason: reason,
      );
    }

    // 1. Reliable existing source-language metadata.
    final metaCode = _validatedSupportedCode(track.language.code);
    if (metaCode != null && (metadataLanguageIsExplicit || metaCode != 'en')) {
      return finalize(
        metaCode,
        0.96,
        'Resolved from track source-language metadata ("$metaCode").',
      );
    }

    // 2. Existing lyrics text identification (when available).
    if (existingLyricsText != null && existingLyricsText.trim().isNotEmpty) {
      final fromLyrics = _detectFromText(existingLyricsText);
      if (fromLyrics.code != null && fromLyrics.confidence >= 0.70) {
        return finalize(
          fromLyrics.code,
          fromLyrics.confidence,
          fromLyrics.reason,
        );
      }
    }

    // 3. Relevant text metadata (genre + title + album — never artist alone).
    final cleanedGenre = _cleanOptional(track.genre);
    if (cleanedGenre != null) {
      final lowerGenre = cleanedGenre.toLowerCase();
      for (final entry in _genreLanguageHints.entries) {
        if (lowerGenre.contains(entry.key)) {
          return finalize(
            entry.value.$1,
            entry.value.$2,
            'Detected from genre metadata ("$cleanedGenre").',
          );
        }
      }
    }

    final cleanedTitle = _cleanTitle(track);
    final cleanedAlbum = _cleanOptional(track.albumTitle);
    final combinedText = <String>[
      if (cleanedTitle != null) cleanedTitle,
      if (cleanedAlbum != null) cleanedAlbum,
    ].join(' ').trim();

    if (combinedText.isNotEmpty) {
      final fromMeta = _detectFromText(combinedText);
      if (fromMeta.code != null && fromMeta.confidence >= 0.70) {
        return finalize(fromMeta.code, fromMeta.confidence, fromMeta.reason);
      }
      if (fromMeta.reason.isNotEmpty) {
        return finalize(fromMeta.code, fromMeta.confidence, fromMeta.reason);
      }
    }

    // 4. Insufficient confidence: request explicit user selection instead of
    // silently defaulting to English.
    return finalize(
      null,
      0.0,
      'Language could not be determined reliably from available metadata; '
      'explicit user language selection is required.',
    );
  }

  /// Builds an automatic [LyricsGenerationRequestModel] from [track] and any
  /// optional lightweight local audio features (e.g. energy or tempo).
  static LyricsGenerationRequestModel buildRequest(
    TrackModel track, {
    double? energy,
    double? tempoBpm,
    String? moodHint,
    Map<String, Object?>? audioFeatures,
    String? existingLyricsText,
    String? userDisplayLanguageOverride,
    bool metadataLanguageIsExplicit = false,
  }) {
    final cleanedTitle = _cleanTitle(track);
    final cleanedArtist = _cleanOptional(track.artistName);
    final cleanedAlbum = _cleanOptional(track.albumTitle);
    final cleanedGenre = _cleanOptional(track.genre);
    final releaseYear = _extractReleaseYear(track.releaseDate);
    final resolution = detectLanguage(
      track,
      existingLyricsText: existingLyricsText,
      userDisplayLanguageOverride: userDisplayLanguageOverride,
      metadataLanguageIsExplicit: metadataLanguageIsExplicit,
    );
    // Preserve existing Stage 3/5 generation language contract until Stage 10.3
    // wires dual source_language + display_language generation payloads, while
    // always honoring explicit user display-language overrides.
    final effectiveLanguage =
        (resolution.isUserOverride ? resolution.displayLanguage : null) ??
        resolution.sourceLanguage ??
        resolution.displayLanguage ??
        'en';
    final resolvedLength = _inferLength(track.durationSeconds);
    final resolvedEnergy = energy?.clamp(0.0, 1.0);
    final resolvedMood =
        moodHint ??
        _inferMoodHint(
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
      language: resolution.sourceLanguage ?? effectiveLanguage,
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
      language: effectiveLanguage,
      sourceLanguage: resolution.sourceLanguage,
      displayLanguage: resolution.displayLanguage,
      generationType: 'original',
      trackContext: context,
      autoAnalyze: true,
    );
  }

  static String? _validatedSupportedCode(String? raw) {
    final resolved = MusicLanguage.tryFromCode(raw);
    if (resolved == null || !supportedLanguageCodes.contains(resolved.code)) {
      return null;
    }
    return resolved.code;
  }

  static ({String? code, double confidence, String reason}) _detectFromText(
    String rawText,
  ) {
    final cleaned = rawText
        .replaceAll(RegExp(r'^\[[^\[\]\n]{1,48}\]\s*$', multiLine: true), '')
        .trim();
    if (cleaned.isEmpty) {
      return (code: null, confidence: 0.0, reason: '');
    }

    // Distinct single-language scripts first.
    if (RegExp(r'[\u0900-\u097F]').hasMatch(cleaned)) {
      return (
        code: 'hi',
        confidence: 0.94,
        reason: 'Detected Devanagari script (Hindi).',
      );
    }
    if (RegExp(r'[\u0A00-\u0A7F]').hasMatch(cleaned)) {
      return (
        code: 'pa',
        confidence: 0.94,
        reason: 'Detected Gurmukhi script (Punjabi).',
      );
    }

    // Perso-Arabic script disambiguation: Pashto -> Urdu -> Arabic.
    if (RegExp(r'[\u0600-\u06FF]').hasMatch(cleaned)) {
      if (RegExp(
        r'[\u067C\u0681\u0685\u0689\u0693\u0696\u069A\u06BC\u06CD\u06D0]',
      ).hasMatch(cleaned)) {
        return (
          code: 'ps',
          confidence: 0.95,
          reason: 'Detected Pashto-specific Unicode characters.',
        );
      }
      if (RegExp(
        r'[\u0679\u0688\u0691\u06BA\u06C1\u06D2\u067E\u0686\u0698\u06AF\u06A9\u06CC]',
      ).hasMatch(cleaned)) {
        return (
          code: 'ur',
          confidence: 0.90,
          reason: 'Detected Urdu-specific Perso-Arabic characters.',
        );
      }
      return (code: 'ar', confidence: 0.84, reason: 'Detected Arabic script.');
    }

    // Latin-script disambiguation: Roman Urdu vs European diacritics vs English.
    final words = RegExp(r"[A-Za-z\u00C0-\u024F\u1E00-\u1EFF']+")
        .allMatches(cleaned)
        .map((m) => m.group(0)!.toLowerCase())
        .toList(growable: false);
    if (words.isEmpty) {
      return (code: null, confidence: 0.0, reason: '');
    }

    final romanHits = words.where(_romanUrduWords.contains).length;
    final englishHits = words.where(_englishCommonWords.contains).length;

    if (romanHits >= 2) {
      return (
        code: 'roman_ur',
        confidence: 0.82,
        reason: 'Detected Roman Urdu lexical markers.',
      );
    }
    if (romanHits == 1 && words.length <= 3 && englishHits == 0) {
      return (
        code: null,
        confidence: 0.55,
        reason:
            'Ambiguous South Asian Romanized text (could be Hindi, Punjabi, or Urdu); '
            'explicit language selection recommended.',
      );
    }

    if (RegExp(r'[ğşışİ]').hasMatch(cleaned)) {
      return (
        code: 'tr',
        confidence: 0.85,
        reason: 'Detected Turkish diacritics.',
      );
    }
    if (RegExp(r'[ñ¿¡]').hasMatch(cleaned)) {
      return (
        code: 'es',
        confidence: 0.85,
        reason: 'Detected Spanish diacritics.',
      );
    }
    if (RegExp(r'[ßäöüÄÖÜ]').hasMatch(cleaned)) {
      return (
        code: 'de',
        confidence: 0.80,
        reason: 'Detected German diacritics.',
      );
    }
    if (RegExp(r'[ãõÃÕ]').hasMatch(cleaned)) {
      return (
        code: 'pt',
        confidence: 0.82,
        reason: 'Detected Portuguese diacritics.',
      );
    }
    if (RegExp(r'[œçêèéàùâîôû]').hasMatch(cleaned.toLowerCase())) {
      return (
        code: 'fr',
        confidence: 0.78,
        reason: 'Detected French diacritics.',
      );
    }

    if (englishHits >= 2 ||
        (englishHits >= 1 && words.length <= 3 && romanHits == 0)) {
      return (
        code: 'en',
        confidence: 0.84,
        reason: 'Detected English lexical markers.',
      );
    }

    return (
      code: null,
      confidence: 0.40,
      reason:
          'Language could not be determined confidently from Latin-script metadata; '
          'explicit user language selection is required.',
    );
  }

  static const Set<String> _romanUrduWords = <String>{
    'dil',
    'ishq',
    'mohabbat',
    'pyar',
    'pyaar',
    'yaad',
    'raat',
    'khamoshi',
    'teri',
    'mera',
    'meri',
    'tum',
    'tumhari',
    'zindagi',
    'duniya',
    'chahat',
    'sapna',
    'khwab',
    'aankhen',
    'saath',
    'waqt',
    'safar',
    'chand',
    'chaand',
    'sitare',
    'tanha',
    'tanhai',
    'junoon',
    'sukoon',
    'kuch',
    'nahi',
    'nahin',
    'hai',
    'hain',
    'mein',
    'hum',
    'tu',
    'tera',
    'jaan',
  };

  static const Set<String> _englishCommonWords = <String>{
    'the',
    'and',
    'with',
    'without',
    'night',
    'midnight',
    'rain',
    'light',
    'lights',
    'love',
    'heart',
    'dream',
    'dreams',
    'sky',
    'stars',
    'starlight',
    'time',
    'away',
    'home',
    'forever',
    'shadow',
    'shadows',
    'echo',
    'echoes',
    'ocean',
    'city',
    'fire',
    'river',
    'shine',
    'moon',
    'broken',
    'falling',
    'waiting',
    'memories',
    'tonight',
    'morning',
    'horizon',
    'silence',
    'late',
    'acoustic',
    'demo',
    'drive',
  };

  static const Map<String, (String, double)> _genreLanguageHints =
      <String, (String, double)>{
        'pashto': ('ps', 0.90),
        'pakhto': ('ps', 0.90),
        'punjabi': ('pa', 0.88),
        'bhangra': ('pa', 0.86),
        'hindi': ('hi', 0.88),
        'bollywood': ('hi', 0.85),
        'urdu': ('ur', 0.88),
        'ghazal': ('ur', 0.82),
        'qawwali': ('ur', 0.84),
        'arabic': ('ar', 0.88),
        'turkish': ('tr', 0.88),
        'spanish': ('es', 0.85),
        'reggaeton': ('es', 0.82),
        'french': ('fr', 0.85),
        'german': ('de', 0.85),
        'portuguese': ('pt', 0.85),
      };

  static String? _cleanTitle(TrackModel track) {
    var raw = track.title.trim();
    if (raw.isEmpty) return null;
    if (track.isLocal) {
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
      if (lower.contains('lo-fi') ||
          lower.contains('lofi') ||
          lower.contains('chill')) {
        return 'Chill';
      }
      if (lower.contains('ballad') || lower.contains('acoustic')) {
        return 'Emotional';
      }
      if (lower.contains('electronic') ||
          lower.contains('dance') ||
          lower.contains('edm')) {
        return 'Energetic';
      }
      if (lower.contains('indie') || lower.contains('folk')) {
        return 'Nostalgic';
      }
    }
    return null;
  }
}
