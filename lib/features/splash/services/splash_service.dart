import 'dart:async';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../models/splash_state.dart';

/// Performs a lightweight, non-blocking backend health check during startup.
class SplashService {
  SplashService({
    ApiClient? apiClient,
    this.healthCheckTimeout = const Duration(milliseconds: 4000),
  }) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;
  final Duration healthCheckTimeout;

  /// Probes `GET /api/v1/health` with a strict timeout so startup is never
  /// blocked when the device is offline or the backend is unreachable.
  Future<BackendHealthSnapshot> checkBackendHealth() async {
    try {
      final payload = await _apiClient
          .get(ApiEndpoints.backendHealth)
          .timeout(healthCheckTimeout);
      final data = payload['data'];
      final status = data is Map<String, dynamic>
          ? data['status'] as String?
          : null;
      return BackendHealthSnapshot(isReachable: true, status: status ?? 'ok');
    } on TimeoutException {
      return const BackendHealthSnapshot(
        isReachable: false,
        errorMessage: 'Backend health check timed out.',
      );
    } catch (e) {
      return BackendHealthSnapshot(
        isReachable: false,
        errorMessage: e.toString(),
      );
    }
  }
}
