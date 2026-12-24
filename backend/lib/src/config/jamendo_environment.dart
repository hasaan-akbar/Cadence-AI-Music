import 'environment_config.dart';

/// Environment configuration loader for external music provider integrations
/// (Jamendo API v3.0).
///
/// Reads credentials exclusively from the backend `.env` file or process
/// environment via [EnvironmentConfig] and never exposes secrets in logs or
/// client responses.
class JamendoEnvironment {
  const JamendoEnvironment({
    required this.clientId,
    this.apiBaseUrl = defaultApiBaseUrl,
    this.timeoutSeconds = defaultTimeoutSeconds,
  });

  static const String clientIdEnvKey = 'JAMENDO_CLIENT_ID';
  static const String apiBaseUrlEnvKey = 'JAMENDO_API_BASE_URL';
  static const String timeoutSecondsEnvKey = 'JAMENDO_TIMEOUT_SECONDS';

  static const String defaultApiBaseUrl = 'https://api.jamendo.com/v3.0';
  static const int defaultTimeoutSeconds = 12;

  /// Loads Jamendo configuration from an existing [EnvironmentConfig] instance.
  factory JamendoEnvironment.fromEnvironment(EnvironmentConfig env) {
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

    return JamendoEnvironment(
      clientId: env.getString(clientIdEnvKey, defaultValue: '').trim(),
      apiBaseUrl: normalizedBaseUrl.isEmpty
          ? defaultApiBaseUrl
          : normalizedBaseUrl,
      timeoutSeconds: timeout.clamp(3, 30),
    );
  }

  /// Loads Jamendo configuration directly from `.env` and process environment.
  factory JamendoEnvironment.load({
    String envFilePath = '.env',
    bool includePlatformEnvironment = true,
  }) {
    return JamendoEnvironment.fromEnvironment(
      EnvironmentConfig.load(
        envFilePath: envFilePath,
        includePlatformEnvironment: includePlatformEnvironment,
      ),
    );
  }

  final String clientId;
  final String apiBaseUrl;
  final int timeoutSeconds;

  bool get isConfigured => clientId.isNotEmpty;

  Duration get requestTimeout => Duration(seconds: timeoutSeconds);

  /// Validates required Jamendo configuration during backend startup.
  ///
  /// Throws a [StateError] without revealing credential values when required
  /// configuration is missing, uses a placeholder in production, or is malformed.
  void validate({bool isProduction = false}) {
    if (clientId.isEmpty) {
      throw StateError(
        'Missing required environment variable: $clientIdEnvKey. '
        'Configure it in the backend .env file or host environment.',
      );
    }
    if (isProduction) {
      final lowerId = clientId.toLowerCase();
      const placeholders = <String>[
        'your_client_id',
        'replace_with',
        'replace-with',
        'changeme',
        'placeholder',
      ];
      if (placeholders.any(lowerId.contains)) {
        throw StateError(
          '$clientIdEnvKey must not use a template placeholder value in production.',
        );
      }
    }
    final parsedUri = Uri.tryParse(apiBaseUrl);
    if (parsedUri == null ||
        !parsedUri.hasScheme ||
        (parsedUri.scheme != 'https' && parsedUri.scheme != 'http') ||
        parsedUri.host.trim().isEmpty) {
      throw StateError(
        'Invalid $apiBaseUrlEnvKey configured for Jamendo API.',
      );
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
