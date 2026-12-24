import 'package:flutter/foundation.dart' show kReleaseMode;

/// Deployment environment for the Cadence AI Flutter application.
enum AppEnvironment {
  development,
  production;

  bool get isProduction => this == AppEnvironment.production;
  bool get isDevelopment => this == AppEnvironment.development;

  static AppEnvironment parse(
    String raw, {
    required bool fallbackToProduction,
  }) {
    final normalized = raw.trim().toLowerCase();
    if (normalized == 'production' || normalized == 'prod') {
      return AppEnvironment.production;
    }
    if (normalized == 'development' ||
        normalized == 'dev' ||
        normalized == 'local') {
      return AppEnvironment.development;
    }
    return fallbackToProduction
        ? AppEnvironment.production
        : AppEnvironment.development;
  }
}

/// Centralized environment and API base URL configuration for Cadence AI.
///
/// Supports separate `development` and `production` environments via compile-time
/// `--dart-define` flags so no local IP addresses or secrets are ever hardcoded:
///
/// - Production build (HTTPS enforced):
///   `flutter build apk --release --dart-define=CADENCE_ENV=production --dart-define=CADENCE_API_BASE_URL=https://api.example.com`
/// - Local development (`adb reverse tcp:8080 tcp:8080` / emulator / desktop):
///   `flutter run --dart-define=CADENCE_ENV=development`
abstract final class AppEnvironmentConfig {
  static const String _rawEnv = String.fromEnvironment('CADENCE_ENV');
  static const String _explicitApiBaseUrl = String.fromEnvironment(
    'CADENCE_API_BASE_URL',
  );
  static const String _productionApiBaseUrl = String.fromEnvironment(
    'CADENCE_PROD_API_BASE_URL',
    defaultValue: 'https://cadence-ai-music.onrender.com',
  );
  static const String _developmentApiBaseUrl = String.fromEnvironment(
    'CADENCE_DEV_API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8080',
  );

  /// Active runtime environment. Defaults to [AppEnvironment.production] in
  /// release builds and [AppEnvironment.development] in debug/profile builds.
  static AppEnvironment get current =>
      AppEnvironment.parse(_rawEnv, fallbackToProduction: kReleaseMode);

  static bool get isProduction => current.isProduction;

  /// Resolved, normalized API base URL for the active environment.
  static String get apiBaseUrl => resolveBaseUrl(
    environment: current,
    explicitUrl: _explicitApiBaseUrl,
    productionUrl: _productionApiBaseUrl,
    developmentUrl: _developmentApiBaseUrl,
  );

  /// Non-local hostname suitable for DNS reachability probes.
  ///
  /// Uses the active API host when it is a public hostname, otherwise falls
  /// back to the configured production API host so local development
  /// (`127.0.0.1`) still checks external internet reachability accurately.
  static String get connectivityHost {
    final activeHost = Uri.tryParse(apiBaseUrl)?.host.trim() ?? '';
    if (activeHost.isNotEmpty && !isLocalOrPrivateHost(activeHost)) {
      return activeHost;
    }
    final prodHost = Uri.tryParse(_productionApiBaseUrl)?.host.trim() ?? '';
    return prodHost.isNotEmpty ? prodHost : 'cadence-ai-music.onrender.com';
  }

  /// Resolves and normalizes the backend base URL for [environment].
  static String resolveBaseUrl({
    required AppEnvironment environment,
    String explicitUrl = '',
    String productionUrl = _productionApiBaseUrl,
    String developmentUrl = _developmentApiBaseUrl,
  }) {
    final candidate = explicitUrl.trim().isNotEmpty
        ? explicitUrl.trim()
        : (environment.isProduction
              ? productionUrl.trim()
              : developmentUrl.trim());
    return normalizeBaseUrl(candidate);
  }

  /// Strips trailing slashes (and accidental trailing `/api/v1` duplication is
  /// handled in `ApiClient.buildUri`).
  static String normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  /// Validates [rawUrl] against environment transport rules.
  ///
  /// Returns `null` when valid, or a user-safe error message describing why the
  /// endpoint cannot be used. In production:
  /// - Requires `https://`.
  /// - Rejects loopback (`localhost`, `127.x.x.x`, `::1`) and private LAN IPs
  ///   (`10.x.x.x`, `192.168.x.x`, `172.16.x.x–172.31.x.x`).
  static String? validateBaseUrl(
    String rawUrl, {
    required AppEnvironment environment,
  }) {
    final normalized = normalizeBaseUrl(rawUrl);
    if (normalized.isEmpty) {
      return 'Backend API base URL is not configured.';
    }
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.hasScheme || uri.host.trim().isEmpty) {
      return 'Backend API base URL is invalid.';
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') {
      return 'Backend API base URL must use HTTPS or HTTP.';
    }
    if (environment.isProduction) {
      if (scheme != 'https') {
        return 'A secure HTTPS connection is required in production.';
      }
      if (isLocalOrPrivateHost(uri.host)) {
        return 'Local or private network addresses cannot be used in production.';
      }
    }
    return null;
  }

  /// Returns `true` if [host] is a loopback, `.local`, or RFC1918 private IP.
  static bool isLocalOrPrivateHost(String host) {
    final lower = host.trim().toLowerCase();
    if (lower.isEmpty ||
        lower == 'localhost' ||
        lower == '::1' ||
        lower == '0.0.0.0' ||
        lower.endsWith('.local')) {
      return true;
    }
    final parts = lower.split('.');
    if (parts.length == 4) {
      final a = int.tryParse(parts[0]);
      final b = int.tryParse(parts[1]);
      final c = int.tryParse(parts[2]);
      final d = int.tryParse(parts[3]);
      if (a != null && b != null && c != null && d != null) {
        if (a == 127 || a == 10 || a == 0) return true;
        if (a == 192 && b == 168) return true;
        if (a == 172 && b >= 16 && b <= 31) return true;
        if (a == 169 && b == 254) return true;
      }
    }
    return false;
  }
}
