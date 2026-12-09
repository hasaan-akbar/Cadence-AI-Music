import 'dart:io';

import 'package:dotenv/dotenv.dart';

/// Loads and exposes backend environment variables from `.env` and the host
/// process environment without exposing secrets in logs.
class EnvironmentConfig {
  EnvironmentConfig._(this._dotEnv, this._platformEnv);

  /// Loads variables from [envFilePath] if present and merges them with
  /// [Platform.environment] (process environment takes precedence).
  factory EnvironmentConfig.load({
    String envFilePath = '.env',
    bool includePlatformEnvironment = true,
  }) {
    final dotEnv = DotEnv(
      includePlatformEnvironment: includePlatformEnvironment,
      quiet: true,
    );
    if (File(envFilePath).existsSync()) {
      dotEnv.load(<String>[envFilePath]);
    }
    return EnvironmentConfig._(
      dotEnv,
      includePlatformEnvironment
          ? Platform.environment
          : const <String, String>{},
    );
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
