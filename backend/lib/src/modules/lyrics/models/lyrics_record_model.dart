/// Domain models for MongoDB `lyrics` collection documents
/// (SRS FR-LYR-01..11, US-06..08).
class LyricsLineRecord {
  const LyricsLineRecord({
    required this.startTimeMs,
    required this.endTimeMs,
    required this.text,
    this.romanText,
    this.translation,
    this.confidence,
    this.timingStale = false,
  });

  final int startTimeMs;
  final int endTimeMs;
  final String text;
  final String? romanText;
  final String? translation;
  final double? confidence;
  final bool timingStale;

  factory LyricsLineRecord.fromMap(Map<String, dynamic> map) {
    final rawConf = map['confidence'];
    return LyricsLineRecord(
      startTimeMs: (map['startTimeMs'] as num?)?.toInt() ?? 0,
      endTimeMs: (map['endTimeMs'] as num?)?.toInt() ?? 0,
      text: (map['text'] as String? ?? '').trim(),
      romanText: _cleanOptional(map['romanText'] as String?),
      translation: _cleanOptional(map['translation'] as String?),
      confidence: rawConf is num ? rawConf.toDouble().clamp(0.0, 1.0) : null,
      timingStale: map['timingStale'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toDocument() {
    return <String, dynamic>{
      'startTimeMs': startTimeMs,
      'endTimeMs': endTimeMs,
      'text': text,
      if (romanText != null) 'romanText': romanText,
      if (translation != null) 'translation': translation,
      if (confidence != null) 'confidence': confidence,
      if (timingStale) 'timingStale': true,
    };
  }

  Map<String, dynamic> toApiJson() => toDocument();
}

class LyricsRecord {
  const LyricsRecord({
    required this.lyricsId,
    required this.trackId,
    this.ownerId,
    this.versionName,
    this.parentVersionId,
    this.timingStatus,
    this.language = 'en',
    this.outputMode = 'source',
    this.isSynchronized = false,
    this.isAiGenerated = false,
    this.sourceLabel = 'Verified Lyrics',
    this.translationLanguage,
    this.narrativeSummary,
    this.lines = const <LyricsLineRecord>[],
    this.versionNumber = 1,
    required this.createdAt,
    required this.updatedAt,
  });

  final String lyricsId;
  final String trackId;

  /// Null for canonical track lyrics; set to the owning user's `userId` for
  /// personal user-edited lyric versions (SRS FR-LYR-07..09, BR-001).
  final String? ownerId;
  final String? versionName;
  final String? parentVersionId;
  final String? timingStatus;
  final String language;
  final String outputMode;
  final bool isSynchronized;
  final bool isAiGenerated;
  final String sourceLabel;
  final String? translationLanguage;
  final String? narrativeSummary;
  final List<LyricsLineRecord> lines;
  final int versionNumber;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPersonalVersion => ownerId != null && ownerId!.isNotEmpty;

  bool get hasRomanTransliteration =>
      lines.any((l) => l.romanText != null && l.romanText!.isNotEmpty);

  bool get hasTranslation =>
      lines.any((l) => l.translation != null && l.translation!.isNotEmpty);

  String get resolvedTimingStatus {
    if (timingStatus != null && timingStatus!.isNotEmpty) {
      return timingStatus!;
    }
    if (!isSynchronized) return 'static';
    if (lines.any((l) => l.timingStale)) return 'stale';
    return 'synced';
  }

  List<String> get availableModes => <String>[
    'source',
    if (hasRomanTransliteration) 'roman',
    if (hasTranslation) 'translation',
  ];

  factory LyricsRecord.fromDocument(Map<String, dynamic> doc) {
    final rawLines = doc['lines'] as Iterable? ?? const <dynamic>[];
    final created = _parseDate(doc['createdAt']);
    final updated = _parseDate(doc['updatedAt'], fallback: created);
    return LyricsRecord(
      lyricsId: doc['lyricsId'] as String? ?? '',
      trackId: doc['trackId'] as String? ?? '',
      ownerId: _cleanOptional(doc['ownerId'] as String?),
      versionName: _cleanOptional(doc['versionName'] as String?),
      parentVersionId: _cleanOptional(doc['parentVersionId'] as String?),
      timingStatus: _cleanOptional(doc['timingStatus'] as String?),
      language: (doc['language'] as String? ?? 'en').trim().toLowerCase(),
      outputMode: (doc['outputMode'] as String? ?? 'source').trim(),
      isSynchronized: doc['isSynchronized'] as bool? ?? false,
      isAiGenerated: doc['isAiGenerated'] as bool? ?? false,
      sourceLabel: (doc['sourceLabel'] as String? ?? 'Verified Lyrics').trim(),
      translationLanguage: _cleanOptional(
        doc['translationLanguage'] as String?,
      ),
      narrativeSummary: _cleanOptional(doc['narrativeSummary'] as String?),
      lines: rawLines
          .whereType<Map<String, dynamic>>()
          .map(LyricsLineRecord.fromMap)
          .where((l) => l.text.isNotEmpty)
          .toList(growable: false),
      versionNumber: (doc['versionNumber'] as num?)?.toInt() ?? 1,
      createdAt: created,
      updatedAt: updated,
    );
  }

  Map<String, dynamic> toDocument() {
    return <String, dynamic>{
      'lyricsId': lyricsId,
      'trackId': trackId,
      'ownerId': ownerId,
      if (versionName != null) 'versionName': versionName,
      if (parentVersionId != null) 'parentVersionId': parentVersionId,
      'timingStatus': resolvedTimingStatus,
      'language': language,
      'outputMode': outputMode,
      'isSynchronized': isSynchronized,
      'isAiGenerated': isAiGenerated,
      'sourceLabel': sourceLabel,
      if (translationLanguage != null)
        'translationLanguage': translationLanguage,
      if (narrativeSummary != null) 'narrativeSummary': narrativeSummary,
      'lines': lines.map((l) => l.toDocument()).toList(growable: false),
      'versionNumber': versionNumber,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toApiJson({String? requestedMode}) {
    final resolvedMode =
        (requestedMode != null && availableModes.contains(requestedMode))
        ? requestedMode
        : outputMode;
    return <String, dynamic>{
      'lyricsId': lyricsId,
      'trackId': trackId,
      'ownerId': ownerId,
      'versionName':
          versionName ??
          (isPersonalVersion
              ? 'Personal Edit v$versionNumber'
              : 'Original Lyrics'),
      if (parentVersionId != null) 'parentVersionId': parentVersionId,
      'timingStatus': resolvedTimingStatus,
      'language': language,
      'outputMode': resolvedMode,
      'availableModes': availableModes,
      'isSynchronized': isSynchronized,
      'isAiGenerated': isAiGenerated,
      'sourceLabel': sourceLabel,
      'translationLanguage': translationLanguage,
      'narrativeSummary': narrativeSummary,
      'hasPersonalVersion': isPersonalVersion,
      'versionNumber': versionNumber,
      'lines': lines.map((l) => l.toApiJson()).toList(growable: false),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }
}

String? _cleanOptional(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

DateTime _parseDate(Object? value, {DateTime? fallback}) {
  if (value is DateTime) return value.toUtc();
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toUtc();
  }
  return (fallback ?? DateTime.now()).toUtc();
}
