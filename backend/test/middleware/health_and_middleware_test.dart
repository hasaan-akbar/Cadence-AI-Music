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
        final body =
            jsonDecode(await response.readAsString()) as Map<String, Object?>;
        final error = body['error'] as Map<String, Object?>;
        expect(error['code'], 'unauthorized');
        expect(error['retryable'], isFalse);
        expect((error['requestId'] as String?)?.isNotEmpty, isTrue);
      },
    );

    test('errorMiddleware returns SRS §11.3 envelope and never leaks stack traces, secrets, or MongoDB URIs', () async {
      final logs = <String>[];
      final failingHandler = const Pipeline()
          .addMiddleware(requestLoggingMiddleware(sink: logs.add))
          .addMiddleware(
            errorMiddleware(includeErrorDetails: true, logSink: logs.add),
          )
          .addHandler((request) {
            if (request.url.path == 'api/v1/db-crash') {
              throw StateError(
                'MongoDartError: failed connecting to mongodb+srv://admin:supersecret@cluster0.mongodb.net/cadence #0 main (package:cadence_ai_backend/db.dart:42)',
              );
            }
            if (request.url.path == 'api/v1/api-leak') {
              throw const ServiceUnavailableException(
                'Upstream failed with Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NSJ9.signature123',
              );
            }
            return ApiResponse.ok('ok');
          });

      final crashResp = await failingHandler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/db-crash'),
          headers: const <String, String>{
            'x-request-id': 'req-client-trace-01',
            'authorization': 'Bearer top-secret-token-value',
          },
        ),
      );
      expect(crashResp.statusCode, 500);
      expect(crashResp.headers['x-request-id'], 'req-client-trace-01');
      final crashText = await crashResp.readAsString();
      expect(crashText, isNot(contains('mongodb+srv')));
      expect(crashText, isNot(contains('supersecret')));
      expect(crashText, isNot(contains('MongoDartError')));
      expect(crashText, isNot(contains('#0')));
      final crashJson = jsonDecode(crashText) as Map<String, Object?>;
      final crashError = crashJson['error'] as Map<String, Object?>;
      expect(crashError['code'], 'internal_server_error');
      expect(crashError['requestId'], 'req-client-trace-01');
      expect(crashError['retryable'], isTrue);

      // Logs also never contain Bearer token or MongoDB secret.
      final combinedLogs = logs.join('\n');
      expect(combinedLogs, contains('req-client-trace-01'));
      expect(combinedLogs, isNot(contains('top-secret-token-value')));
      expect(combinedLogs, isNot(contains('supersecret')));

      final leakResp = await failingHandler(
        Request('GET', Uri.parse('http://localhost:8080/api/v1/api-leak')),
      );
      expect(leakResp.statusCode, 503);
      final leakText = await leakResp.readAsString();
      expect(leakText, isNot(contains('eyJhbGci')));
      final leakJson = jsonDecode(leakText) as Map<String, Object?>;
      final leakError = leakJson['error'] as Map<String, Object?>;
      expect(leakError['code'], 'service_unavailable');
      expect(leakError['retryable'], isTrue);
      expect((leakError['requestId'] as String?)?.isNotEmpty, isTrue);
    });

    test(
      'errorMiddleware returns SRS §11.3 envelope and never leaks stack traces, secrets, or MongoDB URIs',
      () async {
        final logs = <String>[];
        final failingHandler = const Pipeline()
            .addMiddleware(requestLoggingMiddleware(sink: logs.add))
            .addMiddleware(
              errorMiddleware(includeErrorDetails: true, logSink: logs.add),
            )
            .addHandler((request) {
              if (request.url.path == 'api/v1/db-crash') {
                throw StateError(
                  'MongoDartError: failed connecting to mongodb+srv://admin:supersecret@cluster0.mongodb.net/cadence #0 main (package:cadence_ai_backend/db.dart:42)',
                );
              }
              if (request.url.path == 'api/v1/api-leak') {
                throw const ServiceUnavailableException(
                  'Upstream failed with Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NSJ9.signature123',
                );
              }
              return ApiResponse.ok('ok');
            });

        final crashResp = await failingHandler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/db-crash'),
            headers: const <String, String>{
              'x-request-id': 'req-client-trace-01',
              'authorization': 'Bearer top-secret-token-value',
            },
          ),
        );
        expect(crashResp.statusCode, 500);
        expect(crashResp.headers['x-request-id'], 'req-client-trace-01');
        final crashText = await crashResp.readAsString();
        expect(crashText, isNot(contains('mongodb+srv')));
        expect(crashText, isNot(contains('supersecret')));
        expect(crashText, isNot(contains('MongoDartError')));
        expect(crashText, isNot(contains('#0')));
        final crashJson = jsonDecode(crashText) as Map<String, Object?>;
        final crashError = crashJson['error'] as Map<String, Object?>;
        expect(crashError['code'], 'internal_server_error');
        expect(crashError['requestId'], 'req-client-trace-01');
        expect(crashError['retryable'], isTrue);

        // Logs also never contain Bearer token or MongoDB secret.
        final combinedLogs = logs.join('\n');
        expect(combinedLogs, contains('req-client-trace-01'));
        expect(combinedLogs, isNot(contains('top-secret-token-value')));
        expect(combinedLogs, isNot(contains('supersecret')));

        final leakResp = await failingHandler(
          Request('GET', Uri.parse('http://localhost:8080/api/v1/api-leak')),
        );
        expect(leakResp.statusCode, 503);
        final leakText = await leakResp.readAsString();
        expect(leakText, isNot(contains('eyJhbGci')));
        final leakJson = jsonDecode(leakText) as Map<String, Object?>;
        final leakError = leakJson['error'] as Map<String, Object?>;
        expect(leakError['code'], 'service_unavailable');
        expect(leakError['retryable'], isTrue);
        expect((leakError['requestId'] as String?)?.isNotEmpty, isTrue);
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
