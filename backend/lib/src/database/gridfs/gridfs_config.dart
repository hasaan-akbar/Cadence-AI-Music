import '../../config/app_config.dart';

/// Configuration parameters for MongoDB GridFS media storage.
///
/// Verified against `mongo_dart` (`GridFS.defaultChunkSize` = 256 KiB).
class GridFsConfig {
  const GridFsConfig({
    this.bucketName = 'cadence_media',
    this.chunkSizeBytes = 256 * 1024,
    this.maxUploadBytes = 50 * 1024 * 1024,
    this.allowedMimeTypes = defaultAllowedMimeTypes,
  });

  factory GridFsConfig.fromAppConfig(AppConfig config) {
    return GridFsConfig(bucketName: config.gridFsBucketName);
  }

  static const Set<String> defaultAllowedMimeTypes = <String>{
    'audio/mpeg',
    'audio/mp4',
    'audio/aac',
    'audio/flac',
    'audio/wav',
    'audio/ogg',
    'image/jpeg',
    'image/png',
    'image/webp',
  };

  final String bucketName;
  final int chunkSizeBytes;
  final int maxUploadBytes;
  final Set<String> allowedMimeTypes;
}
