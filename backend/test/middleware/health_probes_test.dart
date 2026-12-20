import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  late AppConfig config;
  late Handler handler;

  setUp(() {
    config = AppConfig.fromEnvironment(
      EnvironmentConfig.fromMap(const <String, String>{
        'APP_ENV': 'test',
        'MONGODB_URI': 'mongodb://127.0.0.1:27017',
      }),
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  test('GET /health is a DB-independent liveness probe', () async {
    final response = await handler(
      Request('GET', Uri.parse('http://localhost:8080/health')),
    );
    expect(response.statusCode, 200);
    final data =
        (jsonDecode(await response.readAsString())
                as Map<String, Object?>)['data']
            as Map<String, Object?>;
    expect(data['status'], 'ok');
    expect(data.containsKey('database'), isFalse);
  });

  test('GET /ready returns 503 without leaking details when DB is down', () async {
    final response = await handler(
      Request('GET', Uri.parse('http://localhost:8080/ready')),
    );
    expect(response.statusCode, 503);
    final body = await response.readAsString();
    expect(body, contains('not_ready'));
    expect(body, isNot(contains('mongodb')));
    expect(body, isNot(contains('27017')));
  });

  test('weak placeholder JWT secrets are rejected in production', () {
    final env = EnvironmentConfig.fromMap(const <String, String>{
      'APP_ENV': 'production',
      'MONGODB_URI': 'mongodb+srv://u:p@cluster0.example.mongodb.net/',
      'JWT_SECRET': 'replace_with_a_strong_random_secret_at_least_32_characters_long',
    });
    expect(
      () => AppConfig.fromEnvironment(env).validateForStartup(),
      throwsA(isA<StateError>()),
    );
  });
}
