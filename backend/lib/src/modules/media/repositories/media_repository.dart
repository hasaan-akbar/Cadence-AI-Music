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

/// MongoDB GridFS implementation storing binary chunks in `cadence_media` and
/// structured descriptors in `media_metadata`.
class MongoGridFsMediaRepository implements MediaRepository {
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
}
