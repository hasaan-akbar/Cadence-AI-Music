import '../../../shared/enums/music_language.dart';
import 'lyrics_line_model.dart';
import 'lyrics_model.dart';

/// Outcome status returned by `POST /api/v1/lyrics/generate` (Stages 3 & 4).
enum LyricsGenerationStatus {
  generated('generated'),
  policyRejected('policy_rejected'),
  providerUnavailable('provider_unavailable'),
  providerRateLimited('provider_rate_limited'),
  providerError('provider_error'),
  generationFailed('generation_failed');

  const LyricsGenerationStatus(this.apiValue);

  final String apiValue;

  static LyricsGenerationStatus fromApi(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'generated':
        return LyricsGenerationStatus.generated;
      case 'policy_rejected':
        return LyricsGenerationStatus.policyRejected;
      case 'provider_unavailable':
        return LyricsGenerationStatus.providerUnavailable;
      case 'provider_rate_limited':
        return LyricsGenerationStatus.providerRateLimited;
      case 'provider_error':
        return LyricsGenerationStatus.providerError;
      default:
        return LyricsGenerationStatus.generationFailed;
    }
  }
}

/// Writing script option matching the authoritative Python language registry.
class LyricsScriptOption {
  const LyricsScriptOption({
    required this.code,
    required this.name,
    required this.isRtl,
  });

  final String code;
  final String name;
  final bool isRtl;
}

/// Language option matching the authoritative Python Stage 4 language registry.
class LyricsLanguageOption {
  const LyricsLanguageOption({
    required this.code,
    required this.name,
    required this.nativeName,
    required this.scripts,
    required this.defaultScript,
  });

  final String code;
  final String name;
  final String nativeName;
  final List<LyricsScriptOption> scripts;
  final String defaultScript;

  bool get hasMultipleScripts => scripts.length > 1;

  String get displayLabel =>
      nativeName == name ? name : '$name • $nativeName';

  bool isRtlForScript(String? scriptName) {
    final target = (scriptName == null || scriptName.trim().isEmpty)
        ? defaultScript
        : scriptName.trim();
    for (final script in scripts) {
      if (script.name.toLowerCase() == target.toLowerCase()) {
        return script.isRtl;
      }
    }
    return scripts.first.isRtl;
  }
}

/// Supported language, script, genre, mood, structure, and length presets.
abstract final class LyricsGenerationPresets {
  static const List<LyricsLanguageOption> languages = <LyricsLanguageOption>[
    LyricsLanguageOption(
      code: 'en',
      name: 'English',
      nativeName: 'English',
      defaultScript: 'Latin',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Latn', name: 'Latin', isRtl: false),
      ],
    ),
    LyricsLanguageOption(
      code: 'ur',
      name: 'Urdu',
      nativeName: 'اردو',
      defaultScript: 'Urdu',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Arab-UR', name: 'Urdu', isRtl: true),
      ],
    ),
    LyricsLanguageOption(
      code: 'hi',
      name: 'Hindi',
      nativeName: 'हिन्दी',
      defaultScript: 'Devanagari',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Deva', name: 'Devanagari', isRtl: false),
      ],
    ),
    LyricsLanguageOption(
      code: 'ar',
      name: 'Arabic',
      nativeName: 'العربية',
      defaultScript: 'Arabic',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Arab', name: 'Arabic', isRtl: true),
      ],
    ),
    LyricsLanguageOption(
      code: 'pa',
      name: 'Punjabi',
      nativeName: 'ਪੰਜਾਬੀ / پنجابی',
      defaultScript: 'Gurmukhi',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Guru', name: 'Gurmukhi', isRtl: false),
        LyricsScriptOption(code: 'Arab-PA', name: 'Shahmukhi', isRtl: true),
      ],
    ),
    LyricsLanguageOption(
      code: 'es',
      name: 'Spanish',
      nativeName: 'Español',
      defaultScript: 'Latin',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Latn', name: 'Latin', isRtl: false),
      ],
    ),
    LyricsLanguageOption(
      code: 'fr',
      name: 'French',
      nativeName: 'Français',
      defaultScript: 'Latin',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Latn', name: 'Latin', isRtl: false),
      ],
    ),
    LyricsLanguageOption(
      code: 'de',
      name: 'German',
      nativeName: 'Deutsch',
      defaultScript: 'Latin',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Latn', name: 'Latin', isRtl: false),
      ],
    ),
    LyricsLanguageOption(
      code: 'tr',
      name: 'Turkish',
      nativeName: 'Türkçe',
      defaultScript: 'Latin',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Latn', name: 'Latin', isRtl: false),
      ],
    ),
    LyricsLanguageOption(
      code: 'pt',
      name: 'Portuguese',
      nativeName: 'Português',
      defaultScript: 'Latin',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Latn', name: 'Latin', isRtl: false),
      ],
    ),
  ];

  static LyricsLanguageOption findLanguage(String? codeOrName) {
    final needle = codeOrName?.trim().toLowerCase() ?? 'en';
    for (final lang in languages) {
      if (lang.code == needle || lang.name.toLowerCase() == needle) {
        return lang;
      }
    }
    return languages.first;
  }

  static bool isRtlCodeOrScript(String? codeOrName, {String? script}) {
    final lang = findLanguage(codeOrName);
    return lang.isRtlForScript(script);
  }

  static const List<String> genres = <String>[
    'Pop',
    'Rock',
    'Hip-Hop',
    'R&B',
    'Indie',
    'Folk',
    'Acoustic',
    'Electronic',
    'Jazz',
    'Soul',
    'Ballad',
    'Lo-Fi',
  ];

  static const List<String> moods = <String>[
    'Emotional',
    'Nostalgic',
    'Uplifting',
    'Melancholic',
    'Energetic',
    'Romantic',
    'Dreamy',
    'Reflective',
    'Hopeful',
    'Chill',
  ];

  static const List<String> lengths = <String>['short', 'medium', 'long'];

  static const List<String> defaultStructure = <String>[
    'Verse 1',
    'Pre-Chorus',
    'Chorus',
    'Verse 2',
    'Bridge',
    'Final Chorus',
  ];

  static const List<String> selectableSections = <String>[
    'Intro',
    'Verse 1',
    'Pre-Chorus',
    'Chorus',
    'Verse 2',
    'Bridge',
    'Hook',
    'Final Chorus',
    'Outro',
  ];
}

/// High-level track metadata & lightweight audio characteristics sent for
/// one-click automatic AI lyrics generation without uploading audio files.
class TrackLyricsContextModel {
  const TrackLyricsContextModel({
    this.trackId,
    this.title,
    this.artist,
    this.album,
    this.genre,
    this.language,
    this.durationSeconds,
    this.releaseYear,
    this.sourceType,
    this.tempoBpm,
    this.energy,
    this.moodHint,
    this.audioFeatures,
  });

  final String? trackId;
  final String? title;
  final String? artist;
  final String? album;
  final String? genre;
  final String? language;
  final double? durationSeconds;
  final int? releaseYear;
  final String? sourceType;
  final double? tempoBpm;
  final double? energy;
  final String? moodHint;
  final Map<String, Object?>? audioFeatures;

  Map<String, dynamic> toApiPayload() {
    return <String, dynamic>{
      if (trackId != null && trackId!.trim().isNotEmpty)
        'trackId': trackId!.trim(),
      if (title != null && title!.trim().isNotEmpty) 'title': title!.trim(),
      if (artist != null && artist!.trim().isNotEmpty) 'artist': artist!.trim(),
      if (album != null && album!.trim().isNotEmpty) 'album': album!.trim(),
      if (genre != null && genre!.trim().isNotEmpty) 'genre': genre!.trim(),
      if (language != null && language!.trim().isNotEmpty)
        'language': language!.trim(),
      if (durationSeconds != null && durationSeconds! > 0)
        'durationSeconds': durationSeconds,
      if (releaseYear != null) 'releaseYear': releaseYear,
      if (sourceType != null && sourceType!.trim().isNotEmpty)
        'sourceType': sourceType!.trim(),
      if (tempoBpm != null && tempoBpm! > 0) 'tempoBpm': tempoBpm,
      if (energy != null) 'energy': energy!.clamp(0.0, 1.0),
      if (moodHint != null && moodHint!.trim().isNotEmpty)
        'moodHint': moodHint!.trim(),
      if (audioFeatures != null && audioFeatures!.isNotEmpty)
        'audioFeatures': audioFeatures,
    };
  }
}

/// Creative parameters or automatic track context submitted for AI lyrics generation.
class LyricsGenerationRequestModel {
  const LyricsGenerationRequestModel({
    this.theme,
    this.genre = 'Pop',
    this.mood = 'Emotional',
    this.songTitle,
    this.styleDescription,
    this.structure = LyricsGenerationPresets.defaultStructure,
    this.length = 'medium',
    this.creativeInstructions,
    this.language = 'en',
    this.script,
    this.trackContext,
    this.autoAnalyze = false,
  });

  final String? theme;
  final String genre;
  final String mood;
  final String? songTitle;
  final String? styleDescription;
  final List<String> structure;
  final String length;
  final String? creativeInstructions;
  final String language;
  final String? script;
  final TrackLyricsContextModel? trackContext;
  final bool autoAnalyze;

  bool get isAutoAnalyze => autoAnalyze || trackContext != null;

  Map<String, dynamic> toApiPayload() {
    return <String, dynamic>{
      if (theme != null && theme!.trim().isNotEmpty) 'theme': theme!.trim(),
      if (!isAutoAnalyze || genre.trim().isNotEmpty) 'genre': genre.trim(),
      if (!isAutoAnalyze || mood.trim().isNotEmpty) 'mood': mood.trim(),
      if (songTitle != null && songTitle!.trim().isNotEmpty)
        'songTitle': songTitle!.trim(),
      if (styleDescription != null && styleDescription!.trim().isNotEmpty)
        'styleDescription': styleDescription!.trim(),
      'structure': structure,
      'length': length.trim().toLowerCase(),
      if (creativeInstructions != null &&
          creativeInstructions!.trim().isNotEmpty)
        'creativeInstructions': creativeInstructions!.trim(),
      'language': language.trim(),
      if (script != null && script!.trim().isNotEmpty) 'script': script!.trim(),
      if (trackContext != null) 'trackContext': trackContext!.toApiPayload(),
      if (isAutoAnalyze) 'autoAnalyze': true,
    };
  }
}

/// Structured multilingual AI lyrics generation result stored in session state.
class LyricsGenerationResultModel {
  const LyricsGenerationResultModel({
    required this.status,
    required this.genre,
    required this.mood,
    required this.language,
    this.languageCode = 'en',
    this.nativeLanguageName,
    this.script = 'Latin',
    this.textDirection = 'ltr',
    this.title,
    this.lyrics,
    this.structure = const <String>[],
    this.provider = '',
    this.model,
    this.generatedAt,
    this.wordCount = 0,
    this.sectionCount = 0,
    this.policyNote,
    this.languageValidationWarning,
    this.message,
  });

  final LyricsGenerationStatus status;
  final String? title;
  final String? lyrics;
  final String genre;
  final String mood;
  final String languageCode;
  final String language;
  final String? nativeLanguageName;
  final String script;
  final String textDirection;
  final List<String> structure;
  final String provider;
  final String? model;
  final DateTime? generatedAt;
  final int wordCount;
  final int sectionCount;
  final String? policyNote;
  final String? languageValidationWarning;
  final String? message;

  bool get isRtl => textDirection.trim().toLowerCase() == 'rtl';

  bool get hasGeneratedLyrics =>
      status == LyricsGenerationStatus.generated &&
      lyrics != null &&
      lyrics!.trim().isNotEmpty;

  /// Converts generated original lyrics into a [LyricsModel] strictly bound to
  /// [trackId] for immediate display in `SynchronizedLyricsScreen` and editing
  /// in `LyricsEditorScreen`.
  LyricsModel? toLyricsModel({required String trackId}) {
    if (!hasGeneratedLyrics) return null;
    final rawLines = lyrics!
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    if (rawLines.isEmpty) return null;

    final parsedLines = rawLines
        .map(
          (text) => LyricsLineModel(
            startTimeMs: 0,
            endTimeMs: 0,
            text: text,
          ),
        )
        .toList(growable: false);

    final summaryParts = <String>[
      'Original $genre • $mood lyrics generated automatically',
      if (title != null && title!.trim().isNotEmpty) '("${title!.trim()}")',
      '— tap Edit to customize or save a personal version.',
    ];

    return LyricsModel(
      lyricsId: 'ai_gen_${trackId}_${(generatedAt ?? DateTime.now().toUtc()).millisecondsSinceEpoch}',
      trackId: trackId,
      language: MusicLanguage.fromCode(languageCode),
      outputMode: LyricsOutputMode.source,
      availableModes: const <LyricsOutputMode>[LyricsOutputMode.source],
      isSynchronized: false,
      isAiGenerated: true,
      sourceLabel: 'Cadence AI Original',
      narrativeSummary: summaryParts.join(' '),
      hasPersonalVersion: false,
      versionNumber: 1,
      lines: parsedLines,
      updatedAt: generatedAt ?? DateTime.now().toUtc(),
    );
  }

  factory LyricsGenerationResultModel.fromMap(Map<String, dynamic> map) {
    final metadata = map['metadata'] is Map<String, dynamic>
        ? map['metadata'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawStructure = map['structure'] is List
        ? (map['structure'] as List)
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(growable: false)
        : const <String>[];
    final rawTime = (map['generated_at'] ?? map['generatedAt']) as String?;
    final langCode =
        (map['language_code'] ?? map['languageCode'] ?? 'en').toString();
    final script = (map['script'] as String?) ?? 'Latin';
    final rawDir =
        (map['text_direction'] ?? map['textDirection']) as String?;
    final resolvedDir = (rawDir != null && rawDir.trim().isNotEmpty)
        ? rawDir.trim().toLowerCase()
        : (LyricsGenerationPresets.isRtlCodeOrScript(langCode, script: script)
              ? 'rtl'
              : 'ltr');

    return LyricsGenerationResultModel(
      status: LyricsGenerationStatus.fromApi(map['status'] as String?),
      title: map['title'] as String?,
      lyrics: map['lyrics'] as String?,
      genre: (map['genre'] as String?) ?? 'Pop',
      mood: (map['mood'] as String?) ?? 'Emotional',
      languageCode: langCode,
      language: (map['language'] as String?) ?? 'English',
      nativeLanguageName:
          (map['native_language_name'] ?? map['nativeLanguageName']) as String?,
      script: script,
      textDirection: resolvedDir,
      structure: rawStructure,
      provider: (map['provider'] as String?) ?? '',
      model: map['model'] as String?,
      generatedAt: rawTime != null ? DateTime.tryParse(rawTime) : null,
      wordCount:
          ((metadata['word_count'] ?? metadata['wordCount']) as num?)
              ?.toInt() ??
          0,
      sectionCount:
          ((metadata['section_count'] ?? metadata['sectionCount']) as num?)
              ?.toInt() ??
          rawStructure.length,
      policyNote:
          (metadata['policy_note'] ?? metadata['policyNote']) as String?,
      languageValidationWarning:
          (metadata['language_validation_warning'] ??
                  metadata['languageValidationWarning'])
              as String?,
      message: map['message'] as String?,
    );
  }
}
