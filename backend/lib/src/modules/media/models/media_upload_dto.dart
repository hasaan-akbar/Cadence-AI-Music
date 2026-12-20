import 'dart:convert';
import 'dart:typed_data';

import '../../../database/gridfs/gridfs_config.dart';
import '../../../security/file_signature.dart';
import '../../../shared/exceptions/api_exception.dart';

/// Validated payload for `POST /api/v1/media/upload` (MongoDB GridFS).
///
/// Untrusted-input defenses: strict purpose/MIME allowlists, pre-decode size
/// bound, real format verification via magic bytes, and file-name
/// sanitization (no directories, traversal, or control characters).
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

  static const Set<String> allowedPurposes = <String>{
    'playlist_cover',
    'profile_avatar',
    'general',
    'lyrics_audio',
    'studio_source',
  };

  static const int maxCoverBytes = 5 * 1024 * 1024; // 5 MiB for artwork covers

  final String fileName;
  final String mimeType;
  final Uint8List bytes;
  final String purpose;

  /// `true` when [purpose] holds publicly viewable artwork (avatars / covers).
  static bool isPublicImagePurpose(String purpose) =>
      purpose == 'playlist_cover' || purpose == 'profile_avatar';

  factory MediaUploadDto.fromJson(
    Map<String, dynamic> json, {
    GridFsConfig config = const GridFsConfig(),
  }) {
    final rawName = (json['fileName'] ?? json['filename'])?.toString().trim();
    if (rawName != null && rawName.length > 180) {
      throw const BadRequestException(
        'fileName must be 180 characters or fewer.',
      );
    }
    final fileName = FileSignature.sanitizeFileName(
      (rawName != null && rawName.isNotEmpty) ? rawName : 'cover_artwork.png',
      fallback: 'upload',
    );

    final mimeType =
        (json['mimeType'] ?? json['contentType'])
            ?.toString()
            .trim()
            .toLowerCase() ??
        '';
    if (mimeType.isEmpty || !config.allowedMimeTypes.contains(mimeType)) {
      throw const BadRequestException(
        'Unsupported mimeType. Allowed types include image/jpeg, image/png, image/webp.',
      );
    }

    final rawPurpose =
        (json['purpose']?.toString().trim().toLowerCase() ?? 'playlist_cover');
    if (!allowedPurposes.contains(rawPurpose)) {
      throw const BadRequestException('Unsupported media purpose.');
    }
    final isImagePurpose = isPublicImagePurpose(rawPurpose);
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

    final maxAllowed = isImagePurpose ? maxCoverBytes : config.maxUploadBytes;
    // Bound decoded size from the encoded length BEFORE allocating the buffer.
    if (rawBase64.length > ((maxAllowed * 4) ~/ 3) + 8) {
      throw BadRequestException(
        'Media size must be between 1 byte and ${maxAllowed ~/ (1024 * 1024)} MB.',
      );
    }

    final Uint8List bytes;
    try {
      bytes = base64Decode(rawBase64);
    } on FormatException {
      throw const BadRequestException('dataBase64 must be valid base64 data.');
    }

    if (bytes.isEmpty || bytes.length > maxAllowed) {
      throw BadRequestException(
        'Media size must be between 1 byte and ${maxAllowed ~/ (1024 * 1024)} MB.',
      );
    }

    if (!FileSignature.matchesMimeType(bytes, mimeType)) {
      throw const BadRequestException(
        'File contents do not match the declared media type.',
        code: 'file_signature_mismatch',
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
