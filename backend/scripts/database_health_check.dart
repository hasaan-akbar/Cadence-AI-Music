import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';

/// CLI script to verify MongoDB connectivity and ping latency.
Future<void> main() async {
  final env = EnvironmentConfig.load();
  final config = AppConfig.fromEnvironment(env);
  final connection = MongoConnection.fromConfig(config);

  try {
    await connection.connect();
    final status = await DatabaseHealthCheck(connection).check();
    print(
      'MongoDB health check (${config.resolvedMongoDatabase}): '
      'healthy=${status.healthy}, latency=${status.latencyMs}ms'
      '${status.error != null ? ', error=${status.error}' : ''}',
    );
    if (!status.healthy) {
      exitCode = 1;
    }
  } catch (e) {
    stderr.writeln('MongoDB health check failed: $e');
    exitCode = 1;
  } finally {
    await connection.close();
  }
}
