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
    this.timestampProvenance,
    this.language = MusicLanguage.english,
    this.sourceLanguage,
    this.displayLanguage,
    this.outputMode = LyricsOutputMode.source,
    this.availableModes = const <LyricsOutputMode>[LyricsOutputMode.source],
    this.isSynchronized = false,
    this.isAiGenerated = false,
    this.sourceLabel = 'Lyrics',
    this.lyricsSource,
    this.lyricsType,
    this.fromPersistentStorage = false,
    this.isTranslation = false,
    this.translationOf,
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
  final String? timestampProvenance;
  final MusicLanguage language;
  final String? sourceLanguage;
  final String? displayLanguage;
  final LyricsOutputMode outputMode;
  final List<LyricsOutputMode> availableModes;
  final bool isSynchronized;
  final bool isAiGenerated;
  final String sourceLabel;
  final String? lyricsSource;
  final String? lyricsType;
  final bool fromPersistentStorage;
  final bool isTranslation;
  final String? translationOf;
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

  /// True when timestamps were estimated from original lyrics (Stage 10.6)
  /// rather than verified directly against audio.
  bool get hasEstimatedTimestamps =>
      timestampProvenance == 'estimated_from_original' ||
      timingStatus == 'estimated_from_original' ||
      lines.any((line) => line.isEstimatedTimestamp);

  factory LyricsModel.fromMap(Map<String, dynamic> map) {
    final rawLines = map['lines'] as Iterable? ?? const <dynamic>[];
    var parsedLines = rawLines
        .whereType<Map<String, dynamic>>()
        .map(LyricsLineModel.fromMap)
        .toList(growable: false);

    if (parsedLines.isEmpty && map['sections'] is Iterable) {
      final derived = <LyricsLineModel>[];
      for (final rawSection in (map['sections'] as Iterable)) {
        if (rawSection is! Map<String, dynamic>) continue;
        final title = (rawSection['title'] as String?)?.trim() ?? '';
        if (title.isNotEmpty) {
          derived.add(
            LyricsLineModel(
              startTimeMs: 0,
              endTimeMs: 0,
              text: '[$title]',
            ),
          );
        }
        final sectionLines = rawSection['lines'] as Iterable? ?? const <dynamic>[];
        for (final rawLine in sectionLines) {
          if (rawLine is Map<String, dynamic>) {
            final text = (rawLine['text'] as String?)?.trim() ?? '';
            if (text.isNotEmpty) {
              derived.add(
                LyricsLineModel(
                  startTimeMs:
                      ((rawLine['startTimeMs'] ?? rawLine['start_time_ms'])
                              as num?)
                          ?.toInt() ??
                      0,
                  endTimeMs:
                      ((rawLine['endTimeMs'] ?? rawLine['end_time_ms']) as num?)
                          ?.toInt() ??
                      0,
                  text: text,
                  timestampSource:
                      (rawLine['timestampSource'] ??
                              rawLine['timestamp_source'])
                          as String?,
                ),
              );
            }
          } else if (rawLine is String && rawLine.trim().isNotEmpty) {
            derived.add(
              LyricsLineModel(
                startTimeMs: 0,
                endTimeMs: 0,
                text: rawLine.trim(),
              ),
            );
          }
        }
      }
      parsedLines = List<LyricsLineModel>.unmodifiable(derived);
    }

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

    final isTranslation =
        (map['isTranslation'] ?? map['is_translation']) as bool? ?? false;
    final resolvedDisplayLang =
        (map['displayLanguage'] ?? map['display_language'] ?? map['language'])
            as String?;

    return LyricsModel(
      lyricsId: map['lyricsId'] as String? ?? '',
      trackId: map['trackId'] as String? ?? '',
      versionName: map['versionName'] as String?,
      parentVersionId: map['parentVersionId'] as String?,
      timingStatus: (map['timingStatus'] ?? map['timing_status']) as String?,
      timestampProvenance:
          (map['timestampProvenance'] ?? map['timestamp_provenance']) as String?,
      language: MusicLanguage.fromCode(resolvedDisplayLang),
      sourceLanguage:
          (map['sourceLanguage'] ?? map['source_language']) as String?,
      displayLanguage:
          (map['displayLanguage'] ?? map['display_language']) as String?,
      outputMode: LyricsOutputMode.fromApi(map['outputMode'] as String?),
      availableModes: parsedModes.isEmpty
          ? const <LyricsOutputMode>[LyricsOutputMode.source]
          : parsedModes,
      isSynchronized:
          (map['isSynchronized'] ?? map['is_synchronized']) as bool? ?? false,
      isAiGenerated: map['isAiGenerated'] as bool? ?? false,
      sourceLabel: (map['sourceLabel'] as String?)?.trim().isNotEmpty == true
          ? (map['sourceLabel'] as String).trim()
          : (isTranslation ? 'AI Translation' : 'Lyrics'),
      lyricsSource: (map['lyricsSource'] ?? map['lyrics_source']) as String?,
      lyricsType: (map['lyricsType'] ?? map['lyrics_type']) as String?,
      fromPersistentStorage:
          (map['fromPersistentStorage'] ?? map['cached']) as bool? ?? false,
      isTranslation: isTranslation,
      translationOf:
          (map['translationOf'] ?? map['translation_of']) as String?,
      translationLanguage: map['translationLanguage'] as String?,
      narrativeSummary: map['narrativeSummary'] as String?,
      hasPersonalVersion: map['hasPersonalVersion'] as bool? ?? false,
      versionNumber: (map['versionNumber'] as num?)?.toInt() ?? 1,
      lines: parsedLines,
      updatedAt: (map['updatedAt'] ?? map['updated_at']) is String
          ? DateTime.tryParse((map['updatedAt'] ?? map['updated_at']) as String)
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
      if (timestampProvenance != null)
        'timestampProvenance': timestampProvenance,
      'language': language.code,
      if (sourceLanguage != null) 'sourceLanguage': sourceLanguage,
      if (displayLanguage != null) 'displayLanguage': displayLanguage,
      'outputMode': outputMode.apiValue,
      'availableModes': availableModes
          .map((m) => m.apiValue)
          .toList(growable: false),
      'isSynchronized': isSynchronized,
      'isAiGenerated': isAiGenerated,
      'sourceLabel': sourceLabel,
      if (lyricsSource != null) 'lyricsSource': lyricsSource,
      if (lyricsType != null) 'lyricsType': lyricsType,
      if (fromPersistentStorage) 'fromPersistentStorage': true,
      if (isTranslation) 'isTranslation': true,
      if (translationOf != null) 'translationOf': translationOf,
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
