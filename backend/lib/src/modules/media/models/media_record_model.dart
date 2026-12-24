import 'dart:typed_data';

/// Canonical media metadata document persisted in MongoDB `media_metadata`
/// referencing binary content stored in MongoDB GridFS (`cadence_media`).
class MediaRecord {
  const MediaRecord({
    required this.mediaId,
    required this.gridFsFileId,
    required this.ownerId,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.purpose,
    required this.createdAt,
  });

  final String mediaId;
  final String gridFsFileId;
  final String ownerId;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String purpose;
  final DateTime createdAt;

  String get streamUrl => '/api/v1/media/$mediaId/stream';

  factory MediaRecord.fromDocument(Map<String, dynamic> doc) {
    final rawDate = doc['createdAt'];
    final createdAt = rawDate is DateTime
        ? rawDate.toUtc()
        : (rawDate is String
              ? (DateTime.tryParse(rawDate)?.toUtc() ??
                    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
              : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));
    return MediaRecord(
      mediaId: (doc['mediaId'] as String?) ?? '',
      gridFsFileId: (doc['gridFsFileId'] ?? '').toString(),
      ownerId: (doc['ownerId'] as String?) ?? '',
      fileName: (doc['fileName'] as String?) ?? '',
      mimeType: (doc['mimeType'] as String?) ?? 'application/octet-stream',
      sizeBytes: (doc['sizeBytes'] as num?)?.toInt() ?? 0,
      purpose: (doc['purpose'] as String?) ?? 'general',
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toDocument() => <String, Object?>{
    'mediaId': mediaId,
    'gridFsFileId': gridFsFileId,
    'ownerId': ownerId,
    'fileName': fileName,
    'mimeType': mimeType,
    'sizeBytes': sizeBytes,
    'purpose': purpose,
    'createdAt': createdAt.toUtc(),
  };

  Map<String, Object?> toApiJson() => <String, Object?>{
    'mediaId': mediaId,
    'url': streamUrl,
    'fileName': fileName,
    'mimeType': mimeType,
    'sizeBytes': sizeBytes,
    'purpose': purpose,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

/// Binary payload paired with its stored metadata for streaming responses.
class MediaStreamPayload {
  const MediaStreamPayload({required this.record, required this.bytes});

  final MediaRecord record;
  final Uint8List bytes;
}

/// Result of parsing an HTTP `Range` request header against a known file size.
class MediaByteRangeResult {
  const MediaByteRangeResult._({this.range, this.isUnsatisfiable = false});

  const MediaByteRangeResult.none() : this._();
  const MediaByteRangeResult.valid(MediaByteRange range) : this._(range: range);
  const MediaByteRangeResult.unsatisfiable() : this._(isUnsatisfiable: true);

  final MediaByteRange? range;
  final bool isUnsatisfiable;
}

/// Inclusive byte range `[start, end]` within a media object of [totalLength] bytes.
class MediaByteRange {
  const MediaByteRange({
    required this.start,
    required this.end,
    required this.totalLength,
  });

  final int start;
  final int end;
  final int totalLength;

  int get contentLength => (end - start) + 1;

  String get contentRangeHeader => 'bytes $start-$end/$totalLength';

  /// Parses a single-range RFC 9110 `Range: bytes=...` header.
  ///
  /// Supports `bytes=start-end`, `bytes=start-`, and `bytes=-suffixLength`.
  static MediaByteRangeResult parse(String? rawHeader, int totalLength) {
    if (rawHeader == null || rawHeader.trim().isEmpty) {
      return const MediaByteRangeResult.none();
    }
    if (totalLength <= 0) {
      return const MediaByteRangeResult.unsatisfiable();
    }
    final trimmed = rawHeader.trim();
    if (!trimmed.toLowerCase().startsWith('bytes=')) {
      return const MediaByteRangeResult.unsatisfiable();
    }
    final spec = trimmed.substring(6).trim();
    // Multi-range requests are not supported; reject cleanly as unsatisfiable.
    if (spec.isEmpty || spec.contains(',')) {
      return const MediaByteRangeResult.unsatisfiable();
    }
    final dashIndex = spec.indexOf('-');
    if (dashIndex < 0) {
      return const MediaByteRangeResult.unsatisfiable();
    }
    final startPart = spec.substring(0, dashIndex).trim();
    final endPart = spec.substring(dashIndex + 1).trim();

    if (startPart.isEmpty && endPart.isEmpty) {
      return const MediaByteRangeResult.unsatisfiable();
    }

    if (startPart.isEmpty) {
      // Suffix byte range: `bytes=-N` -> last N bytes.
      final suffix = int.tryParse(endPart);
      if (suffix == null || suffix <= 0) {
        return const MediaByteRangeResult.unsatisfiable();
      }
      final clamped = suffix > totalLength ? totalLength : suffix;
      return MediaByteRangeResult.valid(
        MediaByteRange(
          start: totalLength - clamped,
          end: totalLength - 1,
          totalLength: totalLength,
        ),
      );
    }

    final start = int.tryParse(startPart);
    if (start == null || start < 0 || start >= totalLength) {
      return const MediaByteRangeResult.unsatisfiable();
    }

    if (endPart.isEmpty) {
      return MediaByteRangeResult.valid(
        MediaByteRange(
          start: start,
          end: totalLength - 1,
          totalLength: totalLength,
        ),
      );
    }

    final parsedEnd = int.tryParse(endPart);
    if (parsedEnd == null || parsedEnd < start) {
      return const MediaByteRangeResult.unsatisfiable();
    }
    final end = parsedEnd >= totalLength ? totalLength - 1 : parsedEnd;
    return MediaByteRangeResult.valid(
      MediaByteRange(start: start, end: end, totalLength: totalLength),
    );
  }
}

/// Chunked stream response paired with metadata and optional byte range so
/// large media files stream with O(chunkSize) memory usage.
class MediaChunkedStream {
  const MediaChunkedStream({
    required this.record,
    required this.stream,
    required this.totalLength,
    this.range,
  });

  final MediaRecord record;
  final Stream<List<int>> stream;
  final int totalLength;
  final MediaByteRange? range;

  int get contentLength => range?.contentLength ?? totalLength;
}
