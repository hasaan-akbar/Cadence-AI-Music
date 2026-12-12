import 'dart:math';

import '../../../database/gridfs/gridfs_config.dart';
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

  Future<MediaStreamPayload> getMediaStream(String mediaId) async {
    final normalized = mediaId.trim();
    if (normalized.isEmpty) {
      throw const BadRequestException('mediaId is required.');
    }
    final payload = await _repository.readMediaStream(normalized);
    if (payload == null) {
      throw const NotFoundException('Media file not found.');
    }
    return payload;
  }

  String _generateMediaId() {
    final buffer = StringBuffer('med_');
    for (var i = 0; i < 8; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
