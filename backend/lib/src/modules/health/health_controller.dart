import 'package:shelf/shelf.dart';

import '../../config/app_config.dart';
import '../../database/database_health_check.dart';
import '../../shared/responses/api_response.dart';

/// Handles service and database health-check endpoints.
class HealthController {
  const HealthController({required this.config, this.databaseHealthCheck});

  final AppConfig config;
  final DatabaseHealthCheck? databaseHealthCheck;

  Future<Response> getHealth(Request request) async {
    final dbStatus = databaseHealthCheck != null
        ? await databaseHealthCheck!.check()
        : null;

    return ApiResponse.ok(<String, Object?>{
      'service': 'cadence_ai_backend',
      'status': dbStatus == null || dbStatus.healthy ? 'ok' : 'degraded',
      'environment': config.environment,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      if (dbStatus != null) 'database': dbStatus.toJson(),
    });
  }
}
