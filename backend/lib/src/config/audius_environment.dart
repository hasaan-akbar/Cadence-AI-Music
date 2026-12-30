import 'environment_config.dart';

/// Environment configuration loader for the official Audius REST API v1
/// (`https://api.audius.co/v1`).
///
/// Reads credentials exclusively from the backend `.env` file or process
/// environment via [EnvironmentConfig] and never exposes secrets in logs or
/// client responses. Read-only catalog operations use `x-api-key` and do not
/// require a Bearer Token.
class AudiusEnvironment {
  const AudiusEnvironment({
    required this.apiKey,
    this.apiBaseUrl = defaultApiBaseUrl,
    this.timeoutSeconds = defaultTimeoutSeconds,
  });

  static const String apiKeyEnvKey = 'AUDIUS_API_KEY';
  static const String apiBaseUrlEnvKey = 'AUDIUS_API_BASE_URL';
  static const String timeoutSecondsEnvKey = 'AUDIUS_TIMEOUT_SECONDS';

  static const String defaultApiBaseUrl = 'https://api.audius.co/v1';
  static const int defaultTimeoutSeconds = 12;

  /// Loads Audius configuration from an existing [EnvironmentConfig] instance.
  factory AudiusEnvironment.fromEnvironment(EnvironmentConfig env) {
    final rawBaseUrl = env
        .getString(apiBaseUrlEnvKey, defaultValue: defaultApiBaseUrl)
        .trim();
    final normalizedBaseUrl = rawBaseUrl.endsWith('/')
        ? rawBaseUrl.substring(0, rawBaseUrl.length - 1)
        : rawBaseUrl;
    final timeout = env.getInt(
      timeoutSecondsEnvKey,
      defaultValue: defaultTimeoutSeconds,
    );

    return AudiusEnvironment(
      apiKey: env.getString(apiKeyEnvKey, defaultValue: '').trim(),
      apiBaseUrl: normalizedBaseUrl.isEmpty
          ? defaultApiBaseUrl
          : normalizedBaseUrl,
      timeoutSeconds: timeout.clamp(3, 30),
    );
  }

  /// Loads Audius configuration directly from `.env` and process environment.
  factory AudiusEnvironment.load({
    String envFilePath = '.env',
    bool includePlatformEnvironment = true,
  }) {
    return AudiusEnvironment.fromEnvironment(
      EnvironmentConfig.load(
        envFilePath: envFilePath,
        includePlatformEnvironment: includePlatformEnvironment,
      ),
    );
  }

  final String apiKey;
  final String apiBaseUrl;
  final int timeoutSeconds;

  bool get isConfigured => apiKey.isNotEmpty;

  Duration get requestTimeout => Duration(seconds: timeoutSeconds);

  /// Validates Audius configuration during backend startup.
  ///
  /// Throws a [StateError] without revealing credential values when required
  /// configuration is missing, uses a placeholder in production, or is malformed.
  void validate({bool isProduction = false}) {
    if (apiKey.isEmpty) {
      throw StateError(
        'Missing required environment variable: $apiKeyEnvKey. '
        'Configure it in the backend .env file or host environment.',
      );
    }
    if (isProduction) {
      final lowerKey = apiKey.toLowerCase();
      const placeholders = <String>[
        'your_api_key',
        'replace_with',
        'replace-with',
        'changeme',
        'placeholder',
      ];
      if (placeholders.any(lowerKey.contains)) {
        throw StateError(
          '$apiKeyEnvKey must not use a template placeholder value in production.',
        );
      }
    }
    final parsedUri = Uri.tryParse(apiBaseUrl);
    if (parsedUri == null ||
        !parsedUri.hasScheme ||
        (parsedUri.scheme != 'https' && parsedUri.scheme != 'http') ||
        parsedUri.host.trim().isEmpty) {
      throw StateError('Invalid $apiBaseUrlEnvKey configured for Audius API.');
    }
    if (isProduction) {
      final host = parsedUri.host.toLowerCase();
      if (parsedUri.scheme != 'https' ||
          host == 'localhost' ||
          host == '127.0.0.1' ||
          host == '::1' ||
          host == '0.0.0.0') {
        throw StateError(
          '$apiBaseUrlEnvKey must use a non-local HTTPS URL in production.',
        );
      }
    }
  }
}
