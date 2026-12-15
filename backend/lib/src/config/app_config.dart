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
  });

  factory AppConfig.fromEnvironment(EnvironmentConfig env) {
    return AppConfig(
      environment: env.appEnv,
      host: env.getString('APP_HOST', defaultValue: '0.0.0.0'),
      port: env.getInt('APP_PORT', defaultValue: 8080),
      mongodbUri: env.getString(
        'MONGODB_URI',
        defaultValue: 'mongodb://127.0.0.1:27017',
      ),
      mongodbDatabase: env.getString(
        'MONGODB_DATABASE',
        defaultValue: 'cadence_ai',
      ),
      gridFsBucketName: env.getString(
        'MONGODB_GRIDFS_BUCKET',
        defaultValue: 'cadence_media',
      ),
      security: SecurityConfig.fromEnvironment(env),
      email: EmailConfig.fromEnvironment(env),
      ai: AiProviderConfig.fromEnvironment(env),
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
