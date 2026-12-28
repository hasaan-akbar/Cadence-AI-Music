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
      code: 'roman_ur',
      name: 'Roman Urdu',
      nativeName: 'Roman Urdu',
      defaultScript: 'Roman Urdu',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Latn-UR', name: 'Roman Urdu', isRtl: false),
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
      code: 'ps',
      name: 'Pashto',
      nativeName: 'پښتو',
      defaultScript: 'Pashto',
      scripts: <LyricsScriptOption>[
        LyricsScriptOption(code: 'Arab-PS', name: 'Pashto', isRtl: true),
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

/// Single validated lyric line inside a structured Stage 10.3 song section.
class GeneratedLyricsLineModel {
  const GeneratedLyricsLineModel({required this.text});

  final String text;

  factory GeneratedLyricsLineModel.fromMap(Map<String, dynamic> map) {
    return GeneratedLyricsLineModel(
      text: (map['text'] as String? ?? '').trim(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{'text': text};
}

/// Validated structured song section returned by Stage 10.3 generation.
class GeneratedLyricsSectionModel {
  const GeneratedLyricsSectionModel({
    required this.sectionType,
    required this.title,
    required this.lines,
  });

  final String sectionType;
  final String title;
  final List<GeneratedLyricsLineModel> lines;

  bool get isValid => title.trim().isNotEmpty && lines.isNotEmpty;

  factory GeneratedLyricsSectionModel.fromMap(Map<String, dynamic> map) {
    final rawLines = map['lines'];
    final parsedLines = <GeneratedLyricsLineModel>[];
    if (rawLines is List) {
      for (final item in rawLines) {
        if (item is Map<String, dynamic>) {
          final parsed = GeneratedLyricsLineModel.fromMap(item);
          if (parsed.text.isNotEmpty) parsedLines.add(parsed);
        } else if (item is String && item.trim().isNotEmpty) {
          parsedLines.add(GeneratedLyricsLineModel(text: item.trim()));
        }
      }
    }
    return GeneratedLyricsSectionModel(
      sectionType:
          (map['section_type'] ?? map['sectionType'] ?? 'verse')
              .toString()
              .trim()
              .toLowerCase(),
      title: (map['title'] as String? ?? '').trim(),
      lines: List<GeneratedLyricsLineModel>.unmodifiable(parsedLines),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'section_type': sectionType,
    'title': title,
    'lines': lines.map((l) => l.toMap()).toList(growable: false),
  };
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
    this.sourceLanguage,
    this.displayLanguage,
    this.script,
    this.generationType = 'original',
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
  final String? sourceLanguage;
  final String? displayLanguage;
  final String? script;
  final String generationType;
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
      if (sourceLanguage != null && sourceLanguage!.trim().isNotEmpty)
        'sourceLanguage': sourceLanguage!.trim(),
      if (displayLanguage != null && displayLanguage!.trim().isNotEmpty)
        'displayLanguage': displayLanguage!.trim(),
      if (script != null && script!.trim().isNotEmpty) 'script': script!.trim(),
      'generationType': generationType.trim(),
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
    this.sourceLanguage,
    this.displayLanguage,
    this.lyricsType = 'original',
    this.lyricsSource,
    this.fromPersistentStorage = false,
    this.sections = const <GeneratedLyricsSectionModel>[],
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
  final List<GeneratedLyricsSectionModel> sections;
  final String lyricsType;
  final String? lyricsSource;
  final bool fromPersistentStorage;
  final String? sourceLanguage;
  final String? displayLanguage;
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

  bool get hasStructuredSections => sections.isNotEmpty;

  String get effectiveDisplayLanguage =>
      (displayLanguage != null && displayLanguage!.trim().isNotEmpty)
      ? displayLanguage!.trim()
      : languageCode;

  String get effectiveSourceLanguage =>
      (sourceLanguage != null && sourceLanguage!.trim().isNotEmpty)
      ? sourceLanguage!.trim()
      : languageCode;

  bool get hasGeneratedLyrics =>
      status == LyricsGenerationStatus.generated &&
      ((lyrics != null && lyrics!.trim().isNotEmpty) || sections.isNotEmpty);

  /// Converts generated original lyrics into a [LyricsModel] strictly bound to
  /// [trackId] for immediate display in `SynchronizedLyricsScreen` and editing
  /// in `LyricsEditorScreen`.
  LyricsModel? toLyricsModel({required String trackId}) {
    if (!hasGeneratedLyrics) return null;

    final rawLines = <String>[];
    if (sections.isNotEmpty) {
      for (final section in sections) {
        if (!section.isValid) continue;
        rawLines.add('[${section.title}]');
        for (final line in section.lines) {
          if (line.text.trim().isNotEmpty) {
            rawLines.add(line.text.trim());
          }
        }
      }
    } else if (lyrics != null && lyrics!.trim().isNotEmpty) {
      rawLines.addAll(
        lyrics!
            .replaceAll('\r\n', '\n')
            .replaceAll('\r', '\n')
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty),
      );
    }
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
      language: MusicLanguage.fromCode(effectiveDisplayLanguage),
      sourceLanguage: effectiveSourceLanguage,
      displayLanguage: effectiveDisplayLanguage,
      outputMode: LyricsOutputMode.source,
      availableModes: const <LyricsOutputMode>[LyricsOutputMode.source],
      isSynchronized: false,
      isAiGenerated: true,
      sourceLabel: 'Cadence AI Original',
      lyricsSource: lyricsSource ?? 'ai_generated',
      lyricsType: lyricsType,
      fromPersistentStorage: fromPersistentStorage,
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

    final parsedSections = <GeneratedLyricsSectionModel>[];
    final rawSections = map['sections'];
    if (rawSections is List) {
      for (final item in rawSections) {
        if (item is Map<String, dynamic>) {
          final section = GeneratedLyricsSectionModel.fromMap(item);
          if (section.isValid) {
            parsedSections.add(section);
          }
        }
      }
    }

    final rawStructure = map['structure'] is List
        ? (map['structure'] as List)
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(growable: false)
        : parsedSections.map((s) => s.title).toList(growable: false);

    final rawTime = (map['generated_at'] ?? map['generatedAt']) as String?;
    final langCode =
        (map['display_language'] ??
                map['displayLanguage'] ??
                map['language_code'] ??
                map['languageCode'] ??
                'en')
            .toString();
    final srcLang =
        (map['source_language'] ?? map['sourceLanguage']) as String?;
    final dispLang =
        (map['display_language'] ?? map['displayLanguage']) as String?;
    final lyricsType =
        (map['lyrics_type'] ?? map['lyricsType'] ?? 'original').toString();
    final script = (map['script'] as String?) ?? 'Latin';
    final rawDir =
        (map['text_direction'] ?? map['textDirection']) as String?;
    final resolvedDir = (rawDir != null && rawDir.trim().isNotEmpty)
        ? rawDir.trim().toLowerCase()
        : (LyricsGenerationPresets.isRtlCodeOrScript(langCode, script: script)
              ? 'rtl'
              : 'ltr');

    String? resolvedLyrics = map['lyrics'] as String?;
    if ((resolvedLyrics == null || resolvedLyrics.trim().isEmpty) &&
        parsedSections.isNotEmpty) {
      resolvedLyrics = parsedSections
          .map(
            (s) => <String>[
              '[${s.title}]',
              ...s.lines.map((l) => l.text),
            ].join('\n'),
          )
          .join('\n\n');
    }

    return LyricsGenerationResultModel(
      status: LyricsGenerationStatus.fromApi(map['status'] as String?),
      title: map['title'] as String?,
      lyrics: resolvedLyrics,
      sections: List<GeneratedLyricsSectionModel>.unmodifiable(parsedSections),
      lyricsType: lyricsType,
      lyricsSource:
          (map['lyrics_source'] ?? map['lyricsSource']) as String?,
      fromPersistentStorage:
          (map['fromPersistentStorage'] ?? map['cached']) as bool? ?? false,
      sourceLanguage: srcLang?.trim().isNotEmpty == true ? srcLang!.trim() : null,
      displayLanguage:
          dispLang?.trim().isNotEmpty == true ? dispLang!.trim() : langCode,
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
          (parsedSections.isNotEmpty
              ? parsedSections.length
              : rawStructure.length),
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
