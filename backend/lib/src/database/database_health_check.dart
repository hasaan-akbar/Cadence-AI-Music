import 'mongo_connection.dart';

/// Result of a MongoDB connectivity health probe.
class DatabaseHealthStatus {
  const DatabaseHealthStatus({
    required this.healthy,
    required this.latencyMs,
    this.error,
  });

  final bool healthy;
  final int latencyMs;
  final String? error;

  Map<String, Object?> toJson() => <String, Object?>{
    'healthy': healthy,
    'latencyMs': latencyMs,
    if (error != null) 'error': error,
  };
}

/// Verifies MongoDB reachability using the native `ping` command.
class DatabaseHealthCheck {
  const DatabaseHealthCheck(this.connection);

  final MongoConnection connection;

  Future<DatabaseHealthStatus> check() async {
    final stopwatch = Stopwatch()..start();
    try {
      if (!connection.isConnected) {
        await connection.ensureConnected();
      }
      if (!connection.isConnected) {
        stopwatch.stop();
        return DatabaseHealthStatus(
          healthy: false,
          latencyMs: stopwatch.elapsedMilliseconds,
          error: 'Database connection is not open.',
        );
      }

      final result = await connection.db.pingCommand();
      stopwatch.stop();
      final ok = result['ok'] == 1 || result['ok'] == 1.0;
      return DatabaseHealthStatus(
        healthy: ok,
        latencyMs: stopwatch.elapsedMilliseconds,
        error: ok ? null : 'MongoDB ping returned non-ok status.',
      );
    } catch (_) {
      stopwatch.stop();
      return DatabaseHealthStatus(
        healthy: false,
        latencyMs: stopwatch.elapsedMilliseconds,
        error: 'Database connectivity check failed.',
      );
    }
  }
}
