import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _StubStore implements LyricsRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};

  @override
  Future<LyricsRecord?> findUserLyrics({
    required String trackId,
    required String userId,
  }) async => null;

  @override
  Future<LyricsRecord?> findCanonicalLyrics(String trackId) async => null;

  @override
  Future<LyricsRecord> saveLyricsVersion(LyricsRecord record) async => record;

  @override
  Future<List<LyricsRecord>> listUserVersions({
    required String trackId,
    required String userId,
  }) async => const <LyricsRecord>[];

  @override
  Future<LyricsRecord?> findByLyricsId(String lyricsId) async => null;

  @override
  Future<LyricsRecord?> updatePersonalVersion(LyricsRecord record) async =>
      null;

  @override
  Future<LyricsRecord?> renamePersonalVersion({
    required String lyricsId,
    required String ownerId,
    required String versionName,
    required DateTime updatedAt,
  }) async => null;

  @override
  Future<bool> deletePersonalVersion({
    required String lyricsId,
    required String ownerId,
  }) async => false;

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

class _StubHealthCheck extends DatabaseHealthCheck {
  _StubHealthCheck(super.connection);

  @override
  Future<DatabaseHealthStatus> check() async => const DatabaseHealthStatus(
    healthy: true,
    latencyMs: 1,
  );
}

void main() {
  const security = SecurityConfig(
    jwtSecret: 'test_lyrics_generation_jwt_secret_at_least_32_chars',
    accessTokenExpiry: '15m',
    refreshTokenExpiry: '30d',
    corsAllowedOrigins: <String>['*'],
  );
  const internalKey = 'dart-to-python-gen-internal-secret-0123456789';

  late _StubStore store;
  late String validToken;

  Handler buildHandler(PythonLyricsGateway? gateway) {
    const config = AppConfig(
      environment: 'test',
      host: '127.0.0.1',
      port: 8080,
      mongodbUri: 'mongodb://127.0.0.1:27017',
      mongodbDatabase: 'cadence_ai_test',
      gridFsBucketName: 'cadence_media_test',
      security: security,
      email: EmailConfig(
        host: '',
        port: 587,
        username: '',
        password: '',
        fromAddress: '',
      ),
    );
    final jwt = JwtTokenService(security);
    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
      verifyActiveSession: true,
    );
    final service = LyricsService(store, pythonLyricsGateway: gateway);
    final routes = LyricsRoutes(
      sessionService: sessionService,
      controller: LyricsController(
        service: service,
        sessionService: sessionService,
      ),
    );
    final healthRoutes = HealthRoutes(
      HealthController(
        config: config,
        databaseHealthCheck: _StubHealthCheck(
          MongoConnection.fromConfig(config),
        ),
      ),
    );
    return ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: healthRoutes,
        lyricsRouter: routes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  }

  setUp(() {
    store = _StubStore();
    store.users['usr_1'] = const AuthUserRecord(
      userId: 'usr_1',
      email: 'writer@cadence.ai',
      displayName: 'Writer',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses_1'] = AuthSessionRecord(
      sessionId: 'ses_1',
      userId: 'usr_1',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    validToken = JwtTokenService(security).issueAccessToken(
      userId: 'usr_1',
      sessionId: 'ses_1',
      role: 'listener',
    );
  });

  group('POST /api/v1/lyrics/generate — Stage 3 Python AI Integration', () {
    test('enforces Bearer JWT authentication (401 when missing)', () async {
      final handler = buildHandler(null);
      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/generate'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{
            'theme': 'Long-distance relationship',
            'genre': 'Pop',
            'mood': 'Emotional',
          }),
        ),
      );

      expect(response.statusCode, equals(401));
    });

    test('forwards generation request with X-Internal-API-Key and returns lyrics', () async {
      String? capturedPath;
      String? capturedKey;
      String? capturedReqId;
      Map<String, dynamic>? capturedPayload;

      final mockPython = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => mockPython.close(force: true));

      mockPython.listen((HttpRequest req) async {
        capturedPath = req.uri.path;
        capturedKey = req.headers.value('x-internal-api-key');
        capturedReqId = req.headers.value('x-request-id');
        capturedPayload =
            jsonDecode(await utf8.decoder.bind(req).join())
                as Map<String, dynamic>;

        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'status': 'generated',
                'title': 'Across the Distance',
                'lyrics': '[Verse 1]\nCity lights across the ocean',
                'genre': 'Pop',
                'mood': 'Emotional',
                'language': 'English',
                'structure': <String>['Verse 1', 'Chorus'],
                'provider': 'gemini',
                'model': 'gemini-2.0-flash',
              },
            }),
          );
        await req.response.close();
      });

      final handler = buildHandler(
        HttpPythonLyricsGateway(
          config: LyricsServiceConfig(
            baseUrl: 'http://127.0.0.1:${mockPython.port}',
            apiKey: internalKey,
            timeoutSeconds: 5,
          ),
        ),
      );

      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/generate'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
            'x-request-id': 'gen-corr-99',
          },
          body: jsonEncode(<String, Object?>{
            'theme': 'Long-distance relationship',
            'genre': 'Pop',
            'mood': 'Emotional',
            'songTitle': 'Across the Distance',
            'length': 'medium',
          }),
        ),
      );

      expect(response.statusCode, equals(200));
      expect(capturedPath, equals('/internal/v1/lyrics/generate'));
      expect(capturedKey, equals(internalKey));
      expect(capturedReqId, equals('gen-corr-99'));
      expect(capturedPayload?['song_title'], equals('Across the Distance'));

      final body =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['success'], isTrue);
      expect(body['data']['status'], equals('generated'));
      expect(body['data']['title'], equals('Across the Distance'));
    });

    test('returns 503 when Python service is unconfigured or times out', () async {
      final unconfiguredHandler = buildHandler(
        HttpPythonLyricsGateway(config: const LyricsServiceConfig()),
      );
      final unconfiguredRes = await unconfiguredHandler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/generate'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{'theme': 'Starry night'}),
        ),
      );
      expect(unconfiguredRes.statusCode, equals(503));

      final slowPython = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => slowPython.close(force: true));
      slowPython.listen((HttpRequest req) async {
        await Future<void>.delayed(const Duration(seconds: 3));
        req.response.statusCode = 200;
        await req.response.close();
      });

      final timeoutHandler = buildHandler(
        HttpPythonLyricsGateway(
          config: LyricsServiceConfig(
            baseUrl: 'http://127.0.0.1:${slowPython.port}',
            apiKey: internalKey,
            timeoutSeconds: 1,
          ),
        ),
      );
      final timeoutRes = await timeoutHandler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/generate'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{'theme': 'Starry night'}),
        ),
      );
      expect(timeoutRes.statusCode, equals(503));
      final body =
          jsonDecode(await timeoutRes.readAsString()) as Map<String, dynamic>;
      expect(body['error']['code'], equals('lyrics_service_timeout'));
    });

    test('maps malformed upstream JSON and policy rejection safely without leaking secrets', () async {
      final mockPython = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => mockPython.close(force: true));

      var mode = 'malformed';
      mockPython.listen((HttpRequest req) async {
        if (mode == 'malformed') {
          req.response
            ..statusCode = 200
            ..write('broken-json{{{');
        } else {
          req.response
            ..statusCode = 422
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode(<String, Object?>{
                'success': false,
                'error': <String, Object?>{
                  'code': 'artist_imitation_policy_violation',
                  'message': 'Cannot imitate a specific living artist.',
                },
              }),
            );
        }
        await req.response.close();
      });

      final handler = buildHandler(
        HttpPythonLyricsGateway(
          config: LyricsServiceConfig(
            baseUrl: 'http://127.0.0.1:${mockPython.port}',
            apiKey: internalKey,
            timeoutSeconds: 5,
          ),
        ),
      );

      final malformedRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/generate'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{'theme': 'Ocean waves'}),
        ),
      );
      expect(malformedRes.statusCode, equals(503));
      final malformedText = await malformedRes.readAsString();
      expect(malformedText, isNot(contains(internalKey)));

      mode = 'policy';
      final policyRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/generate'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{'theme': 'Ocean waves'}),
        ),
      );
      expect(policyRes.statusCode, equals(400));
      final policyBody =
          jsonDecode(await policyRes.readAsString()) as Map<String, dynamic>;
      expect(
        policyBody['error']['code'],
        equals('artist_imitation_policy_violation'),
      );
    });

    test('forwards multilingual language and script preferences and preserves Unicode', () async {
      Map<String, dynamic>? capturedPayload;
      final mockPython = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => mockPython.close(force: true));

      mockPython.listen((HttpRequest req) async {
        capturedPayload =
            jsonDecode(await utf8.decoder.bind(req).join())
                as Map<String, dynamic>;
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'status': 'generated',
                'title': 'دوریاں',
                'lyrics': '[Verse 1]\nرات کی خاموشی میں تیری یاد آئی ہے',
                'genre': 'Pop',
                'mood': 'Emotional',
                'language_code': 'ur',
                'language': 'Urdu',
                'native_language_name': 'اردو',
                'script': 'Urdu',
                'text_direction': 'rtl',
                'structure': <String>['Verse 1'],
                'provider': 'gemini',
              },
            }),
          );
        await req.response.close();
      });

      final handler = buildHandler(
        HttpPythonLyricsGateway(
          config: LyricsServiceConfig(
            baseUrl: 'http://127.0.0.1:${mockPython.port}',
            apiKey: internalKey,
            timeoutSeconds: 5,
          ),
        ),
      );

      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/generate'),
          headers: <String, String>{
            'content-type': 'application/json; charset=utf-8',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{
            'theme': 'Night memories',
            'language': 'ur',
            'script': 'Urdu',
          }),
        ),
      );

      expect(response.statusCode, equals(200));
      expect(capturedPayload?['language'], equals('ur'));
      expect(capturedPayload?['script'], equals('Urdu'));
      final body =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['data']['text_direction'], equals('rtl'));
      expect(body['data']['title'], equals('دوریاں'));
      expect(body['data']['lyrics'], contains('رات کی خاموشی'));
    });

    test(
      'forwards one-click trackContext without manual theme and isolates circuit breakers from LRCLIB',
      () async {
        var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
        final genBreaker = CircuitBreaker(
          failureThreshold: 2,
          resetTimeout: const Duration(seconds: 30),
          clock: () => now,
        );
        final identifyBreaker = CircuitBreaker(
          failureThreshold: 2,
          resetTimeout: const Duration(seconds: 30),
          clock: () => now,
        );
        final loggedEvents = <String>[];
        Map<String, dynamic>? capturedGenPayload;
        var failGenerate = false;

        final mockPython = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => mockPython.close(force: true));

        mockPython.listen((HttpRequest req) async {
          final body =
              jsonDecode(await utf8.decoder.bind(req).join())
                  as Map<String, dynamic>;
          if (req.uri.path == '/internal/v1/lyrics/generate') {
            capturedGenPayload = body;
            if (failGenerate) {
              req.response
                ..statusCode = 503
                ..write('upstream unavailable');
              await req.response.close();
              return;
            }
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'status': 'generated',
                    'title': 'Neon Drift',
                    'lyrics': '[Verse 1]\nCity lights whisper softly',
                    'genre': 'Lo-Fi',
                    'mood': 'Chill',
                    'language': 'English',
                    'structure': <String>['Verse 1'],
                    'provider': 'groq',
                    'model': 'llama-3.3-70b-versatile',
                  },
                }),
              );
            await req.response.close();
            return;
          }

          // LRCLIB /internal/v1/lyrics stays healthy even when generation fails.
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode(<String, Object?>{
                'success': true,
                'data': <String, Object?>{
                  'track_id': body['track_id'],
                  'status': 'found',
                  'lyrics_text': 'Independent LRCLIB lyrics line',
                },
              }),
            );
          await req.response.close();
        });

        final gateway = HttpPythonLyricsGateway(
          config: LyricsServiceConfig(
            baseUrl: 'http://127.0.0.1:${mockPython.port}',
            apiKey: internalKey,
            timeoutSeconds: 5,
          ),
          identifyCircuitBreaker: identifyBreaker,
          generateCircuitBreaker: genBreaker,
          diagnosticLog: (event, fields) {
            loggedEvents.add(event);
            expect(fields.toString(), isNot(contains(internalKey)));
          },
        );
        final handler = buildHandler(gateway);

        // 1. One-click trackContext generation succeeds without manual theme.
        final autoRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/lyrics/generate'),
            headers: <String, String>{
              'content-type': 'application/json',
              'authorization': 'Bearer $validToken',
            },
            body: jsonEncode(<String, Object?>{
              'autoAnalyze': true,
              'trackContext': <String, Object?>{
                'trackId': 'local_1',
                'title': 'Midnight Drive',
                'artist': 'Unknown Artist',
                'genre': 'Lo-Fi',
                'sourceType': 'local',
                'energy': 0.3,
              },
            }),
          ),
        );
        expect(autoRes.statusCode, equals(200));
        expect(capturedGenPayload?['auto_analyze'], isTrue);
        expect(
          (capturedGenPayload?['track_context'] as Map<String, dynamic>)['title'],
          equals('Midnight Drive'),
        );

        // 2. Two 503 failures open ONLY the generation circuit breaker.
        failGenerate = true;
        for (var i = 0; i < 2; i++) {
          final failRes = await handler(
            Request(
              'POST',
              Uri.parse('http://localhost/api/v1/lyrics/generate'),
              headers: <String, String>{
                'content-type': 'application/json',
                'authorization': 'Bearer $validToken',
              },
              body: jsonEncode(<String, Object?>{
                'autoAnalyze': true,
                'trackContext': <String, Object?>{'trackId': 'local_1'},
              }),
            ),
          );
          expect(failRes.statusCode, equals(503));
        }

        expect(genBreaker.state, equals(CircuitBreakerState.open));
        expect(identifyBreaker.state, equals(CircuitBreakerState.closed));
        expect(loggedEvents, contains('lyrics_gateway_upstream_unavailable'));

        // 3. Independent LRCLIB /identify MUST still succeed while generation circuit is open.
        final identifyRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/lyrics/identify'),
            headers: <String, String>{
              'content-type': 'application/json',
              'authorization': 'Bearer $validToken',
            },
            body: jsonEncode(<String, Object?>{
              'trackId': 'trk_lrclib',
              'title': 'Blinding Lights',
              'artist': 'The Weeknd',
            }),
          ),
        );
        expect(identifyRes.statusCode, equals(200));

        // 4. After cooldown, generation circuit recovers automatically.
        now = now.add(const Duration(seconds: 35));
        failGenerate = false;
        final recoveredRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/lyrics/generate'),
            headers: <String, String>{
              'content-type': 'application/json',
              'authorization': 'Bearer $validToken',
            },
            body: jsonEncode(<String, Object?>{
              'autoAnalyze': true,
              'trackContext': <String, Object?>{'trackId': 'local_1'},
            }),
          ),
        );
        expect(recoveredRes.statusCode, equals(200));
        expect(genBreaker.state, equals(CircuitBreakerState.closed));
      },
    );
  });
}
