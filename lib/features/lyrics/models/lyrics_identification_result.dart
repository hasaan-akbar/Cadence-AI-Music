import '../../../shared/enums/music_language.dart';
import 'lyrics_line_model.dart';
import 'lyrics_model.dart';

/// Granular status returned by the Stage 2 lyrics identification endpoint
/// (`POST /api/v1/lyrics/identify`).
enum LyricsIdentificationStatus {
  found('found'),
  notFound('not_found'),
  languageMismatch('language_mismatch'),
  ambiguousMatch('ambiguous_match'),
  insufficientMetadata('insufficient_metadata'),
  providerUnavailable('provider_unavailable'),
  providerRateLimited('provider_rate_limited'),
  providerError('provider_error'),
  notLicensed('not_licensed'),
  notImplemented('not_implemented');

  const LyricsIdentificationStatus(this.apiValue);

  final String apiValue;

  static LyricsIdentificationStatus fromApi(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'found':
        return LyricsIdentificationStatus.found;
      case 'language_mismatch':
        return LyricsIdentificationStatus.languageMismatch;
      case 'ambiguous_match':
        return LyricsIdentificationStatus.ambiguousMatch;
      case 'insufficient_metadata':
        return LyricsIdentificationStatus.insufficientMetadata;
      case 'provider_unavailable':
        return LyricsIdentificationStatus.providerUnavailable;
      case 'provider_rate_limited':
        return LyricsIdentificationStatus.providerRateLimited;
      case 'provider_error':
        return LyricsIdentificationStatus.providerError;
      case 'not_licensed':
        return LyricsIdentificationStatus.notLicensed;
      case 'not_implemented':
        return LyricsIdentificationStatus.notImplemented;
      default:
        return LyricsIdentificationStatus.notFound;
    }
  }
}

/// Structured result produced by the Dart Shelf backend + Python Lyrics Service
/// for Stage 2 song identification and lyrics retrieval.
class LyricsIdentificationResult {
  const LyricsIdentificationResult({
    required this.trackId,
    required this.status,
    this.lyricsText,
    this.syncedLyrics,
    this.matchedTitle,
    this.matchedArtist,
    this.provider,
    this.confidence = 0.0,
    this.languageCode,
    this.script,
    this.textDirection = 'ltr',
    this.attribution,
    this.copyrightNotice,
    this.externalUrl,
    this.allowsFullLyrics = false,
    this.isInstrumental = false,
    this.cached = false,
    this.message,
  });

  final String trackId;
  final LyricsIdentificationStatus status;
  final String? lyricsText;
  final String? syncedLyrics;
  final String? matchedTitle;
  final String? matchedArtist;
  final String? provider;
  final double confidence;
  final String? languageCode;
  final String? script;
  final String textDirection;
  final String? attribution;
  final String? copyrightNotice;
  final String? externalUrl;
  final bool allowsFullLyrics;
  final bool isInstrumental;
  final bool cached;
  final String? message;

  bool get hasAuthorizedLyrics =>
      status == LyricsIdentificationStatus.found &&
      allowsFullLyrics &&
      ((syncedLyrics != null && syncedLyrics!.trim().isNotEmpty) ||
          (lyricsText != null && lyricsText!.trim().isNotEmpty));

  factory LyricsIdentificationResult.fromMap(Map<String, dynamic> map) {
    final match = map['match'] is Map<String, dynamic>
        ? map['match'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final license = map['license'] is Map<String, dynamic>
        ? map['license'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final metadata = map['metadata'] is Map<String, dynamic>
        ? map['metadata'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final language = metadata['language'] is Map<String, dynamic>
        ? metadata['language'] as Map<String, dynamic>
        : const <String, dynamic>{};

    return LyricsIdentificationResult(
      trackId: (map['track_id'] ?? map['trackId'] ?? '').toString(),
      status: LyricsIdentificationStatus.fromApi(map['status'] as String?),
      lyricsText: (map['lyrics_text'] ?? map['lyricsText']) as String?,
      syncedLyrics: (map['synced_lyrics'] ?? map['syncedLyrics']) as String?,
      matchedTitle: (match['matched_title'] ?? match['matchedTitle']) as String?,
      matchedArtist:
          (match['matched_artist'] ?? match['matchedArtist']) as String?,
      provider: match['provider'] as String? ?? metadata['source'] as String?,
      confidence: (match['confidence'] as num?)?.toDouble() ?? 0.0,
      languageCode: language['code'] as String?,
      script: language['script'] as String?,
      textDirection: (language['direction'] as String?) ?? 'ltr',
      attribution: license['attribution'] as String?,
      copyrightNotice:
          (license['copyright_notice'] ?? license['copyrightNotice']) as String?,
      externalUrl: (license['external_url'] ?? license['externalUrl']) as String?,
      allowsFullLyrics:
          (license['allows_full_lyrics'] ?? license['allowsFullLyrics']) as bool? ??
          false,
      isInstrumental:
          (metadata['is_instrumental'] ?? metadata['isInstrumental']) as bool? ??
          false,
      cached: map['cached'] as bool? ?? false,
      message: map['message'] as String?,
    );
  }

  /// Converts an authorized `found` result into a [LyricsModel] consumable by
  /// the existing Flutter lyrics player & UI without modifying its contract.
  LyricsModel? toLyricsModel() {
    if (!hasAuthorizedLyrics) return null;

    final parsedLines = _parseLines();
    if (parsedLines.isEmpty) return null;

    final isSynced = parsedLines.any((line) => line.hasTimestamp);
    final label = (attribution != null && attribution!.trim().isNotEmpty)
        ? attribution!.trim()
        : (provider != null && provider!.trim().isNotEmpty
              ? 'Lyrics via ${provider!.toUpperCase()}'
              : 'Lyrics');

    return LyricsModel(
      lyricsId: 'identified_$trackId',
      trackId: trackId,
      language: MusicLanguage.fromCode(languageCode),
      outputMode: LyricsOutputMode.source,
      availableModes: const <LyricsOutputMode>[LyricsOutputMode.source],
      isSynchronized: isSynced,
      isAiGenerated: false,
      sourceLabel: label,
      lines: parsedLines,
    );
  }

  List<LyricsLineModel> _parseLines() {
    final synced = syncedLyrics?.trim();
    if (synced != null && synced.isNotEmpty) {
      final lrcLines = _parseLrc(synced);
      if (lrcLines.isNotEmpty) return lrcLines;
    }

    final plain = lyricsText?.trim();
    if (plain == null || plain.isEmpty) return const <LyricsLineModel>[];

    final rawLines = plain
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);

    return List<LyricsLineModel>.generate(
      rawLines.length,
      (index) => LyricsLineModel(
        text: rawLines[index],
        startTimeMs: 0,
        endTimeMs: 0,
      ),
      growable: false,
    );
  }

  static final RegExp _lrcLineRegex = RegExp(
    r'^\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]\s*(.*)$',
  );

  static List<LyricsLineModel> _parseLrc(String lrc) {
    final entries = <({int startMs, String text})>[];
    for (final raw in lrc.split(RegExp(r'\r?\n'))) {
      final match = _lrcLineRegex.firstMatch(raw.trim());
      if (match == null) continue;
      final minutes = int.tryParse(match.group(1) ?? '') ?? 0;
      final seconds = int.tryParse(match.group(2) ?? '') ?? 0;
      final fracRaw = match.group(3) ?? '0';
      final millis = fracRaw.length == 2
          ? (int.tryParse(fracRaw) ?? 0) * 10
          : int.tryParse(fracRaw.padRight(3, '0').substring(0, 3)) ?? 0;
      final text = (match.group(4) ?? '').trim();
      if (text.isEmpty) continue;
      final startMs = (minutes * 60 + seconds) * 1000 + millis;
      entries.add((startMs: startMs, text: text));
    }

    if (entries.isEmpty) return const <LyricsLineModel>[];
    entries.sort((a, b) => a.startMs.compareTo(b.startMs));

    return List<LyricsLineModel>.generate(entries.length, (index) {
      final current = entries[index];
      final nextStart = index + 1 < entries.length
          ? entries[index + 1].startMs
          : current.startMs + 4000;
      return LyricsLineModel(
        text: current.text,
        startTimeMs: current.startMs,
        endTimeMs: nextStart > current.startMs
            ? nextStart
            : current.startMs + 3000,
      );
    }, growable: false);
  }
}
