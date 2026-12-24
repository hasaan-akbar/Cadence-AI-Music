import 'dart:math';
import 'dart:typed_data';

import '../../../database/gridfs/gridfs_config.dart';
import '../../../security/input_guard.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../models/media_record_model.dart';
import '../models/media_upload_dto.dart';
import '../repositories/media_repository.dart';

/// Business logic for authenticated media upload and GridFS streaming.
class MediaService {
  MediaService(
    this._repository, {
    this.config = const GridFsConfig(),
    Random? random,
  }) : _random = random ?? Random.secure();

  final MediaRepository _repository;
  final GridFsConfig config;
  final Random _random;

  Future<Map<String, Object?>> uploadMedia({
    required String ownerId,
    required MediaUploadDto dto,
  }) async {
    final record = await _repository.storeMedia(
      mediaId: _generateMediaId(),
      ownerId: ownerId,
      fileName: dto.fileName,
      mimeType: dto.mimeType,
      purpose: dto.purpose,
      bytes: dto.bytes,
      createdAt: DateTime.now().toUtc(),
    );
    return record.toApiJson();
  }

  Future<MediaRecord> getMediaRecord(String mediaId) async {
    final normalized = InputGuard.requireIdentifier(mediaId, name: 'mediaId');
    final record = await _repository.findMediaById(normalized);
    if (record == null) {
      throw const NotFoundException('Media file not found.');
    }
    return record;
  }

  Future<MediaStreamPayload> getMediaStream(String mediaId) async {
    final normalized = InputGuard.requireIdentifier(mediaId, name: 'mediaId');
    final payload = await _repository.readMediaStream(normalized);
    if (payload == null) {
      throw const NotFoundException('Media file not found.');
    }
    return payload;
  }

  /// Opens a chunked media stream (optionally restricted to [range]) without
  /// loading full GridFS files into memory when backed by [ChunkedMediaRepository].
  Future<MediaChunkedStream> openMediaStream(
    String mediaId, {
    MediaByteRange? range,
  }) async {
    final normalized = InputGuard.requireIdentifier(mediaId, name: 'mediaId');
    final repo = _repository;
    if (repo is ChunkedMediaRepository) {
      final chunked = await repo.openMediaStream(normalized, range: range);
      if (chunked == null) {
        throw const NotFoundException('Media file not found.');
      }
      return chunked;
    }

    final payload = await _repository.readMediaStream(normalized);
    if (payload == null) {
      throw const NotFoundException('Media file not found.');
    }
    final bytes = payload.bytes;
    final view = range == null
        ? bytes
        : Uint8List.sublistView(bytes, range.start, range.end + 1);
    return MediaChunkedStream(
      record: payload.record,
      stream: Stream<List<int>>.value(view),
      totalLength: bytes.length,
      range: range,
    );
  }

  String _generateMediaId() {
    final buffer = StringBuffer('med_');
    for (var i = 0; i < 8; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
