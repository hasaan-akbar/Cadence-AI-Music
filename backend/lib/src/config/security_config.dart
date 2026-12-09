import 'environment_config.dart';

/// Security configuration for JWT issuance, Argon2id password hashing, and CORS.
class SecurityConfig {
  const SecurityConfig({
    required this.jwtSecret,
    required this.accessTokenExpiry,
    required this.refreshTokenExpiry,
    required this.corsAllowedOrigins,
    this.argon2MemoryKiB = 19456,
    this.argon2Iterations = 2,
    this.argon2Parallelism = 1,
    this.argon2HashLength = 32,
  });

  factory SecurityConfig.fromEnvironment(EnvironmentConfig env) {
    final rawOrigins = env.getString('CORS_ALLOWED_ORIGINS', defaultValue: '*');
    final origins = rawOrigins
        .split(',')
        .map((origin) => origin.trim())
        .where((origin) => origin.isNotEmpty)
        .toList(growable: false);

    return SecurityConfig(
      jwtSecret: env.getString('JWT_SECRET', defaultValue: ''),
      accessTokenExpiry: env.getString(
        'JWT_ACCESS_TOKEN_EXPIRY',
        defaultValue: '15m',
      ),
      refreshTokenExpiry: env.getString(
        'JWT_REFRESH_TOKEN_EXPIRY',
        defaultValue: '30d',
      ),
      corsAllowedOrigins: origins.isEmpty ? const <String>['*'] : origins,
    );
  }

  /// Secret key used to sign and verify JWT tokens (never hardcode in source).
  final String jwtSecret;
  final String accessTokenExpiry;
  final String refreshTokenExpiry;
  final List<String> corsAllowedOrigins;

  /// OWASP-recommended baseline parameters for Argon2id password hashing.
  final int argon2MemoryKiB;
  final int argon2Iterations;
  final int argon2Parallelism;
  final int argon2HashLength;

  bool get hasJwtSecret => jwtSecret.isNotEmpty;
}
