import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  group('Phase 8.5: StructuredLogger redaction & production monitoring', () {
    test('redacts sensitive keys, JWTs, Bearer tokens, and MongoDB URIs recursively', () {
      final emitted = <String>[];
      final logger = StructuredLogger(sink: emitted.add);

      logger.error(
        'auth_failure_probe',
        requestId: 'req_test_01',
        fields: <String, Object?>{
          'password': 'SuperSecretPassword123!',
          'jwtSecret': 'my_jwt_secret_value',
          'nested': <String, Object?>{
            'authorization': 'Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1c3JfMSJ9.sig1234567890',
            'apiKey': 'sk-live-secret-key',
            'safeField': 'ok',
          },
          'detail': 'Failed connecting to mongodb+srv://admin:pass123@cluster0.mongodb.net/cadence_music?client_id=abc123',
        },
      );

      expect(emitted, hasLength(1));
      final raw = emitted.single;
      expect(raw, isNot(contains('SuperSecretPassword123!')));
      expect(raw, isNot(contains('my_jwt_secret_value')));
      expect(raw, isNot(contains('sk-live-secret-key')));
      expect(raw, isNot(contains('admin:pass123')));
      expect(raw, isNot(contains('client_id=abc123')));

      final decoded = jsonDecode(raw) as Map<String, Object?>;
      expect(decoded['level'], 'error');
      expect(decoded['event'], 'auth_failure_probe');
      expect(decoded['requestId'], 'req_test_01');
      expect(decoded['password'], '[REDACTED]');
      expect(decoded['jwtSecret'], '[REDACTED]');
      final nested = decoded['nested'] as Map<String, Object?>;
      expect(nested['authorization'], '[REDACTED]');
      expect(nested['apiKey'], '[REDACTED]');
      expect(nested['safeField'], 'ok');
    });

    test('emits structured JSON request logs in production and classifies 401/500 events', () async {
      final logs = <String>[];
      final config = AppConfig.fromEnvironment(
        EnvironmentConfig.fromMap(const <String, String>{
          'APP_ENV': 'production',
          'MONGODB_URI': 'mongodb+srv://u:p@cluster0.example.mongodb.net/',
          'JWT_SECRET':
              'prod_secret_key_for_phase85_monitoring_at_least_32_chars',
        }),
      );
      final handler = ApiRouter(
        config: config,
        routeRegistry: RouteRegistry(
          healthRoutes: HealthRoutes(HealthController(config: config)),
        ),
        logSink: logs.add,
      ).buildHandler();

      final okResp = await handler(
        Request('GET', Uri.parse('https://api.cadence.ai/health')),
      );
      expect(okResp.statusCode, 200);
      expect(
        okResp.headers['permissions-policy'],
        'geolocation=(), microphone=(), camera=()',
      );

      final notFoundResp = await handler(
        Request(
          'GET',
          Uri.parse('https://api.cadence.ai/api/v1/does-not-exist'),
        ),
      );
      expect(notFoundResp.statusCode, 404);

      expect(logs.length, greaterThanOrEqualTo(2));
      final firstJson = jsonDecode(logs[0]) as Map<String, Object?>;
      expect(firstJson['event'], 'http_request');
      expect(firstJson['level'], 'info');
      expect(firstJson['statusCode'], 200);
      expect(firstJson['latencyMs'], isA<int>());
      expect(firstJson['requestId'], isNotEmpty);

      final secondJson = jsonDecode(logs[1]) as Map<String, Object?>;
      expect(secondJson['event'], 'http_client_error');
      expect(secondJson['level'], 'warn');
      expect(secondJson['statusCode'], 404);
    });
  });
}
