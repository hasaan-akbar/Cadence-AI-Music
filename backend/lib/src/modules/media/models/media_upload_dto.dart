import 'dart:convert';
import 'dart:typed_data';

import '../../../database/gridfs/gridfs_config.dart';
import '../../../shared/exceptions/api_exception.dart';

/// Validated payload for `POST /api/v1/media/upload` (MongoDB GridFS).
class MediaUploadDto {
  const MediaUploadDto({
    required this.fileName,
    required this.mimeType,
    required this.bytes,
    required this.purpose,
  });

  static const Set<String> allowedImageMimeTypes = <String>{
    'image/jpeg',
    'image/png',
    'image/webp',
  };

  static const int maxCoverBytes = 5 * 1024 * 1024; // 5 MiB for artwork covers

  final String fileName;
  final String mimeType;
  final Uint8List bytes;
  final String purpose;

  factory MediaUploadDto.fromJson(
    Map<String, dynamic> json, {
    GridFsConfig config = const GridFsConfig(),
  }) {
    final rawName = (json['fileName'] ?? json['filename'])?.toString().trim();
    final fileName = (rawName != null && rawName.isNotEmpty)
        ? rawName
        : 'cover_artwork.png';
    if (fileName.length > 180) {
      throw const BadRequestException(
        'fileName must be 180 characters or fewer.',
      );
    }

    final mimeType =
        (json['mimeType'] ?? json['contentType'])
            ?.toString()
            .trim()
            .toLowerCase() ??
        '';
    if (mimeType.isEmpty || !config.allowedMimeTypes.contains(mimeType)) {
      throw BadRequestException(
        'Unsupported mimeType "$mimeType". Allowed types include image/jpeg, image/png, image/webp.',
      );
    }

    final rawPurpose =
        (json['purpose']?.toString().trim().toLowerCase() ?? 'playlist_cover');
    final isImagePurpose =
        rawPurpose == 'playlist_cover' || rawPurpose == 'profile_avatar';
    if (isImagePurpose && !allowedImageMimeTypes.contains(mimeType)) {
      throw BadRequestException(
        rawPurpose == 'profile_avatar'
            ? 'Profile avatar image must be image/jpeg, image/png, or image/webp.'
            : 'Playlist cover artwork must be image/jpeg, image/png, or image/webp.',
      );
    }

    final rawBase64 = json['dataBase64']?.toString().trim() ?? '';
    if (rawBase64.isEmpty) {
      throw const BadRequestException('dataBase64 is required.');
    }

    final Uint8List bytes;
    try {
      bytes = base64Decode(rawBase64);
    } on FormatException {
      throw const BadRequestException('dataBase64 must be valid base64 data.');
    }

    final maxAllowed = isImagePurpose ? maxCoverBytes : config.maxUploadBytes;
    if (bytes.isEmpty || bytes.length > maxAllowed) {
      throw BadRequestException(
        'Media size must be between 1 byte and ${maxAllowed ~/ (1024 * 1024)} MB.',
      );
    }

    return MediaUploadDto(
      fileName: fileName,
      mimeType: mimeType,
      bytes: bytes,
      purpose: rawPurpose,
    );
  }
}
