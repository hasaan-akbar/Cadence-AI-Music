import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemorySessionRepository implements SessionRepository {
  _InMemorySessionRepository({
    Map<String, AuthSessionRecord>? sessions,
    Map<String, AuthUserRecord>? users,
  }) : _sessions = sessions ?? <String, AuthSessionRecord>{},
       _users = users ?? <String, AuthUserRecord>{};

  final Map<String, AuthSessionRecord> _sessions;
  final Map<String, AuthUserRecord> _users;
  int lookupCount = 0;

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async {
    lookupCount++;
    return _sessions[sessionId];
  }

  @override
  Future<AuthUserRecord?> findUserById(String userId) async {
    lookupCount++;
    return _users[userId];
  }
}

void main() {
  const testSecret = 'test-signing-secret-for-unit-tests-only';
  late AppConfig config;
  late _InMemorySessionRepository sessionRepo;
  late Handler handler;

  String signToken({
    String userId = 'usr_01',
    String sessionId = 'ses_01',
    String role = 'listener',
    Duration expiresIn = const Duration(minutes: 15),
    String secret = testSecret,
  }) {
    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': sessionId,
      'role': role,
    });
    return jwt.sign(SecretKey(secret), expiresIn: expiresIn);
  }

  setUp(() {
    final env = EnvironmentConfig.fromMap(const <String, String>{
      'APP_ENV': 'test',
      'JWT_SECRET': testSecret,
    });
    config = AppConfig.fromEnvironment(env);

    sessionRepo = _InMemorySessionRepository(
      sessions: <String, AuthSessionRecord>{
        'ses_01': AuthSessionRecord(
          sessionId: 'ses_01',
          userId: 'usr_01',
          revoked: false,
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 2)),
        ),
        'ses_revoked': AuthSessionRecord(
          sessionId: 'ses_revoked',
          userId: 'usr_01',
          revoked: true,
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 2)),
        ),
        'ses_disabled': AuthSessionRecord(
          sessionId: 'ses_disabled',
          userId: 'usr_disabled',
          revoked: false,
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 2)),
        ),
      },
      users: <String, AuthUserRecord>{
        'usr_01': const AuthUserRecord(
          userId: 'usr_01',
          email: 'listener@cadence.ai',
          displayName: 'Cadence Listener',
          role: 'listener',
          accountStatus: 'active',
          isEmailVerified: true,
          onboardingCompleted: true,
        ),
        'usr_disabled': const AuthUserRecord(
          userId: 'usr_disabled',
          email: 'disabled@cadence.ai',
          displayName: 'Disabled User',
          role: 'listener',
          accountStatus: 'suspended',
        ),
      },
    );

    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: sessionRepo,
    );
    final authRoutes = AuthRoutes(
      sessionService: authSessionService,
      sessionController: AuthSessionController(authSessionService),
    );
    final registry = RouteRegistry(
      healthRoutes: HealthRoutes(HealthController(config: config)),
      authRouter: authRoutes.router,
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: registry,
      logSink: (_) {},
    ).buildHandler();
  });

  group('GET /api/v1/auth/session', () {
    test(
      'returns 200 with user and session metadata for valid token',
      () async {
        final token = signToken();
        final request = Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/auth/session'),
          headers: <String, String>{'authorization': 'Bearer $token'},
        );

        final response = await handler(request);
        expect(response.statusCode, 200);

        final body =
            jsonDecode(await response.readAsString()) as Map<String, Object?>;
        expect(body['success'], isTrue);
        final data = body['data'] as Map<String, Object?>;
        final user = data['user'] as Map<String, Object?>;
        final session = data['session'] as Map<String, Object?>;

        expect(user['id'], 'usr_01');
        expect(user['email'], 'listener@cadence.ai');
        expect(user['onboardingCompleted'], isTrue);
        expect(session['id'], 'ses_01');
      },
    );

    test(
      'returns 401 without querying database when token is invalid',
      () async {
        final request = Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/auth/session'),
          headers: const <String, String>{
            'authorization': 'Bearer invalid.jwt.token',
          },
        );

        final response = await handler(request);
        expect(response.statusCode, 401);
        expect(sessionRepo.lookupCount, 0);
      },
    );

    test(
      'returns 401 without querying database when token is expired',
      () async {
        final expiredToken = signToken(expiresIn: const Duration(seconds: -10));
        final request = Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/auth/session'),
          headers: <String, String>{'authorization': 'Bearer $expiredToken'},
        );

        final response = await handler(request);
        expect(response.statusCode, 401);
        expect(sessionRepo.lookupCount, 0);
      },
    );

    test('returns 401 when backend session is revoked', () async {
      final revokedToken = signToken(sessionId: 'ses_revoked');
      final request = Request(
        'GET',
        Uri.parse('http://localhost:8080/api/v1/auth/session'),
        headers: <String, String>{'authorization': 'Bearer $revokedToken'},
      );

      final response = await handler(request);
      expect(response.statusCode, 401);
    });

    test('returns 403 when user account is suspended', () async {
      final disabledToken = signToken(
        userId: 'usr_disabled',
        sessionId: 'ses_disabled',
      );
      final request = Request(
        'GET',
        Uri.parse('http://localhost:8080/api/v1/auth/session'),
        headers: <String, String>{'authorization': 'Bearer $disabledToken'},
      );

      final response = await handler(request);
      expect(response.statusCode, 403);
    });
  });
}
