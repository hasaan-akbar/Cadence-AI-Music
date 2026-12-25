import 'dart:typed_data';

import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/gridfs/gridfs_service.dart';
import '../../../database/mongo_connection.dart';
import '../models/media_record_model.dart';

/// Repository contract for MongoDB GridFS media storage and `media_metadata`
/// indexing (SRS §10.2, §11.1).
abstract interface class MediaRepository {
  Future<MediaRecord> storeMedia({
    required String mediaId,
    required String ownerId,
    required String fileName,
    required String mimeType,
    required String purpose,
    required Uint8List bytes,
    required DateTime createdAt,
  });

  Future<MediaRecord?> findMediaById(String mediaId);

  Future<MediaStreamPayload?> readMediaStream(String mediaId);
}

/// Optional streaming capability for repositories backed by chunked storage
/// (such as MongoDB GridFS) so large audio files stream without loading the
/// entire payload into memory.
abstract interface class ChunkedMediaRepository implements MediaRepository {
  Future<MediaChunkedStream?> openMediaStream(
    String mediaId, {
    MediaByteRange? range,
  });
}

/// MongoDB GridFS implementation storing binary chunks in `cadence_media` and
/// structured descriptors in `media_metadata`.
class MongoGridFsMediaRepository implements ChunkedMediaRepository {
  const MongoGridFsMediaRepository({
    required this.connection,
    required this.gridFsService,
  });

  final MongoConnection connection;
  final GridFsService gridFsService;

  @override
  Future<MediaRecord> storeMedia({
    required String mediaId,
    required String ownerId,
    required String fileName,
    required String mimeType,
    required String purpose,
    required Uint8List bytes,
    required DateTime createdAt,
  }) async {
    await connection.ensureConnected();
    final bucket = gridFsService.bucket;
    final gridIn = bucket.createFile(
      Stream<List<int>>.value(bytes),
      fileName,
      <String, dynamic>{
        'mediaId': mediaId,
        'ownerId': ownerId,
        'purpose': purpose,
        'mimeType': mimeType,
      },
    );
    gridIn.contentType = mimeType;
    await gridIn.save();

    final gridFsFileId = gridIn.id is ObjectId
        ? (gridIn.id as ObjectId).oid
        : gridIn.id.toString();

    final record = MediaRecord(
      mediaId: mediaId,
      gridFsFileId: gridFsFileId,
      ownerId: ownerId,
      fileName: fileName,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      purpose: purpose,
      createdAt: createdAt.toUtc(),
    );

    final metadata = await connection.getCollection(
      DatabaseCollections.mediaMetadata,
    );
    await metadata.insertOne(record.toDocument());
    return record;
  }

  @override
  Future<MediaRecord?> findMediaById(String mediaId) async {
    final metadata = await connection.getCollection(
      DatabaseCollections.mediaMetadata,
    );
    final doc = await metadata.findOne(where.eq('mediaId', mediaId));
    if (doc == null) return null;
    return MediaRecord.fromDocument(doc);
  }

  @override
  Future<MediaStreamPayload?> readMediaStream(String mediaId) async {
    final record = await findMediaById(mediaId);
    if (record == null) return null;

    final bucket = gridFsService.bucket;
    final selector = ObjectId.isValidHexId(record.gridFsFileId)
        ? where.id(ObjectId.fromHexString(record.gridFsFileId))
        : where.eq('metadata.mediaId', mediaId);
    final gridOut = await bucket.findOne(selector);
    if (gridOut == null) return null;

    final builder = BytesBuilder(copy: false);
    final chunks = await bucket.chunks
        .find(where.eq('files_id', gridOut.id).sortBy('n'))
        .toList();
    for (final chunk in chunks) {
      final rawData = chunk['data'];
      if (rawData is BsonBinary) {
        builder.add(rawData.byteList);
      }
    }

    return MediaStreamPayload(record: record, bytes: builder.takeBytes());
  }

  @override
  Future<MediaChunkedStream?> openMediaStream(
    String mediaId, {
    MediaByteRange? range,
  }) async {
    final record = await findMediaById(mediaId);
    if (record == null) return null;

    final bucket = gridFsService.bucket;
    final selector = ObjectId.isValidHexId(record.gridFsFileId)
        ? where.id(ObjectId.fromHexString(record.gridFsFileId))
        : where.eq('metadata.mediaId', mediaId);
    final gridOut = await bucket.findOne(selector);
    if (gridOut == null) return null;

    final rawLength = gridOut.length;
    final int totalLength = rawLength is num && rawLength > 0
        ? rawLength.toInt()
        : record.sizeBytes;
    final rawChunkSize = gridOut.chunkSize;
    final int chunkSize = rawChunkSize is num && rawChunkSize > 0
        ? rawChunkSize.toInt()
        : gridFsService.config.chunkSizeBytes;
    final effectiveStart = range?.start ?? 0;
    final effectiveEnd = range?.end ?? (totalLength > 0 ? totalLength - 1 : -1);

    final stream = _streamGridFsRange(
      bucket: bucket,
      filesId: gridOut.id,
      chunkSize: chunkSize,
      start: effectiveStart,
      end: effectiveEnd,
    );

    return MediaChunkedStream(
      record: record,
      stream: stream,
      totalLength: totalLength,
      range: range,
    );
  }

  Stream<List<int>> _streamGridFsRange({
    required GridFS bucket,
    required dynamic filesId,
    required int chunkSize,
    required int start,
    required int end,
  }) async* {
    if (end < start || start < 0) return;

    final firstChunk = start ~/ chunkSize;
    final lastChunk = end ~/ chunkSize;
    final query = where
        .eq('files_id', filesId)
        .gte('n', firstChunk)
        .lte('n', lastChunk)
        .sortBy('n');

    await for (final chunk in bucket.chunks.find(query)) {
      final rawData = chunk['data'];
      if (rawData is! BsonBinary) continue;
      final bytes = rawData.byteList;
      if (bytes.isEmpty) continue;

      final chunkIndex = (chunk['n'] as num?)?.toInt() ?? firstChunk;
      final chunkStartByte = chunkIndex * chunkSize;
      final sliceStart = start > chunkStartByte ? start - chunkStartByte : 0;
      final chunkEndByte = chunkStartByte + bytes.length - 1;
      final sliceEndExclusive = end < chunkEndByte
          ? (end - chunkStartByte) + 1
          : bytes.length;

      if (sliceStart < 0 ||
          sliceStart >= bytes.length ||
          sliceEndExclusive <= sliceStart) {
        continue;
      }

      if (sliceStart == 0 && sliceEndExclusive == bytes.length) {
        yield bytes;
      } else {
        yield Uint8List.sublistView(bytes, sliceStart, sliceEndExclusive);
      }
    }
  }
}
