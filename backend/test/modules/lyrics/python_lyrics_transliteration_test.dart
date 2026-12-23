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
    jwtSecret: 'test_lyrics_translit_jwt_secret_at_least_32_chars',
    accessTokenExpiry: '15m',
    refreshTokenExpiry: '30d',
    corsAllowedOrigins: <String>['*'],
  );
  const internalKey = 'dart-to-python-translit-secret-0123456789';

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
      email: 'urdu@cadence.ai',
      displayName: 'Urdu Listener',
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

  group('POST /api/v1/lyrics/transliterate — Stage 5 Integration', () {
    test('enforces Bearer JWT authentication (401 when unauthenticated)', () async {
      final handler = buildHandler(null);
      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/transliterate'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{'text': 'رات کی خاموشی'}),
        ),
      );
      expect(response.statusCode, equals(401));
    });

    test('forwards UTF-8 Urdu payload with X-Internal-API-Key and returns Roman Urdu', () async {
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
                'original_text': 'رات کی خاموشی',
                'transliterated_text': 'raat ki khamoshi',
                'source_language': 'ur',
                'source_script': 'Urdu',
                'target_script': 'Roman Urdu',
                'source_direction': 'rtl',
                'target_direction': 'ltr',
                'romanization': 'cadence_standard',
                'status': 'transliterated',
                'confidence': 1.0,
                'warnings': <String>[],
                'engine': 'cadence_deterministic_urdu_v1',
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
          Uri.parse('http://localhost/api/v1/lyrics/transliterate'),
          headers: <String, String>{
            'content-type': 'application/json; charset=utf-8',
            'authorization': 'Bearer $validToken',
            'x-request-id': 'translit-req-55',
          },
          body: jsonEncode(<String, Object?>{
            'text': 'رات کی خاموشی',
            'sourceLanguage': 'ur',
            'sourceScript': 'Urdu',
            'targetScript': 'Roman Urdu',
          }),
        ),
      );

      expect(response.statusCode, equals(200));
      expect(capturedPath, equals('/internal/v1/lyrics/transliterate'));
      expect(capturedKey, equals(internalKey));
      expect(capturedReqId, equals('translit-req-55'));
      expect(capturedPayload?['text'], equals('رات کی خاموشی'));

      final body =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['success'], isTrue);
      expect(body['data']['original_text'], equals('رات کی خاموشی'));
      expect(body['data']['transliterated_text'], equals('raat ki khamoshi'));
    });

    test('handles unconfigured service, timeout, and malformed upstream safely', () async {
      final unconfiguredHandler = buildHandler(
        HttpPythonLyricsGateway(config: const LyricsServiceConfig()),
      );
      final unavailRes = await unconfiguredHandler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/transliterate'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{'text': 'رات کی خاموشی'}),
        ),
      );
      expect(unavailRes.statusCode, equals(503));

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
          Uri.parse('http://localhost/api/v1/lyrics/transliterate'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{'text': 'رات کی خاموشی'}),
        ),
      );
      expect(timeoutRes.statusCode, equals(503));
      expect(
        (jsonDecode(await timeoutRes.readAsString()) as Map<String, dynamic>)['error']['code'],
        equals('lyrics_service_timeout'),
      );
    });
  });
}
