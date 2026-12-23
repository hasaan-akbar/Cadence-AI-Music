import '../models/lyrics_line_model.dart';
import '../models/user_lyrics_model.dart';

/// Lifecycle status of the real-time lyrics synchronization engine.
enum LyricsSyncStatus {
  idle,
  unsynchronized,
  waitingForFirstLine,
  syncing,
  paused,
  completed,
}

/// Immutable snapshot of synchronization state at a given playback position.
class LyricsSyncSnapshot {
  const LyricsSyncSnapshot({
    this.position = Duration.zero,
    this.activeLineIndex = -1,
    this.nextLineIndex = -1,
    this.lineProgress = 0.0,
    this.hasValidTimestamps = false,
    this.isSynchronized = false,
    this.status = LyricsSyncStatus.idle,
  });

  final Duration position;
  final int activeLineIndex;
  final int nextLineIndex;
  final double lineProgress;
  final bool hasValidTimestamps;
  final bool isSynchronized;
  final LyricsSyncStatus status;

  bool hasMeaningfulChangeFrom(LyricsSyncSnapshot other) {
    return activeLineIndex != other.activeLineIndex ||
        nextLineIndex != other.nextLineIndex ||
        hasValidTimestamps != other.hasValidTimestamps ||
        isSynchronized != other.isSynchronized ||
        status != other.status ||
        (lineProgress - other.lineProgress).abs() >= 0.02;
  }

  LyricsSyncSnapshot copyWith({
    Duration? position,
    int? activeLineIndex,
    int? nextLineIndex,
    double? lineProgress,
    bool? hasValidTimestamps,
    bool? isSynchronized,
    LyricsSyncStatus? status,
  }) {
    return LyricsSyncSnapshot(
      position: position ?? this.position,
      activeLineIndex: activeLineIndex ?? this.activeLineIndex,
      nextLineIndex: nextLineIndex ?? this.nextLineIndex,
      lineProgress: lineProgress ?? this.lineProgress,
      hasValidTimestamps: hasValidTimestamps ?? this.hasValidTimestamps,
      isSynchronized: isSynchronized ?? this.isSynchronized,
      status: status ?? this.status,
    );
  }
}

/// Single entry inside a pre-indexed timing table. Keeps a reference back to
/// [originalIndex] so the source lyrics model is never reordered or mutated.
class _TimedLineEntry {
  const _TimedLineEntry({
    required this.originalIndex,
    required this.startTimeMs,
    required this.endTimeMs,
  });

  final int originalIndex;
  final int startTimeMs;
  final int endTimeMs;
}

/// Pre-sorted timestamp index enabling `O(log n)` binary-search active-line
/// lookups without reordering or mutating the underlying lyrics list.
class LyricsTimingIndex {
  const LyricsTimingIndex._(this._entries, this.lineCount);

  factory LyricsTimingIndex.empty() =>
      const LyricsTimingIndex._(<_TimedLineEntry>[], 0);

  factory LyricsTimingIndex.fromLines(List<LyricsLineModel> lines) {
    if (lines.isEmpty) return LyricsTimingIndex.empty();
    final hasAnyTiming = lines.any((line) => line.hasTimestamp);
    if (!hasAnyTiming) return LyricsTimingIndex._(const <_TimedLineEntry>[], lines.length);

    final entries = <_TimedLineEntry>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      // Skip invalid negative timestamps safely.
      if (line.startTimeMs < 0) continue;
      // Treat 0ms lines as valid only when they explicitly have an end time or
      // are the very first line in an already-timed lyrics list.
      if (!line.hasTimestamp && i > 0) continue;
      entries.add(
        _TimedLineEntry(
          originalIndex: i,
          startTimeMs: line.startTimeMs,
          endTimeMs: line.endTimeMs > line.startTimeMs ? line.endTimeMs : 0,
        ),
      );
    }

    // Stable sort by startTimeMs, preserving originalIndex for duplicate timestamps.
    entries.sort((a, b) {
      final cmp = a.startTimeMs.compareTo(b.startTimeMs);
      return cmp != 0 ? cmp : a.originalIndex.compareTo(b.originalIndex);
    });

    return LyricsTimingIndex._(List.unmodifiable(entries), lines.length);
  }

  factory LyricsTimingIndex.fromUserSyncedLines(
    List<UserLyricsSyncedLineModel> lines,
  ) {
    if (lines.isEmpty) return LyricsTimingIndex.empty();
    final entries = <_TimedLineEntry>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.startTimeMs < 0) continue;
      final endMs = (line.endTimeMs != null && line.endTimeMs! > line.startTimeMs)
          ? line.endTimeMs!
          : 0;
      entries.add(
        _TimedLineEntry(
          originalIndex: i,
          startTimeMs: line.startTimeMs,
          endTimeMs: endMs,
        ),
      );
    }
    entries.sort((a, b) {
      final cmp = a.startTimeMs.compareTo(b.startTimeMs);
      return cmp != 0 ? cmp : a.originalIndex.compareTo(b.originalIndex);
    });
    return LyricsTimingIndex._(List.unmodifiable(entries), lines.length);
  }

  final List<_TimedLineEntry> _entries;
  final int lineCount;

  bool get hasValidTimestamps => _entries.isNotEmpty;
  int get timedLineCount => _entries.length;
}

/// Parsed LRC document preserving metadata headers and timestamped lines.
class ParsedLrcResult {
  const ParsedLrcResult({
    required this.metadata,
    required this.lines,
    required this.hasValidTimestamps,
  });

  final Map<String, String> metadata;
  final List<LyricsLineModel> lines;
  final bool hasValidTimestamps;
}

/// Alias matching the Phase 6 architectural name while preserving full
/// backward compatibility with existing [LyricsSyncService] callers.
typedef LyricsSynchronizationService = LyricsSyncService;

/// Resolves the active lyric line, next upcoming line, and intra-line progress
/// for a given audio playback position using `O(log n)` binary search
/// (SRS FR-LYR-10, US-08; Phase 6 Stage 1).
class LyricsSyncService {
  const LyricsSyncService();

  static final RegExp _lrcTagPattern = RegExp(
    r'\[(\d{1,3}):(\d{2})(?:\.(\d{1,3}))?\]',
  );
  static final RegExp _lrcMetaPattern = RegExp(
    r'^\s*\[([a-zA-Z]+)\s*:\s*(.*?)\]\s*$',
  );

  /// Builds a reusable `O(log n)` timing index for [lines] without mutating or
  /// reordering [lines].
  LyricsTimingIndex buildIndex(List<LyricsLineModel> lines) =>
      LyricsTimingIndex.fromLines(lines);

  /// Builds a reusable `O(log n)` timing index from Stage 6 [UserLyricsModel]
  /// synchronized lines without mutating the source document.
  LyricsTimingIndex buildIndexFromUserLyrics(UserLyricsModel lyrics) =>
      LyricsTimingIndex.fromUserSyncedLines(lyrics.syncedLines);

  /// Evaluates a full [LyricsSyncSnapshot] for [position] against a pre-built
  /// [index] in `O(log n)` time.
  LyricsSyncSnapshot evaluate({
    required LyricsTimingIndex index,
    required Duration position,
    required bool isSynchronized,
    bool isPaused = false,
    bool isCompleted = false,
  }) {
    final safePos = position.isNegative ? Duration.zero : position;

    if (!isSynchronized || !index.hasValidTimestamps) {
      return LyricsSyncSnapshot(
        position: safePos,
        activeLineIndex: -1,
        nextLineIndex: -1,
        lineProgress: 0.0,
        hasValidTimestamps: index.hasValidTimestamps,
        isSynchronized: false,
        status: index.lineCount == 0
            ? LyricsSyncStatus.idle
            : LyricsSyncStatus.unsynchronized,
      );
    }

    final entries = index._entries;
    final ms = safePos.inMilliseconds;

    if (isCompleted) {
      final last = entries.last;
      return LyricsSyncSnapshot(
        position: safePos,
        activeLineIndex: last.originalIndex,
        nextLineIndex: -1,
        lineProgress: 1.0,
        hasValidTimestamps: true,
        isSynchronized: true,
        status: LyricsSyncStatus.completed,
      );
    }

    // Position precedes the first timestamped line.
    if (ms < entries.first.startTimeMs) {
      return LyricsSyncSnapshot(
        position: safePos,
        activeLineIndex: -1,
        nextLineIndex: entries.first.originalIndex,
        lineProgress: 0.0,
        hasValidTimestamps: true,
        isSynchronized: true,
        status: isPaused
            ? LyricsSyncStatus.paused
            : LyricsSyncStatus.waitingForFirstLine,
      );
    }

    // Binary search for the rightmost entry with startTimeMs <= ms.
    // For duplicate identical timestamps, this deterministically selects the
    // last line at that timestamp in original order.
    final entryIdx = _upperBound(entries, ms) - 1;
    final activeEntry = entries[entryIdx];
    final nextEntry = entryIdx + 1 < entries.length
        ? entries[entryIdx + 1]
        : null;

    final effectiveEnd = activeEntry.endTimeMs > activeEntry.startTimeMs
        ? activeEntry.endTimeMs
        : (nextEntry != null && nextEntry.startTimeMs > activeEntry.startTimeMs
              ? nextEntry.startTimeMs
              : activeEntry.startTimeMs + 5000);
    final span = effectiveEnd - activeEntry.startTimeMs;
    final progress = span > 0
        ? ((ms - activeEntry.startTimeMs) / span).clamp(0.0, 1.0)
        : 0.0;

    return LyricsSyncSnapshot(
      position: safePos,
      activeLineIndex: activeEntry.originalIndex,
      nextLineIndex: nextEntry?.originalIndex ?? -1,
      lineProgress: progress,
      hasValidTimestamps: true,
      isSynchronized: true,
      status: isPaused ? LyricsSyncStatus.paused : LyricsSyncStatus.syncing,
    );
  }

  /// Finds the active lyric line index for [position] using `O(log n)` binary
  /// search. Preserves full backward compatibility with Stages 1–5 callers.
  int findActiveLineIndex(
    List<LyricsLineModel> lines,
    Duration position, {
    bool isSynchronized = true,
    LyricsTimingIndex? prebuiltIndex,
  }) {
    if (!isSynchronized || lines.isEmpty) return -1;
    final index = prebuiltIndex ?? buildIndex(lines);
    return evaluate(
      index: index,
      position: position,
      isSynchronized: isSynchronized,
    ).activeLineIndex;
  }

  /// Finds the next upcoming lyric line index for [position], or `-1` when no
  /// further timestamped line remains.
  int findNextLineIndex(
    List<LyricsLineModel> lines,
    Duration position, {
    bool isSynchronized = true,
    LyricsTimingIndex? prebuiltIndex,
  }) {
    if (!isSynchronized || lines.isEmpty) return -1;
    final index = prebuiltIndex ?? buildIndex(lines);
    return evaluate(
      index: index,
      position: position,
      isSynchronized: isSynchronized,
    ).nextLineIndex;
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
    if (line.startTimeMs < 0) return 0.0;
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

  /// Parses raw LRC text into structured [LyricsLineModel] lines and metadata
  /// headers (`[ti:]`, `[ar:]`, `[al:]`, `[offset:]`), supporting `[mm:ss.xx]`,
  /// `[mm:ss.xxx]`, multi-timestamp lines, blank lines, and Unicode/Urdu text.
  ///
  /// Invalid timestamps are handled safely without throwing.
  ParsedLrcResult parseLrc(String rawLrc) {
    if (rawLrc.isEmpty) {
      return const ParsedLrcResult(
        metadata: <String, String>{},
        lines: <LyricsLineModel>[],
        hasValidTimestamps: false,
      );
    }

    final metadata = <String, String>{};
    final timed = <LyricsLineModel>[];
    final untimed = <LyricsLineModel>[];
    var offsetMs = 0;

    for (final rawLine in rawLrc.split('\n')) {
      final line = rawLine.replaceAll('\r', '');
      final matches = _lrcTagPattern.allMatches(line).toList(growable: false);

      if (matches.isEmpty) {
        final metaMatch = _lrcMetaPattern.firstMatch(line);
        if (metaMatch != null) {
          final key = metaMatch.group(1)!.trim().toLowerCase();
          final value = metaMatch.group(2)!.trim();
          metadata[key] = value;
          if (key == 'offset') {
            offsetMs = int.tryParse(value) ?? 0;
          }
          continue;
        }
        // Preserve plain/empty lines without crashing on malformed tags.
        untimed.add(LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: line));
        continue;
      }

      final text = line.replaceAll(_lrcTagPattern, '').trim();
      for (final match in matches) {
        final minutes = int.tryParse(match.group(1) ?? '');
        final seconds = int.tryParse(match.group(2) ?? '');
        if (minutes == null || seconds == null || seconds >= 60) {
          continue;
        }
        final fracRaw = match.group(3) ?? '0';
        final millis = switch (fracRaw.length) {
          1 => (int.tryParse(fracRaw) ?? 0) * 100,
          2 => (int.tryParse(fracRaw) ?? 0) * 10,
          _ => int.tryParse(fracRaw.substring(0, 3)) ?? 0,
        };
        final computedMs = (minutes * 60 + seconds) * 1000 + millis + offsetMs;
        final safeMs = computedMs < 0 ? 0 : computedMs;
        timed.add(
          LyricsLineModel(startTimeMs: safeMs, endTimeMs: 0, text: text),
        );
      }
    }

    if (timed.isNotEmpty) {
      timed.sort((a, b) => a.startTimeMs.compareTo(b.startTimeMs));
      return ParsedLrcResult(
        metadata: Map<String, String>.unmodifiable(metadata),
        lines: List<LyricsLineModel>.unmodifiable(timed),
        hasValidTimestamps: true,
      );
    }

    return ParsedLrcResult(
      metadata: Map<String, String>.unmodifiable(metadata),
      lines: List<LyricsLineModel>.unmodifiable(untimed),
      hasValidTimestamps: false,
    );
  }

  /// Returns the first index in [entries] with `startTimeMs > targetMs`.
  static int _upperBound(List<_TimedLineEntry> entries, int targetMs) {
    var low = 0;
    var high = entries.length;
    while (low < high) {
      final mid = low + ((high - low) >> 1);
      if (entries[mid].startTimeMs <= targetMs) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }
}
