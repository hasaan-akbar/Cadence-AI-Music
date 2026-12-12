import '../models/lyrics_line_model.dart';

/// Resolves the active lyric line and intra-line progress for a given playback
/// position (SRS FR-LYR-10, US-08).
class LyricsSyncService {
  const LyricsSyncService();

  /// Finds the active lyric line index for [position].
  ///
  /// - Returns `-1` when [isSynchronized] is `false`, [lines] is empty, or
  ///   [position] precedes the first timestamped line.
  /// - Uses binary/ordered timestamp matching so seeking forward or backward
  ///   always snaps deterministically to the exact line active at [position],
  ///   including when `endTimeMs` is omitted (`0`) or there are brief pauses
  ///   between consecutive lines.
  int findActiveLineIndex(
    List<LyricsLineModel> lines,
    Duration position, {
    bool isSynchronized = true,
  }) {
    if (!isSynchronized || lines.isEmpty) return -1;
    final hasAnyTiming = lines.any((line) => line.hasTimestamp);
    if (!hasAnyTiming) return -1;

    final ms = position.inMilliseconds;
    if (ms < lines.first.startTimeMs) {
      return -1;
    }

    var active = -1;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (ms < line.startTimeMs) {
        break;
      }

      final nextStart = i + 1 < lines.length ? lines[i + 1].startTimeMs : null;
      // When the next line has already started (including exact boundary
      // `ms == nextStart`), advance immediately to the next line.
      if (nextStart != null &&
          nextStart > line.startTimeMs &&
          ms >= nextStart) {
        active = i;
        continue;
      }

      final effectiveEnd = line.endTimeMs > line.startTimeMs
          ? line.endTimeMs
          : (nextStart != null && nextStart > line.startTimeMs
                ? nextStart
                : line.startTimeMs + 8000);

      if (ms <= effectiveEnd) {
        return i;
      }

      // If position falls in a short gap between this line and the next line,
      // keep the most recently started line active until the next line starts.
      if (nextStart == null || ms < nextStart) {
        active = i;
      }
    }
    return active;
  }

  /// Computes normalized playback progress `[0.0, 1.0]` within the active
  /// lyric line for subtle line-level progress indicators.
  double computeLineProgress(
    List<LyricsLineModel> lines,
    int activeIndex,
    Duration position,
  ) {
    if (activeIndex < 0 || activeIndex >= lines.length) return 0.0;
    final line = lines[activeIndex];
    final nextStart = activeIndex + 1 < lines.length
        ? lines[activeIndex + 1].startTimeMs
        : null;
    final effectiveEnd = line.endTimeMs > line.startTimeMs
        ? line.endTimeMs
        : (nextStart != null && nextStart > line.startTimeMs
              ? nextStart
              : line.startTimeMs + 5000);
    final span = effectiveEnd - line.startTimeMs;
    if (span <= 0) return 0.0;
    return ((position.inMilliseconds - line.startTimeMs) / span).clamp(
      0.0,
      1.0,
    );
  }
}
