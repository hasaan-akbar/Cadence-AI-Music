import '../config/app_environment.dart';

/// Centralized API configuration constants for the Cadence AI Dart backend.
///
/// Uses [AppEnvironmentConfig] so development and production environments stay
/// cleanly separated without hardcoded local LAN IP addresses:
///
/// - Production (`CADENCE_ENV=production`, default for `--release`):
///   Uses `CADENCE_API_BASE_URL` or `CADENCE_PROD_API_BASE_URL` and enforces HTTPS.
/// - Development (`CADENCE_ENV=development`, default for debug/profile):
///   Uses `CADENCE_API_BASE_URL` or `CADENCE_DEV_API_BASE_URL` (`http://127.0.0.1:8080`).
abstract final class ApiConstants {
  /// Resolved backend base URL (without trailing slash or `/api/v1`).
  static String get baseUrl => AppEnvironmentConfig.apiBaseUrl;

  /// Active deployment environment (`development` or `production`).
  static AppEnvironment get environment => AppEnvironmentConfig.current;

  /// Whether strict HTTPS + non-private-host transport enforcement is active.
  static bool get enforceHttps => AppEnvironmentConfig.isProduction;

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const String contentTypeJson = 'application/json';
  static const String acceptHeader = 'Accept';
  static const String authorizationHeader = 'Authorization';
}
