import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  group('Phase 8.3: CircuitBreaker lifecycle', () {
    test(
      'transitions closed -> open -> halfOpen -> closed deterministically',
      () {
        var now = DateTime.utc(2026, 12, 24, 12, 0, 0);
        final breaker = CircuitBreaker(
          failureThreshold: 3,
          resetTimeout: const Duration(seconds: 30),
          clock: () => now,
        );

        expect(breaker.state, CircuitBreakerState.closed);
        expect(breaker.allowRequest(), isTrue);

        breaker.recordFailure();
        breaker.recordFailure();
        expect(breaker.state, CircuitBreakerState.closed);

        breaker.recordFailure();
        expect(breaker.state, CircuitBreakerState.open);
        expect(breaker.allowRequest(), isFalse);

        now = now.add(const Duration(seconds: 30));
        expect(breaker.state, CircuitBreakerState.halfOpen);
        expect(breaker.allowRequest(), isTrue);

        breaker.recordSuccess();
        expect(breaker.state, CircuitBreakerState.closed);
        expect(breaker.consecutiveFailures, 0);
      },
    );
  });

  group('Phase 8.3: JamendoService circuit breaker & availability', () {
    test('opens circuit after repeated upstream 5xx and fast-fails without hitting upstream', () async {
      var fetchCalls = 0;
      final breaker = CircuitBreaker(failureThreshold: 2);
      final service = JamendoService(
        environment: const JamendoEnvironment(
          clientId: 'test_client_id',
          timeoutSeconds: 3,
        ),
        circuitBreaker: breaker,
        fetcher: (_) async {
          fetchCalls++;
          return const JamendoRawResponse(statusCode: 503, body: '{}');
        },
      );
      addTearDown(service.close);

      await expectLater(
        () => service.getTrendingTracks(limit: 5),
        throwsA(isA<ServiceUnavailableException>()),
      );
      await expectLater(
        () => service.getTrendingTracks(limit: 5),
        throwsA(isA<ServiceUnavailableException>()),
      );

      final callsBeforeOpen = fetchCalls;
      expect(breaker.state, CircuitBreakerState.open);

      await expectLater(
        () => service.getTrendingTracks(limit: 5),
        throwsA(
          isA<ServiceUnavailableException>().having(
            (e) => e.code,
            'code',
            'jamendo_circuit_open',
          ),
        ),
      );
      expect(fetchCalls, callsBeforeOpen);
      expect(service.availabilityStatus()['configured'], isTrue);
    });
  });

  group(
    'Phase 8.3: ConfiguredAssistantAiGateway outage fallback & circuit breaker',
    () {
      test('falls back safely to catalog assistant when external provider returns 503 and circuit opens', () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        var serverHits = 0;
        server.listen((req) async {
          serverHits++;
          req.response.statusCode = 503;
          req.response.write('{"error":"upstream overloaded"}');
          await req.response.close();
        });

        final breaker = CircuitBreaker(failureThreshold: 1);
        final gateway = ConfiguredAssistantAiGateway(
          config: AiProviderConfig(
            provider: 'openai',
            apiBaseUrl: 'http://127.0.0.1:${server.port}',
            apiKey: 'sk-test-non-placeholder-key',
            model: 'gpt-4o-mini',
            timeoutSeconds: 5,
          ),
          circuitBreaker: breaker,
          fallbackToCatalogOnOutage: true,
        );
        addTearDown(gateway.close);

        final req = AssistantGatewayRequest(
          userId: 'user_1',
          requestId: 'req_1',
          prompt: 'Recommend chill study tracks',
          recentMessages: const <AssistantMessageRecord>[],
          catalogCandidates: <AssistantTrackRecord>[
            const AssistantTrackRecord(
              trackId: 'trk_1',
              title: 'Midnight Focus',
              artistId: 'art_1',
              artistName: 'LoFi Lab',
              genres: <String>['lofi', 'chill'],
            ),
          ],
        );

        final first = await gateway.generateReply(req);
        expect(first.provider, 'catalog_assistant');
        expect(serverHits, 1);
        expect(breaker.state, CircuitBreakerState.open);

        // Second call fast-fails via open circuit without hitting the downed provider.
        final second = await gateway.generateReply(req);
        expect(second.provider, 'catalog_assistant');
        expect(serverHits, 1);
      });
    },
  );

  group('Phase 8.3: HttpPythonLyricsGateway idempotent retry vs non-idempotent generation', () {
    test('retries idempotent identifyLyrics once on 503 but never retries non-idempotent generateLyrics', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var identifyHits = 0;
      var generateHits = 0;
      server.listen((req) async {
        if (req.uri.path == '/internal/v1/lyrics') {
          identifyHits++;
          if (identifyHits == 1) {
            req.response.statusCode = 503;
            req.response.write('{"success":false}');
          } else {
            req.response.statusCode = 200;
            req.response.write(
              jsonEncode(<String, Object?>{
                'success': true,
                'data': <String, Object?>{
                  'status': 'found',
                  'lines': <Object?>[],
                },
              }),
            );
          }
          await req.response.close();
          return;
        }
        if (req.uri.path == '/internal/v1/lyrics/generate') {
          generateHits++;
          req.response.statusCode = 503;
          req.response.write('{"success":false}');
          await req.response.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });

      final gateway = HttpPythonLyricsGateway(
        config: LyricsServiceConfig(
          baseUrl: 'http://127.0.0.1:${server.port}',
          apiKey: 'internal_secret_key_for_testing_at_least_32_chars',
          timeoutSeconds: 5,
        ),
      );
      addTearDown(gateway.close);

      final identified = await gateway.identifyLyrics(
        const PythonLyricsRequest(
          trackId: 'trk_1',
          title: 'Song',
          artist: 'Artist',
        ),
      );
      expect(identified['status'], 'found');
      expect(identifyHits, 2);

      await expectLater(
        () => gateway.generateLyrics(
          const PythonLyricsGenerationRequest(theme: 'rainy night'),
        ),
        throwsA(isA<ServiceUnavailableException>()),
      );
      expect(generateHits, 1);
    });
  });

  group('Phase 8.3: Health endpoint sanitized service availability', () {
    test('/api/v1/health exposes sanitized service states without leaking URLs or secrets', () async {
      final config = AppConfig.fromEnvironment(
        EnvironmentConfig.fromMap(const <String, String>{
          'APP_ENV': 'test',
          'MONGODB_URI': 'mongodb://127.0.0.1:27017',
          'AI_API_KEY': 'super_secret_ai_key_value',
          'LYRICS_SERVICE_API_KEY': 'super_secret_lyrics_key_value_123456',
        }),
      );
      final controller = HealthController(
        config: config,
        serviceAvailabilityProvider: () => <String, Object?>{
          'jamendo': const <String, Object?>{
            'configured': true,
            'circuit': <String, Object?>{
              'state': 'closed',
              'consecutiveFailures': 0,
            },
          },
          'aiAssistant': <String, Object?>{
            'provider': config.ai.resolvedProvider,
            'externalConfigured': config.ai.isExternalConfigured,
            'circuit': const <String, Object?>{
              'state': 'closed',
              'consecutiveFailures': 0,
            },
          },
        },
      );
      final handler = ApiRouter(
        config: config,
        routeRegistry: RouteRegistry(healthRoutes: HealthRoutes(controller)),
        logSink: (_) {},
      ).buildHandler();

      final response = await handler(
        Request('GET', Uri.parse('http://localhost:8080/api/v1/health')),
      );
      expect(response.statusCode, 200);
      final body = await response.readAsString();
      expect(body, contains('"services"'));
      expect(body, contains('"jamendo"'));
      expect(body, contains('"aiAssistant"'));
      expect(body, isNot(contains('super_secret_ai_key_value')));
      expect(body, isNot(contains('super_secret_lyrics_key_value')));
    });
  });
}
