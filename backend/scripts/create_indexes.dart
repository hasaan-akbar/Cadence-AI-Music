import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';

/// CLI script to idempotently create all declared MongoDB and GridFS indexes.
Future<void> main() async {
  final env = EnvironmentConfig.load();
  final config = AppConfig.fromEnvironment(env);
  final connection = MongoConnection.fromConfig(config);

  try {
    await connection.connect();
    final indexes = DatabaseIndexes(
      connection: connection,
      gridFsBucketName: config.gridFsBucketName,
    );
    await indexes.ensureIndexes();
    print(
      'Successfully ensured ${indexes.definitions.length} indexes in '
      'database "${config.resolvedMongoDatabase}".',
    );
  } catch (e) {
    stderr.writeln('Failed to create MongoDB indexes: $e');
    exitCode = 1;
  } finally {
    await connection.close();
  }
}
