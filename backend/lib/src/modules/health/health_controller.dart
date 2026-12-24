import 'package:shelf/shelf.dart';

import '../../config/app_config.dart';
import '../../database/database_health_check.dart';
import '../../shared/responses/api_response.dart';

/// Handles service and database health-check endpoints.
class HealthController {
  const HealthController({
    required this.config,
    this.databaseHealthCheck,
    this.serviceAvailabilityProvider,
  });

  final AppConfig config;
  final DatabaseHealthCheck? databaseHealthCheck;

  /// Optional callback returning sanitized external dependency availability
  /// (configuration flags + circuit breaker states; never URLs or secrets).
  final Map<String, Object?> Function()? serviceAvailabilityProvider;

  /// Liveness: confirms the process is serving requests. No database I/O so a
  /// transient Atlas blip never makes the platform restart a healthy process.
  Future<Response> getLiveness(Request request) async {
    return ApiResponse.ok(<String, Object?>{
      'service': 'cadence_ai_backend',
      'status': 'ok',
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Readiness: 200 when MongoDB answers `ping`, otherwise 503. Only a boolean
  /// status is exposed; no hosts, URIs, or driver errors.
  Future<Response> getReadiness(Request request) async {
    final check = databaseHealthCheck;
    final healthy = check == null ? false : (await check.check()).healthy;
    final body = <String, Object?>{
      'service': 'cadence_ai_backend',
      'status': healthy ? 'ready' : 'not_ready',
      'database': healthy ? 'up' : 'down',
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    };
    if (healthy) return ApiResponse.ok(body);
    return ApiResponse.error(
      statusCode: 503,
      code: 'not_ready',
      message: 'Service is not ready.',
      retryable: true,
      details: body,
    );
  }

  Future<Response> getHealth(Request request) async {
    final dbStatus = databaseHealthCheck != null
        ? await databaseHealthCheck!.check()
        : null;

    final services = serviceAvailabilityProvider?.call();
    return ApiResponse.ok(<String, Object?>{
      'service': 'cadence_ai_backend',
      'status': dbStatus == null || dbStatus.healthy ? 'ok' : 'degraded',
      'environment': config.environment,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      if (dbStatus != null) 'database': dbStatus.toJson(),
      if (services != null && services.isNotEmpty) 'services': services,
    });
  }
}
