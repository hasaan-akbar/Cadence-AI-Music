import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  late AppConfig config;

  setUp(() {
    final env = EnvironmentConfig.fromMap(const <String, String>{
      'APP_ENV': 'test',
      'APP_PORT': '8080',
      'MONGODB_URI': 'mongodb://127.0.0.1:27017',
      'MONGODB_DATABASE': 'cadence_ai_test',
      'MONGODB_GRIDFS_BUCKET': 'cadence_media_test',
    });
    config = AppConfig.fromEnvironment(env);
  });

  group('AppConfig', () {
    test('resolves MongoDB URI with database path when omitted', () {
      expect(
        config.resolvedMongoUri,
        'mongodb://127.0.0.1:27017/cadence_ai_test',
      );
      expect(config.gridFsBucketName, 'cadence_media_test');
      expect(config.security.hasJwtSecret, isFalse);
    });
  });

  group('ApiRouter and Middleware', () {
    late Handler handler;

    setUp(() {
      final registry = RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
      );
      handler = ApiRouter(
        config: config,
        routeRegistry: registry,
        logSink: (_) {},
      ).buildHandler();
    });

    test('GET /api/v1/health returns 200 OK JSON envelope', () async {
      final request = Request(
        'GET',
        Uri.parse('http://localhost:8080/api/v1/health'),
      );
      final response = await handler(request);
      expect(response.statusCode, 200);
      expect(response.headers['access-control-allow-origin'], '*');

      final body =
          jsonDecode(await response.readAsString()) as Map<String, Object?>;
      expect(body['success'], isTrue);
      final data = body['data'] as Map<String, Object?>;
      expect(data['service'], 'cadence_ai_backend');
      expect(data['status'], 'ok');
      expect(data['environment'], 'test');
    });

    test('unknown route returns 404 JSON error envelope', () async {
      final request = Request(
        'GET',
        Uri.parse('http://localhost:8080/api/v1/does-not-exist'),
      );
      final response = await handler(request);
      expect(response.statusCode, 404);

      final body =
          jsonDecode(await response.readAsString()) as Map<String, Object?>;
      expect(body['success'], isFalse);
      final error = body['error'] as Map<String, Object?>;
      expect(error['code'], 'not_found');
    });

    test('OPTIONS preflight returns 204 with CORS headers', () async {
      final request = Request(
        'OPTIONS',
        Uri.parse('http://localhost:8080/api/v1/health'),
      );
      final response = await handler(request);
      expect(response.statusCode, 204);
      expect(response.headers['access-control-allow-methods'], contains('GET'));
    });

    test(
      'authenticationMiddleware rejects missing Authorization header',
      () async {
        final protectedHandler = const Pipeline()
            .addMiddleware(errorMiddleware())
            .addMiddleware(authenticationMiddleware())
            .addHandler((_) => ApiResponse.ok('secret'));

        final request = Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/users/me'),
        );
        final response = await protectedHandler(request);
        expect(response.statusCode, 401);
      },
    );
  });

  group('GridFsService validation', () {
    test('validates allowed audio MIME types and size limits', () {
      final connection = MongoConnection.fromConfig(config);
      final gridFs = GridFsService(
        connection: connection,
        config: GridFsConfig.fromAppConfig(config),
      );

      expect(
        gridFs.isAllowedUpload(mimeType: 'audio/mpeg', sizeBytes: 1024),
        isTrue,
      );
      expect(
        gridFs.isAllowedUpload(
          mimeType: 'application/x-msdownload',
          sizeBytes: 1024,
        ),
        isFalse,
      );
      expect(
        gridFs.isAllowedUpload(mimeType: 'audio/mpeg', sizeBytes: 0),
        isFalse,
      );
    });
  });
}
