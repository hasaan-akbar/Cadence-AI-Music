/// Represents a single timestamped line of lyrics.
class LyricsLineModel {
  const LyricsLineModel({
    required this.startTimeMs,
    required this.endTimeMs,
    required this.text,
    this.translation,
  });

  final int startTimeMs;
  final int endTimeMs;
  final String text;
  final String? translation;

  factory LyricsLineModel.fromMap(Map<String, dynamic> map) {
    return LyricsLineModel(
      startTimeMs: map['startTimeMs'] as int? ?? 0,
      endTimeMs: map['endTimeMs'] as int? ?? 0,
      text: map['text'] as String? ?? '',
      translation: map['translation'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'startTimeMs': startTimeMs,
      'endTimeMs': endTimeMs,
      'text': text,
      'translation': translation,
    };
  }
}
