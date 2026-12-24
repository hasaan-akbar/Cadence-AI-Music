import '../security/url_safety.dart';
import 'environment_config.dart';
import 'security_config.dart';

/// SMTP configuration for account verification and password recovery emails.
class EmailConfig {
  const EmailConfig({
    required this.host,
    required this.port,
    required this.username,
    required this.password,
    required this.fromAddress,
  });

  factory EmailConfig.fromEnvironment(EnvironmentConfig env) {
    return EmailConfig(
      host: env.getString('EMAIL_HOST', defaultValue: ''),
      port: env.getInt('EMAIL_PORT', defaultValue: 587),
      username: env.getString('EMAIL_USERNAME', defaultValue: ''),
      password: env.getString('EMAIL_PASSWORD', defaultValue: ''),
      fromAddress: env.getString('EMAIL_FROM', defaultValue: ''),
    );
  }

  final String host;
  final int port;
  final String username;
  final String password;
  final String fromAddress;

  bool get isConfigured => host.isNotEmpty && fromAddress.isNotEmpty;
}

/// Server-side AI provider / Python AI Agent configuration.
///
/// Credentials live strictly on the backend (SRS §4.4, NFR-SEC-04) and are
/// never returned in API responses or embedded in the Flutter client.
class AiProviderConfig {
  const AiProviderConfig({
    this.provider = 'auto',
    this.pythonAgentBaseUrl = '',
    this.pythonAgentServiceToken = '',
    this.apiBaseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.timeoutSeconds = 25,
    this.maxPromptLength = 1000,
    this.rateLimitPerMinute = 20,
    this.conversationHistoryLimit = 12,
    this.recommendationLimit = 6,
    this.personalizationEnabled = true,
  });

  factory AiProviderConfig.fromEnvironment(EnvironmentConfig env) {
    return AiProviderConfig(
      provider: env.getString('AI_PROVIDER', defaultValue: 'auto'),
      pythonAgentBaseUrl: env.getString('AI_AGENT_BASE_URL', defaultValue: ''),
      pythonAgentServiceToken: env.getString(
        'AI_AGENT_SERVICE_TOKEN',
        defaultValue: '',
      ),
      apiBaseUrl: env.getString('AI_API_BASE_URL', defaultValue: ''),
      apiKey: env.getString('AI_API_KEY', defaultValue: ''),
      model: env.getString('AI_MODEL', defaultValue: ''),
      timeoutSeconds: env.getInt(
        'AI_REQUEST_TIMEOUT_SECONDS',
        defaultValue: 25,
      ),
      maxPromptLength: env.getInt('AI_MAX_PROMPT_LENGTH', defaultValue: 1000),
      rateLimitPerMinute: env.getInt(
        'AI_RATE_LIMIT_PER_MINUTE',
        defaultValue: 20,
      ),
      conversationHistoryLimit: env
          .getInt('AI_CONVERSATION_HISTORY_LIMIT', defaultValue: 12)
          .clamp(1, 50),
      recommendationLimit: env
          .getInt('AI_RECOMMENDATION_LIMIT', defaultValue: 6)
          .clamp(1, 20),
      personalizationEnabled:
          env
              .getString('AI_PERSONALIZATION_ENABLED', defaultValue: 'true')
              .trim()
              .toLowerCase() !=
          'false',
    );
  }

  final String provider;
  final String pythonAgentBaseUrl;
  final String pythonAgentServiceToken;
  final String apiBaseUrl;
  final String apiKey;
  final String model;
  final int timeoutSeconds;
  final int maxPromptLength;
  final int rateLimitPerMinute;
  final int conversationHistoryLimit;
  final int recommendationLimit;
  final bool personalizationEnabled;

  bool get hasPythonAgent => pythonAgentBaseUrl.trim().isNotEmpty;

  bool get hasExternalLlm => apiKey.trim().isNotEmpty;

  /// Resolves the active provider mode without exposing any secret values.
  String get resolvedProvider {
    final normalized = provider.trim().toLowerCase();
    if (normalized == 'python_agent' && hasPythonAgent) return 'python_agent';
    if (normalized == 'gemini' && hasExternalLlm) return 'gemini';
    if (normalized == 'openai' && hasExternalLlm) return 'openai';
    if (normalized == 'catalog_assistant') return 'catalog_assistant';
    if (hasPythonAgent) return 'python_agent';
    if (hasExternalLlm) {
      if (model.toLowerCase().startsWith('gemini') ||
          apiBaseUrl.toLowerCase().contains('generativelanguage')) {
        return 'gemini';
      }
      return 'openai';
    }
    return 'catalog_assistant';
  }

  String get resolvedModel {
    if (model.trim().isNotEmpty) return model.trim();
    switch (resolvedProvider) {
      case 'gemini':
        return 'gemini-2.0-flash';
      case 'openai':
        return 'gpt-4o-mini';
      case 'python_agent':
        return 'cadence-python-agent';
      default:
        return 'cadence-catalog-v1';
    }
  }

  bool get isExternalConfigured => hasPythonAgent || hasExternalLlm;
}

/// Server-side configuration for the independent Python Lyrics Service
/// (`cadence_ai/python_lyrics_service`).
///
/// Credentials live strictly on the Dart Shelf backend and are never exposed
/// to Flutter clients or public API responses.
class LyricsServiceConfig {
  const LyricsServiceConfig({
    this.baseUrl = '',
    this.apiKey = '',
    this.timeoutSeconds = 12,
  });

  factory LyricsServiceConfig.fromEnvironment(EnvironmentConfig env) {
    final rawTimeout = env.getInt(
      'LYRICS_SERVICE_TIMEOUT_SECONDS',
      defaultValue: 12,
    );
    return LyricsServiceConfig(
      baseUrl: env.getString('LYRICS_SERVICE_BASE_URL', defaultValue: ''),
      apiKey: env.getString('LYRICS_SERVICE_API_KEY', defaultValue: ''),
      timeoutSeconds: rawTimeout.clamp(1, 60),
    );
  }

  final String baseUrl;
  final String apiKey;
  final int timeoutSeconds;

  bool get isConfigured => baseUrl.trim().isNotEmpty && apiKey.trim().isNotEmpty;
}

/// Top-level immutable configuration for the Cadence AI Dart backend.
class AppConfig {
  const AppConfig({
    required this.environment,
    required this.host,
    required this.port,
    required this.mongodbUri,
    required this.mongodbDatabase,
    required this.gridFsBucketName,
    required this.security,
    required this.email,
    this.ai = const AiProviderConfig(),
    this.lyricsService = const LyricsServiceConfig(),
  });

  factory AppConfig.fromEnvironment(EnvironmentConfig env) {
    // Cloud platforms (Render, Railway, Cloud Run, Fly.io) inject `PORT`.
    // Fall back to `APP_PORT` for local `.env` compatibility, then 8080.
    final resolvedPort = env.getInt(
      'PORT',
      defaultValue: env.getInt('APP_PORT', defaultValue: 8080),
    );
    return AppConfig(
      environment: env.appEnv,
      host: env.getString('APP_HOST', defaultValue: '0.0.0.0'),
      port: resolvedPort,
      mongodbUri: env.getString(
        'MONGODB_URI',
        defaultValue: env.isProduction ? '' : 'mongodb://127.0.0.1:27017',
      ),
      mongodbDatabase: env.getString(
        'MONGODB_DATABASE',
        defaultValue: env.isProduction ? 'cadence_prod' : 'cadence_music',
      ),
      gridFsBucketName: env.getString(
        'MONGODB_GRIDFS_BUCKET',
        defaultValue: 'cadence_media',
      ),
      security: SecurityConfig.fromEnvironment(env),
      email: EmailConfig.fromEnvironment(env),
      ai: AiProviderConfig.fromEnvironment(env),
      lyricsService: LyricsServiceConfig.fromEnvironment(env),
    );
  }

  final String environment;
  final String host;
  final int port;
  final String mongodbUri;
  final String mongodbDatabase;
  final String gridFsBucketName;
  final SecurityConfig security;
  final EmailConfig email;
  final AiProviderConfig ai;
  final LyricsServiceConfig lyricsService;

  bool get isProduction => environment.trim().toLowerCase() == 'production';

  /// Validates required configuration before binding the HTTP server.
  ///
  /// In production (`APP_ENV=production`), enforces:
  /// - non-empty, non-loopback `MONGODB_URI` (e.g., MongoDB Atlas `mongodb+srv://`),
  /// - strong `JWT_SECRET` (>= 32 characters),
  /// - valid listening port (`1..65535`).
  ///
  /// Never includes secret values in error messages.
  void validateForStartup() {
    if (port < 1 || port > 65535) {
      throw StateError('Invalid server port configured: $port.');
    }
    if (!isProduction) return;

    if (mongodbUri.trim().isEmpty) {
      throw StateError(
        'MONGODB_URI must be set when APP_ENV=production.',
      );
    }
    final normalizedMongoUri = mongodbUri.trim();
    if (!normalizedMongoUri.startsWith('mongodb://') &&
        !normalizedMongoUri.startsWith('mongodb+srv://')) {
      throw StateError(
        'MONGODB_URI must use mongodb:// or mongodb+srv:// in production.',
      );
    }
    final lowerMongoUri = normalizedMongoUri.toLowerCase();
    const mongoPlaceholders = <String>[
      '<db_username>',
      '<db_password>',
      '<cluster-host>',
    ];
    if (mongoPlaceholders.any(lowerMongoUri.contains)) {
      throw StateError(
        'MONGODB_URI must not contain template placeholders in production.',
      );
    }
    final parsedMongo = Uri.tryParse(normalizedMongoUri);
    final mongoHost = (parsedMongo?.host ?? '').toLowerCase();
    if (mongoHost.isEmpty ||
        mongoHost == 'localhost' ||
        mongoHost == '127.0.0.1' ||
        mongoHost == '::1' ||
        mongoHost == '0.0.0.0') {
      throw StateError(
        'MONGODB_URI cannot target localhost/loopback in production.',
      );
    }

    final uriDatabase = _databaseNameFromUri(mongodbUri);
    final configuredDatabase = mongodbDatabase.trim();
    if (resolvedMongoDatabase.isEmpty) {
      throw StateError(
        'MONGODB_DATABASE must be set when APP_ENV=production.',
      );
    }
    if (uriDatabase != null &&
        configuredDatabase.isNotEmpty &&
        uriDatabase != configuredDatabase) {
      throw StateError(
        'MONGODB_URI specifies database "$uriDatabase" which conflicts with '
        'MONGODB_DATABASE="$configuredDatabase". Align both or omit the '
        'database path from MONGODB_URI.',
      );
    }

    if (!security.hasStrongJwtSecret) {
      throw StateError(
        'JWT_SECRET must be set and at least '
        '${SecurityConfig.minProductionJwtSecretLength} characters long '
        'when APP_ENV=production.',
      );
    }

    if (security.allowsAnyOrigin) {
      throw StateError(
        'CORS_ALLOWED_ORIGINS cannot contain wildcard "*" in production.',
      );
    }
    for (final origin in security.corsAllowedOrigins) {
      final parsedOrigin = Uri.tryParse(origin);
      final originHost = (parsedOrigin?.host ?? '').toLowerCase();
      if (parsedOrigin == null ||
          parsedOrigin.scheme.toLowerCase() != 'https' ||
          originHost.isEmpty ||
          originHost == 'localhost' ||
          originHost == '127.0.0.1' ||
          originHost == '::1' ||
          originHost == '0.0.0.0') {
        throw StateError(
          'CORS_ALLOWED_ORIGINS entries must be valid non-local HTTPS origins in production.',
        );
      }
    }

    if (lyricsService.baseUrl.trim().isNotEmpty) {
      final lyricsKey = lyricsService.apiKey.trim();
      if (lyricsKey.length < SecurityConfig.minProductionJwtSecretLength ||
          _looksLikePlaceholder(lyricsKey)) {
        throw StateError(
          'LYRICS_SERVICE_API_KEY must be set to a strong non-placeholder '
          'secret (>= ${SecurityConfig.minProductionJwtSecretLength} chars) '
          'when LYRICS_SERVICE_BASE_URL is configured in production.',
        );
      }
    }

    if (ai.hasExternalLlm && _looksLikePlaceholder(ai.apiKey)) {
      throw StateError(
        'AI_API_KEY must not use a template placeholder value in production.',
      );
    }

    // SSRF hardening: outbound AI endpoints are operator-configured but must
    // still be HTTPS, credential-free, and never target cloud metadata hosts.
    // Private-network hosts stay allowed for an internal Python AI agent.
    for (final entry in <String, String>{
      'AI_AGENT_BASE_URL': ai.pythonAgentBaseUrl,
      'AI_API_BASE_URL': ai.apiBaseUrl,
      'LYRICS_SERVICE_BASE_URL': lyricsService.baseUrl,
    }.entries) {
      final value = entry.value.trim();
      if (value.isEmpty) continue;
      final problem = UrlSafety.validateOutboundUrl(
        value,
        allowPrivateNetwork: true,
      );
      if (problem != null) {
        throw StateError('${entry.key} is not safe for production: $problem');
      }
    }
  }

  static bool _looksLikePlaceholder(String raw) {
    final lower = raw.trim().toLowerCase();
    const placeholders = <String>[
      'replace_with',
      'replace-with',
      'changeme',
      'change_me',
      'your_secret',
      'your_api_key',
      'your-api-key',
      'placeholder',
    ];
    return placeholders.any(lower.contains);
  }

  static String? _databaseNameFromUri(String rawUri) {
    final parsed = Uri.tryParse(rawUri.trim());
    if (parsed == null || parsed.pathSegments.isEmpty) return null;
    final first = parsed.pathSegments.first.trim();
    return first.isEmpty ? null : first;
  }

  /// Effective MongoDB database name used by [resolvedMongoUri].
  ///
  /// Uses the path database in [mongodbUri] when present, otherwise falls back
  /// to [mongodbDatabase].
  String get resolvedMongoDatabase =>
      _databaseNameFromUri(mongodbUri) ?? mongodbDatabase.trim();

  /// Builds the full MongoDB connection URI including the database name when
  /// [mongodbUri] does not already specify a path database.
  String get resolvedMongoUri {
    final parsed = Uri.tryParse(mongodbUri);
    if (parsed == null) return '$mongodbUri/$mongodbDatabase';
    if (parsed.pathSegments.isNotEmpty &&
        parsed.pathSegments.first.isNotEmpty) {
      return mongodbUri;
    }
    return parsed.replace(path: '/$mongodbDatabase').toString();
  }
}
