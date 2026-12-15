import '../../../shared/enums/music_language.dart';
import 'lyrics_line_model.dart';

/// Output display script/translation mode (SRS FR-LYR-04, FR-LYR-05).
///
/// Roman transliteration is kept strictly distinct from semantic translation.
enum LyricsOutputMode {
  source('source', 'Original'),
  roman('roman', 'Roman'),
  translation('translation', 'Translated');

  const LyricsOutputMode(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static LyricsOutputMode fromApi(String? value) {
    switch (value?.trim().toLowerCase()) {
      case 'roman':
        return LyricsOutputMode.roman;
      case 'translation':
        return LyricsOutputMode.translation;
      default:
        return LyricsOutputMode.source;
    }
  }
}

/// Complete lyrics payload for a music track (SRS FR-LYR-01..11).
class LyricsModel {
  const LyricsModel({
    required this.trackId,
    this.lyricsId = '',
    this.versionName,
    this.parentVersionId,
    this.timingStatus,
    this.language = MusicLanguage.english,
    this.outputMode = LyricsOutputMode.source,
    this.availableModes = const <LyricsOutputMode>[LyricsOutputMode.source],
    this.isSynchronized = false,
    this.isAiGenerated = false,
    this.sourceLabel = 'Lyrics',
    this.translationLanguage,
    this.narrativeSummary,
    this.hasPersonalVersion = false,
    this.versionNumber = 1,
    this.lines = const <LyricsLineModel>[],
    this.updatedAt,
  });

  final String lyricsId;
  final String trackId;
  final String? versionName;
  final String? parentVersionId;
  final String? timingStatus;
  final MusicLanguage language;
  final LyricsOutputMode outputMode;
  final List<LyricsOutputMode> availableModes;
  final bool isSynchronized;
  final bool isAiGenerated;
  final String sourceLabel;
  final String? translationLanguage;
  final String? narrativeSummary;
  final bool hasPersonalVersion;
  final int versionNumber;
  final List<LyricsLineModel> lines;
  final DateTime? updatedAt;

  bool get hasRomanTransliteration => lines.any((l) => l.hasRoman);
  bool get hasTranslations => lines.any((l) => l.hasTranslation);

  /// True when reliable timing timestamps exist and synchronized playback is
  /// enabled (SRS FR-LYR-10).
  bool get hasReliableTimestamps =>
      isSynchronized &&
      lines.isNotEmpty &&
      lines.any((line) => line.hasTimestamp);

  factory LyricsModel.fromMap(Map<String, dynamic> map) {
    final rawLines = map['lines'] as Iterable? ?? const <dynamic>[];
    final parsedLines = rawLines
        .whereType<Map<String, dynamic>>()
        .map(LyricsLineModel.fromMap)
        .toList(growable: false);

    final rawModes = map['availableModes'] as Iterable?;
    final parsedModes = rawModes != null
        ? rawModes
              .whereType<String>()
              .map(LyricsOutputMode.fromApi)
              .toSet()
              .toList(growable: false)
        : <LyricsOutputMode>[
            LyricsOutputMode.source,
            if (parsedLines.any((l) => l.hasRoman)) LyricsOutputMode.roman,
            if (parsedLines.any((l) => l.hasTranslation))
              LyricsOutputMode.translation,
          ];

    return LyricsModel(
      lyricsId: map['lyricsId'] as String? ?? '',
      trackId: map['trackId'] as String? ?? '',
      versionName: map['versionName'] as String?,
      parentVersionId: map['parentVersionId'] as String?,
      timingStatus: map['timingStatus'] as String?,
      language: MusicLanguage.fromCode(map['language'] as String?),
      outputMode: LyricsOutputMode.fromApi(map['outputMode'] as String?),
      availableModes: parsedModes.isEmpty
          ? const <LyricsOutputMode>[LyricsOutputMode.source]
          : parsedModes,
      isSynchronized: map['isSynchronized'] as bool? ?? false,
      isAiGenerated: map['isAiGenerated'] as bool? ?? false,
      sourceLabel: (map['sourceLabel'] as String?)?.trim().isNotEmpty == true
          ? (map['sourceLabel'] as String).trim()
          : 'Lyrics',
      translationLanguage: map['translationLanguage'] as String?,
      narrativeSummary: map['narrativeSummary'] as String?,
      hasPersonalVersion: map['hasPersonalVersion'] as bool? ?? false,
      versionNumber: (map['versionNumber'] as num?)?.toInt() ?? 1,
      lines: parsedLines,
      updatedAt: map['updatedAt'] is String
          ? DateTime.tryParse(map['updatedAt'] as String)
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'lyricsId': lyricsId,
      'trackId': trackId,
      if (versionName != null) 'versionName': versionName,
      if (parentVersionId != null) 'parentVersionId': parentVersionId,
      if (timingStatus != null) 'timingStatus': timingStatus,
      'language': language.code,
      'outputMode': outputMode.apiValue,
      'availableModes': availableModes
          .map((m) => m.apiValue)
          .toList(growable: false),
      'isSynchronized': isSynchronized,
      'isAiGenerated': isAiGenerated,
      'sourceLabel': sourceLabel,
      if (translationLanguage != null)
        'translationLanguage': translationLanguage,
      if (narrativeSummary != null) 'narrativeSummary': narrativeSummary,
      'hasPersonalVersion': hasPersonalVersion,
      'versionNumber': versionNumber,
      'lines': lines.map((line) => line.toMap()).toList(growable: false),
      if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
    };
  }
}
