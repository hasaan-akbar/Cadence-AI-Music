import '../../../shared/enums/music_language.dart';
import 'lyrics_line_model.dart';

/// Complete lyrics payload for a music track.
class LyricsModel {
  const LyricsModel({
    required this.trackId,
    this.language = MusicLanguage.english,
    this.isSynchronized = false,
    this.lines = const <LyricsLineModel>[],
  });

  final String trackId;
  final MusicLanguage language;
  final bool isSynchronized;
  final List<LyricsLineModel> lines;

  factory LyricsModel.fromMap(Map<String, dynamic> map) {
    final rawLines = map['lines'] as Iterable? ?? const <dynamic>[];
    return LyricsModel(
      trackId: map['trackId'] as String? ?? '',
      language: MusicLanguage.fromCode(map['language'] as String?),
      isSynchronized: map['isSynchronized'] as bool? ?? false,
      lines: rawLines
          .whereType<Map<String, dynamic>>()
          .map(LyricsLineModel.fromMap)
          .toList(),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'trackId': trackId,
      'language': language.code,
      'isSynchronized': isSynchronized,
      'lines': lines.map((line) => line.toMap()).toList(),
    };
  }
}
