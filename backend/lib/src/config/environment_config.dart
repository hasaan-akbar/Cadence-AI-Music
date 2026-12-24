import 'dart:io';

import 'package:dotenv/dotenv.dart';

/// Loads and exposes backend environment variables from `.env` and the host
/// process environment without exposing secrets in logs.
class EnvironmentConfig {
  EnvironmentConfig._(this._dotEnv, this._platformEnv);

  /// Loads variables from [envFilePath] if present and merges them with
  /// [Platform.environment] (process environment takes precedence).
  ///
  /// When the host process explicitly sets `APP_ENV=production`, loading a
  /// local `.env` file is skipped by default so production runtimes cannot
  /// accidentally fall back to local development credentials.
  factory EnvironmentConfig.load({
    String envFilePath = '.env',
    bool includePlatformEnvironment = true,
    bool allowDotEnvInProduction = false,
  }) {
    final platformEnv = includePlatformEnvironment
        ? Platform.environment
        : const <String, String>{};
    final platformIsProduction =
        platformEnv['APP_ENV']?.trim().toLowerCase() == 'production';
    final dotEnv = DotEnv(
      includePlatformEnvironment: includePlatformEnvironment,
      quiet: true,
    );
    final shouldLoadDotEnv =
        (!platformIsProduction || allowDotEnvInProduction) &&
        File(envFilePath).existsSync();
    if (shouldLoadDotEnv) {
      dotEnv.load(<String>[envFilePath]);
    }
    return EnvironmentConfig._(dotEnv, platformEnv);
  }

  /// Creates an in-memory [EnvironmentConfig] for testing.
  factory EnvironmentConfig.fromMap(Map<String, String> values) {
    final dotEnv = DotEnv(includePlatformEnvironment: false, quiet: true);
    return EnvironmentConfig._(
      dotEnv,
      Map<String, String>.unmodifiable(values),
    );
  }

  final DotEnv _dotEnv;
  final Map<String, String> _platformEnv;

  String? getOptional(String key) {
    final fromPlatform = _platformEnv[key]?.trim();
    if (fromPlatform != null && fromPlatform.isNotEmpty) {
      return fromPlatform;
    }
    final fromDotEnv = _dotEnv[key]?.trim();
    if (fromDotEnv != null && fromDotEnv.isNotEmpty) {
      return fromDotEnv;
    }
    return null;
  }

  String getString(String key, {required String defaultValue}) {
    return getOptional(key) ?? defaultValue;
  }

  int getInt(String key, {required int defaultValue}) {
    final raw = getOptional(key);
    if (raw == null) return defaultValue;
    return int.tryParse(raw) ?? defaultValue;
  }

  String getRequired(String key) {
    final value = getOptional(key);
    if (value == null) {
      throw StateError('Missing required environment variable: $key');
    }
    return value;
  }

  String get appEnv => getString('APP_ENV', defaultValue: 'development');

  bool get isProduction => appEnv.toLowerCase() == 'production';

  bool get isDevelopment => appEnv.toLowerCase() == 'development';
}
