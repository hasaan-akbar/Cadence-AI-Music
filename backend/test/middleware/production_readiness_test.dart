import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  group('Production configuration and startup validation', () {
    test('binds 0.0.0.0 by default and prioritizes PORT over APP_PORT', () {
      final env = EnvironmentConfig.fromMap(const <String, String>{
        'APP_ENV': 'production',
        'PORT': '9090',
        'APP_PORT': '8080',
        'MONGODB_URI': 'mongodb+srv://user:pass@cluster0.example.mongodb.net/?retryWrites=true&w=majority',
        'MONGODB_DATABASE': 'cadence_music',
        'JWT_SECRET': 'a_very_strong_random_jwt_secret_value_at_least_32_chars',
      });
      final config = AppConfig.fromEnvironment(env);

      expect(config.host, '0.0.0.0');
      expect(config.port, 9090);
      expect(config.isProduction, isTrue);
      expect(config.security.enforceHttps, isTrue);
      expect(() => config.validateForStartup(), returnsNormally);
    });

    test('fails fast in production when JWT_SECRET is missing or weak', () {
      final env = EnvironmentConfig.fromMap(const <String, String>{
        'APP_ENV': 'production',
        'PORT': '8080',
        'MONGODB_URI': 'mongodb+srv://user:pass@cluster0.example.mongodb.net/',
        'JWT_SECRET': 'too-short',
      });
      final config = AppConfig.fromEnvironment(env);

      expect(
        () => config.validateForStartup(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('JWT_SECRET'),
          ),
        ),
      );
    });

    test(
      'fails fast in production when MONGODB_URI is missing or localhost',
      () {
        final missingEnv = EnvironmentConfig.fromMap(const <String, String>{
          'APP_ENV': 'production',
          'JWT_SECRET':
              'a_very_strong_random_jwt_secret_value_at_least_32_chars',
        });
        expect(
          () => AppConfig.fromEnvironment(missingEnv).validateForStartup(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('MONGODB_URI'),
            ),
          ),
        );

        final localEnv = EnvironmentConfig.fromMap(const <String, String>{
          'APP_ENV': 'production',
          'MONGODB_URI': 'mongodb://127.0.0.1:27017/cadence_music',
          'JWT_SECRET':
              'a_very_strong_random_jwt_secret_value_at_least_32_chars',
        });
        expect(
          () => AppConfig.fromEnvironment(localEnv).validateForStartup(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('localhost'),
            ),
          ),
        );
      },
    );
  });

  group('Production security headers, HTTPS enforcement, and CORS', () {
    late Handler prodHandler;

    setUp(() {
      final env = EnvironmentConfig.fromMap(const <String, String>{
        'APP_ENV': 'production',
        'PORT': '8080',
        'MONGODB_URI': 'mongodb+srv://user:pass@cluster0.example.mongodb.net/',
        'JWT_SECRET': 'a_very_strong_random_jwt_secret_value_at_least_32_chars',
        'CORS_ALLOWED_ORIGINS':
            'https://app.cadence.ai,https://admin.cadence.ai',
      });
      final config = AppConfig.fromEnvironment(env);
      final registry = RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
      );
      prodHandler = ApiRouter(
        config: config,
        routeRegistry: registry,
        logSink: (_) {},
      ).buildHandler();
    });

    test(
      'rejects proxied HTTP on non-health API paths when enforceHttps=true',
      () async {
        final response = await prodHandler(
          Request(
            'POST',
            Uri.parse('https://api.cadence.ai/api/v1/auth/login'),
            headers: const <String, String>{'x-forwarded-proto': 'http'},
          ),
        );

        expect(response.statusCode, 426);
        final body =
            jsonDecode(await response.readAsString()) as Map<String, Object?>;
        final error = body['error'] as Map<String, Object?>;
        expect(error['code'], 'https_required');
      },
    );

    test(
      'allows /api/v1/health probes and sets security + HSTS headers',
      () async {
        final response = await prodHandler(
          Request(
            'GET',
            Uri.parse('http://127.0.0.1:8080/api/v1/health'),
            headers: const <String, String>{'x-forwarded-proto': 'http'},
          ),
        );

        expect(response.statusCode, 200);
        expect(response.headers['x-content-type-options'], 'nosniff');
        expect(response.headers['x-frame-options'], 'DENY');
        expect(response.headers['referrer-policy'], 'no-referrer');
        expect(
          response.headers['strict-transport-security'],
          contains('max-age='),
        );
      },
    );

    test('sets Cache-Control: no-store on /api/v1/auth/* responses', () async {
      final authHandler = const Pipeline()
          .addMiddleware(
            securityHeadersMiddleware(isProduction: true, enforceHttps: true),
          )
          .addHandler((_) => ApiResponse.ok(<String, Object?>{'ok': true}));

      final response = await authHandler(
        Request(
          'POST',
          Uri.parse('https://api.cadence.ai/api/v1/auth/login'),
          headers: const <String, String>{'x-forwarded-proto': 'https'},
        ),
      );

      expect(response.statusCode, 200);
      expect(response.headers['cache-control'], contains('no-store'));
      expect(response.headers['pragma'], 'no-cache');
    });

    test('CORS allowlist allows configured origins and omits header for untrusted origins', () async {
      final allowedResp = await prodHandler(
        Request(
          'GET',
          Uri.parse('https://api.cadence.ai/api/v1/health'),
          headers: const <String, String>{'origin': 'https://app.cadence.ai'},
        ),
      );
      expect(
        allowedResp.headers['access-control-allow-origin'],
        'https://app.cadence.ai',
      );
      expect(allowedResp.headers['vary'], 'Origin');

      final disallowedResp = await prodHandler(
        Request(
          'GET',
          Uri.parse('https://api.cadence.ai/api/v1/health'),
          headers: const <String, String>{'origin': 'https://evil.example.com'},
        ),
      );
      expect(disallowedResp.headers['access-control-allow-origin'], isNull);
    });
  });

  group('Environment-specific MongoDB database resolution', () {
    test(
      'defaults to cadence_prod in production and cadence_music in development',
      () {
        final prodConfig = AppConfig.fromEnvironment(
          EnvironmentConfig.fromMap(const <String, String>{
            'APP_ENV': 'production',
            'MONGODB_URI': 'mongodb+srv://user:pass@cluster0.example.mongodb.net/?retryWrites=true&w=majority',
            'JWT_SECRET':
                'a_very_strong_random_jwt_secret_value_at_least_32_chars',
          }),
        );
        expect(prodConfig.mongodbDatabase, 'cadence_prod');
        expect(prodConfig.resolvedMongoDatabase, 'cadence_prod');
        expect(prodConfig.resolvedMongoUri, contains('/cadence_prod?'));
        expect(() => prodConfig.validateForStartup(), returnsNormally);

        final devConfig = AppConfig.fromEnvironment(
          EnvironmentConfig.fromMap(const <String, String>{
            'APP_ENV': 'development',
            'MONGODB_URI': 'mongodb://127.0.0.1:27017',
          }),
        );
        expect(devConfig.mongodbDatabase, 'cadence_music');
        expect(devConfig.resolvedMongoDatabase, 'cadence_music');
        expect(
          devConfig.resolvedMongoUri,
          'mongodb://127.0.0.1:27017/cadence_music',
        );
      },
    );

    test('fails fast in production if MONGODB_URI database conflicts with MONGODB_DATABASE', () {
      final mismatched = AppConfig.fromEnvironment(
        EnvironmentConfig.fromMap(const <String, String>{
          'APP_ENV': 'production',
          'MONGODB_URI': 'mongodb+srv://user:pass@cluster0.example.mongodb.net/cadence_music?retryWrites=true&w=majority',
          'MONGODB_DATABASE': 'cadence_prod',
          'JWT_SECRET':
              'a_very_strong_random_jwt_secret_value_at_least_32_chars',
        }),
      );
      expect(
        () => mismatched.validateForStartup(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('conflicts'),
          ),
        ),
      );
    });

    test('fails fast in production if database name is empty', () {
      const emptyDb = AppConfig(
        environment: 'production',
        host: '0.0.0.0',
        port: 8080,
        mongodbUri: 'mongodb+srv://user:pass@cluster0.example.mongodb.net/?retryWrites=true&w=majority',
        mongodbDatabase: '',
        gridFsBucketName: 'cadence_media',
        security: SecurityConfig(
          jwtSecret: 'a_very_strong_random_jwt_secret_value_at_least_32_chars',
          accessTokenExpiry: '15m',
          refreshTokenExpiry: '30d',
          corsAllowedOrigins: <String>[],
          enforceHttps: true,
        ),
        email: EmailConfig(
          host: '',
          port: 587,
          username: '',
          password: '',
          fromAddress: '',
        ),
      );
      expect(
        () => emptyDb.validateForStartup(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('MONGODB_DATABASE'),
          ),
        ),
      );
    });
  });

  group('Phase 8.1 production credential & transport hardening', () {
    test(
      'rejects wildcard and non-HTTPS CORS_ALLOWED_ORIGINS in production',
      () {
        final wildcardEnv = EnvironmentConfig.fromMap(const <String, String>{
          'APP_ENV': 'production',
          'MONGODB_URI': 'mongodb+srv://user:pass@cluster0.example.mongodb.net/?retryWrites=true',
          'JWT_SECRET':
              'a_very_strong_random_jwt_secret_value_at_least_32_chars',
          'CORS_ALLOWED_ORIGINS': '*',
        });
        expect(
          () => AppConfig.fromEnvironment(wildcardEnv).validateForStartup(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('CORS_ALLOWED_ORIGINS'),
            ),
          ),
        );

        final httpOriginEnv = EnvironmentConfig.fromMap(const <String, String>{
          'APP_ENV': 'production',
          'MONGODB_URI': 'mongodb+srv://user:pass@cluster0.example.mongodb.net/?retryWrites=true',
          'JWT_SECRET':
              'a_very_strong_random_jwt_secret_value_at_least_32_chars',
          'CORS_ALLOWED_ORIGINS': 'http://app.cadence.ai',
        });
        expect(
          () => AppConfig.fromEnvironment(httpOriginEnv).validateForStartup(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('CORS_ALLOWED_ORIGINS'),
            ),
          ),
        );
      },
    );

    test('rejects placeholder MONGODB_URI, AI_API_KEY, and LYRICS_SERVICE_API_KEY in production', () {
      final placeholderMongo = EnvironmentConfig.fromMap(const <String, String>{
        'APP_ENV': 'production',
        'MONGODB_URI': 'mongodb+srv://<db_username>:<db_password>@<cluster-host>.mongodb.net/?retryWrites=true',
        'JWT_SECRET': 'a_very_strong_random_jwt_secret_value_at_least_32_chars',
      });
      expect(
        () => AppConfig.fromEnvironment(placeholderMongo).validateForStartup(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('MONGODB_URI'),
          ),
        ),
      );

      final placeholderLyricsKey = EnvironmentConfig.fromMap(
        const <String, String>{
          'APP_ENV': 'production',
          'MONGODB_URI': 'mongodb+srv://user:pass@cluster0.example.mongodb.net/?retryWrites=true',
          'JWT_SECRET':
              'a_very_strong_random_jwt_secret_value_at_least_32_chars',
          'LYRICS_SERVICE_BASE_URL': 'https://lyrics.cadence.example.com',
          'LYRICS_SERVICE_API_KEY':
              'replace-with-a-strong-random-internal-api-key-min-32-chars',
        },
      );
      expect(
        () =>
            AppConfig.fromEnvironment(placeholderLyricsKey)
                .validateForStartup(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('LYRICS_SERVICE_API_KEY'),
          ),
        ),
      );

      final placeholderAiKey = EnvironmentConfig.fromMap(const <String, String>{
        'APP_ENV': 'production',
        'MONGODB_URI': 'mongodb+srv://user:pass@cluster0.example.mongodb.net/?retryWrites=true',
        'JWT_SECRET': 'a_very_strong_random_jwt_secret_value_at_least_32_chars',
        'AI_API_KEY': 'replace_with_your_api_key',
      });
      expect(
        () => AppConfig.fromEnvironment(placeholderAiKey).validateForStartup(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('AI_API_KEY'),
          ),
        ),
      );
    });

    test('JamendoEnvironment rejects placeholder client ID and HTTP URL in production', () {
      const placeholderJamendo = JamendoEnvironment(clientId: 'YOUR_CLIENT_ID');
      expect(
        () => placeholderJamendo.validate(isProduction: true),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('JAMENDO_CLIENT_ID'),
          ),
        ),
      );

      const insecureJamendo = JamendoEnvironment(
        clientId: 'real_client_id_value',
        apiBaseUrl: 'http://api.jamendo.com/v3.0',
      );
      expect(
        () => insecureJamendo.validate(isProduction: true),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('JAMENDO_API_BASE_URL'),
          ),
        ),
      );

      const validJamendo = JamendoEnvironment(
        clientId: 'real_client_id_value',
        apiBaseUrl: 'https://api.jamendo.com/v3.0',
      );
      expect(() => validJamendo.validate(isProduction: true), returnsNormally);
    });
  });
}
