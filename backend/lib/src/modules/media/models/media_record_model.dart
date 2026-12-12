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
