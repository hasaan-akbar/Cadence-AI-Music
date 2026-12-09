import '../models/splash_state.dart';
import '../services/splash_service.dart';

/// Coordinates lightweight startup diagnostics for the splash flow.
class SplashRepository {
  SplashRepository({SplashService? service})
    : _service = service ?? SplashService();

  final SplashService _service;

  Future<BackendHealthSnapshot> checkBackendAvailability() {
    return _service.checkBackendHealth();
  }
}
