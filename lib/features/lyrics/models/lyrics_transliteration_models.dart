/// Outcome status returned by `POST /api/v1/lyrics/transliterate` (Stage 5).
enum TransliterationStatus {
  transliterated('transliterated'),
  lowConfidence('low_confidence'),
  unchanged('unchanged');

  const TransliterationStatus(this.apiValue);

  final String apiValue;

  static TransliterationStatus fromApi(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'low_confidence':
        return TransliterationStatus.lowConfidence;
      case 'unchanged':
        return TransliterationStatus.unchanged;
      default:
        return TransliterationStatus.transliterated;
    }
  }
}

/// Request payload for Urdu ↔ Roman Urdu transliteration.
class LyricsTransliterationRequestModel {
  const LyricsTransliterationRequestModel({
    required this.text,
    this.sourceLanguage = 'ur',
    this.sourceScript = 'Urdu',
    this.targetScript = 'Roman Urdu',
    this.romanization = 'cadence_standard',
  });

  final String text;
  final String sourceLanguage;
  final String sourceScript;
  final String targetScript;
  final String romanization;

  String get cacheKey =>
      '$sourceLanguage|$sourceScript|$targetScript|$romanization|$text';

  Map<String, dynamic> toApiPayload() {
    return <String, dynamic>{
      'text': text,
      'sourceLanguage': sourceLanguage,
      'sourceScript': sourceScript,
      'targetScript': targetScript,
      'romanization': romanization,
    };
  }
}

/// Structured response from `POST /api/v1/lyrics/transliterate`.
class LyricsTransliterationResultModel {
  const LyricsTransliterationResultModel({
    required this.originalText,
    required this.transliteratedText,
    required this.sourceScript,
    required this.targetScript,
    this.sourceDirection = 'rtl',
    this.targetDirection = 'ltr',
    this.romanization = 'cadence_standard',
    this.status = TransliterationStatus.transliterated,
    this.confidence = 1.0,
    this.warnings = const <String>[],
    this.engine = '',
  });

  final String originalText;
  final String transliteratedText;
  final String sourceScript;
  final String targetScript;
  final String sourceDirection;
  final String targetDirection;
  final String romanization;
  final TransliterationStatus status;
  final double confidence;
  final List<String> warnings;
  final String engine;

  bool get isTargetRtl => targetDirection.trim().toLowerCase() == 'rtl';

  factory LyricsTransliterationResultModel.fromMap(Map<String, dynamic> map) {
    final rawWarnings = map['warnings'] is List
        ? (map['warnings'] as List)
              .whereType<String>()
              .map((w) => w.trim())
              .where((w) => w.isNotEmpty)
              .toList(growable: false)
        : const <String>[];

    return LyricsTransliterationResultModel(
      originalText: (map['original_text'] ?? map['originalText'] ?? '')
          .toString(),
      transliteratedText:
          (map['transliterated_text'] ?? map['transliteratedText'] ?? '')
              .toString(),
      sourceScript: (map['source_script'] ?? map['sourceScript'] ?? 'Urdu')
          .toString(),
      targetScript:
          (map['target_script'] ?? map['targetScript'] ?? 'Roman Urdu')
              .toString(),
      sourceDirection:
          (map['source_direction'] ?? map['sourceDirection'] ?? 'rtl')
              .toString(),
      targetDirection:
          (map['target_direction'] ?? map['targetDirection'] ?? 'ltr')
              .toString(),
      romanization: (map['romanization'] ?? 'cadence_standard').toString(),
      status: TransliterationStatus.fromApi(map['status'] as String?),
      confidence: (map['confidence'] as num?)?.toDouble() ?? 1.0,
      warnings: rawWarnings,
      engine: (map['engine'] ?? '').toString(),
    );
  }
}
