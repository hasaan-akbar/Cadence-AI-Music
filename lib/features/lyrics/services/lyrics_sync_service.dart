import '../models/lyrics_line_model.dart';

/// Resolves the active lyric line for a given playback position.
class LyricsSyncService {
  const LyricsSyncService();

  int findActiveLineIndex(List<LyricsLineModel> lines, Duration position) {
    final ms = position.inMilliseconds;
    for (var i = 0; i < lines.length; i++) {
      if (ms >= lines[i].startTimeMs && ms <= lines[i].endTimeMs) {
        return i;
      }
    }
    return -1;
  }
}
