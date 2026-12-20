import 'environment_config.dart';

/// Security configuration for JWT issuance, Argon2id password hashing, CORS,
/// transport security, and abuse protection.
class SecurityConfig {
  const SecurityConfig({
    required this.jwtSecret,
    required this.accessTokenExpiry,
    required this.refreshTokenExpiry,
    required this.corsAllowedOrigins,
    this.enforceHttps = false,
    this.rateLimitingEnabled = true,
    this.trustedProxyHops = 0,
    this.argon2MemoryKiB = 19456,
    this.argon2Iterations = 2,
    this.argon2Parallelism = 1,
    this.argon2HashLength = 32,
  });

  factory SecurityConfig.fromEnvironment(EnvironmentConfig env) {
    // Native mobile clients do not use CORS. In production an unset
    // CORS_ALLOWED_ORIGINS therefore means "no browser origin allowed";
    // in development it stays permissive for local tooling.
    final rawOrigins = env.getString(
      'CORS_ALLOWED_ORIGINS',
      defaultValue: env.isProduction ? '' : '*',
    );
    final origins = rawOrigins
        .split(',')
        .map((origin) => origin.trim())
        .where((origin) => origin.isNotEmpty)
        .toList(growable: false);

    final rawEnforceHttps = env.getOptional('ENFORCE_HTTPS')?.toLowerCase();
    final enforceHttps = rawEnforceHttps != null
        ? (rawEnforceHttps == 'true' || rawEnforceHttps == '1')
        : env.isProduction;

    final rawRateLimit = env.getOptional('RATE_LIMIT_ENABLED')?.toLowerCase();
    final rateLimitingEnabled = rawRateLimit == null
        ? true
        : !(rawRateLimit == 'false' || rawRateLimit == '0');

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
      corsAllowedOrigins: origins.isEmpty && !env.isProduction
          ? const <String>['*']
          : origins,
      enforceHttps: enforceHttps,
      rateLimitingEnabled: rateLimitingEnabled,
      // Cloud PaaS (Render, Railway, Fly, Cloud Run) terminate TLS at one
      // trusted reverse proxy that appends the real client IP.
      trustedProxyHops: env.getInt(
        'TRUSTED_PROXY_HOPS',
        defaultValue: env.isProduction ? 1 : 0,
      ),
    );
  }

  /// Secret key used to sign and verify JWT tokens (never hardcode in source).
  final String jwtSecret;
  final String accessTokenExpiry;
  final String refreshTokenExpiry;
  final List<String> corsAllowedOrigins;

  /// When true (default in production), rejects proxied plaintext HTTP requests
  /// (`X-Forwarded-Proto: http`) on non-health API endpoints.
  final bool enforceHttps;

  /// Enables per-client throttling of auth, upload, AI, and general traffic.
  final bool rateLimitingEnabled;

  /// Number of trusted reverse-proxy hops whose `X-Forwarded-For` entry may be
  /// used as the client address for rate limiting.
  final int trustedProxyHops;

  /// OWASP-recommended baseline parameters for Argon2id password hashing.
  final int argon2MemoryKiB;
  final int argon2Iterations;
  final int argon2Parallelism;
  final int argon2HashLength;

  static const int minProductionJwtSecretLength = 32;

  bool get hasJwtSecret => jwtSecret.isNotEmpty;

  bool get hasStrongJwtSecret {
    final value = jwtSecret.trim();
    if (value.length < minProductionJwtSecretLength) return false;
    // Reject copied template placeholders (e.g. from .env.example).
    final lower = value.toLowerCase();
    const placeholders = <String>['replace_with', 'changeme', 'change_me', 'your_secret'];
    return !placeholders.any(lower.contains);
  }

  bool get allowsAnyOrigin => corsAllowedOrigins.contains('*');
}
