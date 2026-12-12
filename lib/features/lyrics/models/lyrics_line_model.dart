/// Represents a single timestamped or static line of track lyrics.
class LyricsLineModel {
  const LyricsLineModel({
    required this.startTimeMs,
    required this.endTimeMs,
    required this.text,
    this.romanText,
    this.translation,
    this.confidence,
  });

  final int startTimeMs;
  final int endTimeMs;
  final String text;
  final String? romanText;
  final String? translation;
  final double? confidence;

  bool get hasTimestamp => startTimeMs > 0 || endTimeMs > 0;
  bool get hasRoman => romanText != null && romanText!.trim().isNotEmpty;
  bool get hasTranslation =>
      translation != null && translation!.trim().isNotEmpty;

  /// True when ASR/alignment confidence is below 0.70 (SRS FR-LYR-06).
  bool get isLowConfidence => confidence != null && confidence! < 0.70;

  Duration get startDuration => Duration(milliseconds: startTimeMs);
  Duration get endDuration => Duration(milliseconds: endTimeMs);

  factory LyricsLineModel.fromMap(Map<String, dynamic> map) {
    final rawConf = map['confidence'];
    return LyricsLineModel(
      startTimeMs: (map['startTimeMs'] as num?)?.toInt() ?? 0,
      endTimeMs: (map['endTimeMs'] as num?)?.toInt() ?? 0,
      text: map['text'] as String? ?? '',
      romanText: map['romanText'] as String?,
      translation: map['translation'] as String?,
      confidence: rawConf is num ? rawConf.toDouble().clamp(0.0, 1.0) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'startTimeMs': startTimeMs,
      'endTimeMs': endTimeMs,
      'text': text,
      if (romanText != null) 'romanText': romanText,
      if (translation != null) 'translation': translation,
      if (confidence != null) 'confidence': confidence,
    };
  }
}
