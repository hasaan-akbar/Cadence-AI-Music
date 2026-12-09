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
