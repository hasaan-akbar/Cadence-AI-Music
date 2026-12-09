import 'package:mongo_dart/mongo_dart.dart';

import '../mongo_connection.dart';
import 'gridfs_config.dart';

/// Structural wrapper around `mongo_dart`'s native [GridFS] bucket.
///
/// Verified with `mongo_dart` 0.10.x: native `GridFS`, `GridIn`, `GridOut`,
/// and `GridFSFile` classes are built directly into `mongo_dart`.
/// Full upload, streaming, and deletion workflows will be implemented in the
/// Media module phase.
class GridFsService {
  const GridFsService({
    required this.connection,
    this.config = const GridFsConfig(),
  });

  final MongoConnection connection;
  final GridFsConfig config;

  /// Returns a [GridFS] bucket handle backed by the active MongoDB connection.
  GridFS get bucket => GridFS(connection.db, config.bucketName);

  /// Validates whether [mimeType] and [sizeBytes] comply with [config].
  bool isAllowedUpload({required String mimeType, required int sizeBytes}) {
    if (sizeBytes <= 0 || sizeBytes > config.maxUploadBytes) {
      return false;
    }
    return config.allowedMimeTypes.contains(mimeType.toLowerCase().trim());
  }
}
