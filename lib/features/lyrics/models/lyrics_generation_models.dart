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

/// Creative parameters submitted by the user for multilingual AI lyrics generation.
class LyricsGenerationRequestModel {
  const LyricsGenerationRequestModel({
    required this.theme,
    this.genre = 'Pop',
    this.mood = 'Emotional',
    this.songTitle,
    this.styleDescription,
    this.structure = LyricsGenerationPresets.defaultStructure,
    this.length = 'medium',
    this.creativeInstructions,
    this.language = 'en',
    this.script,
  });

  final String theme;
  final String genre;
  final String mood;
  final String? songTitle;
  final String? styleDescription;
  final List<String> structure;
  final String length;
  final String? creativeInstructions;
  final String language;
  final String? script;

  Map<String, dynamic> toApiPayload() {
    return <String, dynamic>{
      'theme': theme.trim(),
      'genre': genre.trim(),
      'mood': mood.trim(),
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
