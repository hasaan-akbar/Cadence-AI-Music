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
    jwtSecret: 'test_lyrics_integration_jwt_secret_at_least_32_chars',
    accessTokenExpiry: '15m',
    refreshTokenExpiry: '30d',
    corsAllowedOrigins: <String>['*'],
  );
  const internalKey = 'dart-to-python-internal-secret-0123456789';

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
      email: 'listener@cadence.ai',
      displayName: 'Listener',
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

  group('POST /api/v1/lyrics/identify — Python Lyrics Service Integration', () {
    test('enforces Bearer JWT authentication (rejects unauthenticated with 401)', () async {
      final handler = buildHandler(null);
      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/identify'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_1',
            'title': 'Blinding Lights',
            'artist': 'The Weeknd',
          }),
        ),
      );

      expect(response.statusCode, equals(401));
      final body = jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['success'], isFalse);
      expect(body['error']['code'], equals('unauthorized'));
    });

    test('forwards metadata with X-Internal-API-Key and returns structured lyrics', () async {
      String? capturedApiKey;
      String? capturedRequestId;
      Map<String, dynamic>? capturedPayload;

      final mockPython = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => mockPython.close(force: true));

      mockPython.listen((HttpRequest req) async {
        capturedApiKey = req.headers.value('x-internal-api-key');
        capturedRequestId = req.headers.value('x-request-id');
        final raw = await utf8.decoder.bind(req).join();
        capturedPayload = jsonDecode(raw) as Map<String, dynamic>;

        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'track_id': 'trk_101',
                'status': 'found',
                'lyrics_text': 'Yeah, I been tryna call',
                'synced_lyrics': '[00:27.00] Yeah, I been tryna call',
                'match': <String, Object?>{
                  'matched_title': 'Blinding Lights',
                  'matched_artist': 'The Weeknd',
                  'provider': 'lrclib',
                  'confidence': 0.99,
                  'status': 'matched',
                },
                'license': <String, Object?>{
                  'content_access': 'full',
                  'allows_full_lyrics': true,
                  'allows_caching': true,
                  'allows_persistence': false,
                  'attribution': 'Lyrics provided by LRCLIB',
                },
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
      );
      final handler = buildHandler(gateway);

      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/identify'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
            'x-request-id': 'corr-req-42',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_101',
            'song': <String, Object?>{
              'title': 'Blinding Lights',
              'artist': 'The Weeknd',
              'album': 'After Hours',
              'durationSeconds': 200,
              'isrc': 'USUG11904206',
            },
          }),
        ),
      );

      expect(response.statusCode, equals(200));
      expect(capturedApiKey, equals(internalKey));
      expect(capturedRequestId, equals('corr-req-42'));
      expect(capturedPayload?['track_id'], equals('trk_101'));
      expect((capturedPayload?['song'] as Map)['isrc'], equals('USUG11904206'));

      final body = jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['success'], isTrue);
      expect(body['data']['status'], equals('found'));
      expect(body['data']['lyrics_text'], contains('tryna call'));
    });

    test('returns 503 when Python service is unconfigured or unavailable', () async {
      final handler = buildHandler(
        HttpPythonLyricsGateway(config: const LyricsServiceConfig()),
      );

      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/identify'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_1',
            'title': 'Test Song',
            'artist': 'Test Artist',
          }),
        ),
      );

      expect(response.statusCode, equals(503));
      final body = jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['success'], isFalse);
      expect(body['error']['code'], equals('lyrics_service_unavailable'));
    });

    test('handles Python service timeout cleanly with 503', () async {
      final slowPython = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => slowPython.close(force: true));

      slowPython.listen((HttpRequest req) async {
        await Future<void>.delayed(const Duration(seconds: 3));
        req.response.statusCode = 200;
        await req.response.close();
      });

      final gateway = HttpPythonLyricsGateway(
        config: LyricsServiceConfig(
          baseUrl: 'http://127.0.0.1:${slowPython.port}',
          apiKey: internalKey,
          timeoutSeconds: 1,
        ),
      );
      final handler = buildHandler(gateway);

      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/identify'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_timeout',
            'title': 'Slow Track',
            'artist': 'Slow Artist',
          }),
        ),
      );

      expect(response.statusCode, equals(503));
      final body = jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['error']['code'], equals('lyrics_service_timeout'));
    });

    test('handles malformed Python response and auth rejection without leaking API key', () async {
      final badPython = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => badPython.close(force: true));

      var mode = 'malformed';
      badPython.listen((HttpRequest req) async {
        if (mode == 'malformed') {
          req.response
            ..statusCode = 200
            ..write('not-json{{{');
        } else {
          req.response
            ..statusCode = 403
            ..write('{"success":false,"error":{"code":"invalid_internal_api_key"}}');
        }
        await req.response.close();
      });

      final gateway = HttpPythonLyricsGateway(
        config: LyricsServiceConfig(
          baseUrl: 'http://127.0.0.1:${badPython.port}',
          apiKey: internalKey,
          timeoutSeconds: 5,
        ),
      );
      final handler = buildHandler(gateway);

      final malformedRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/identify'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_bad',
            'title': 'Song',
            'artist': 'Artist',
          }),
        ),
      );
      expect(malformedRes.statusCode, equals(503));
      final malformedText = await malformedRes.readAsString();
      expect(malformedText, isNot(contains(internalKey)));
      expect(
        (jsonDecode(malformedText) as Map<String, dynamic>)['error']['code'],
        equals('lyrics_service_invalid_response'),
      );

      mode = 'forbidden';
      final forbiddenRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/lyrics/identify'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $validToken',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_auth',
            'title': 'Song',
            'artist': 'Artist',
          }),
        ),
      );
      expect(forbiddenRes.statusCode, equals(503));
      final forbiddenText = await forbiddenRes.readAsString();
      expect(forbiddenText, isNot(contains(internalKey)));
      expect(
        (jsonDecode(forbiddenText) as Map<String, dynamic>)['error']['code'],
        equals('lyrics_service_auth_error'),
      );
    });
  });
}
