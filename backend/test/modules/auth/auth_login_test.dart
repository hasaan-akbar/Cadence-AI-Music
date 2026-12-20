import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryAuthStore implements AuthRepositoryContract, SessionRepository {
  final Map<String, AuthCredentialsRecord> usersByEmail =
      <String, AuthCredentialsRecord>{};
  final Map<String, AuthCredentialsRecord> usersById =
      <String, AuthCredentialsRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, String> refreshHashesBySession = <String, String>{};
  final Map<String, RefreshTokenRecord> refreshRecordsByHash =
      <String, RefreshTokenRecord>{};

  void addUser(AuthCredentialsRecord user) {
    usersByEmail[user.email.toLowerCase()] = user;
    usersById[user.userId] = user;
  }

  @override
  Future<AuthCredentialsRecord?> findCredentialsByEmail(
    String normalizedEmail,
  ) async {
    return usersByEmail[normalizedEmail];
  }

  @override
  Future<AuthCredentialsRecord> createUser({
    required String userId,
    required String normalizedEmail,
    required String passwordHash,
    required String displayName,
    required List<String> favoriteGenres,
    required DateTime acceptedTermsAt,
  }) async {
    if (usersByEmail.containsKey(normalizedEmail)) {
      throw const ConflictException(
        'An account already exists for this email.',
        code: 'email_already_in_use',
      );
    }
    final created = AuthCredentialsRecord(
      userId: userId,
      email: normalizedEmail,
      passwordHash: passwordHash,
      displayName: displayName,
      role: 'listener',
      accountStatus: 'active',
      isEmailVerified: false,
      onboardingCompleted: false,
    );
    addUser(created);
    return created;
  }

  @override
  Future<void> createEmailVerification({
    required String verificationId,
    required String userId,
    required String normalizedEmail,
    required String tokenHash,
    required DateTime expiresAt,
  }) async {}

  @override
  Future<EmailVerificationRecord?> findEmailVerificationByTokenHash(
    String tokenHash,
  ) async => null;

  @override
  Future<void> markEmailVerified({
    required String verificationId,
    required String userId,
  }) async {}

  @override
  Future<void> createPasswordReset({
    required String resetId,
    required String userId,
    required String normalizedEmail,
    required String tokenHash,
    required DateTime expiresAt,
  }) async {}

  @override
  Future<PasswordResetRecord?> findPasswordResetByTokenHash(
    String tokenHash,
  ) async => null;

  @override
  Future<void> completePasswordReset({
    required String resetId,
    required String userId,
    required String newPasswordHash,
  }) async {}

  @override
  Future<void> createSession({
    required String sessionId,
    required String userId,
    required DateTime expiresAt,
    required String refreshTokenHash,
  }) async {
    sessions[sessionId] = AuthSessionRecord(
      sessionId: sessionId,
      userId: userId,
      revoked: false,
      expiresAt: expiresAt,
    );
    refreshHashesBySession[sessionId] = refreshTokenHash;
    refreshRecordsByHash[refreshTokenHash] = RefreshTokenRecord(
      sessionId: sessionId,
      userId: userId,
      tokenHash: refreshTokenHash,
      revoked: false,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<void> revokeSession(String sessionId) async {
    final existing = sessions[sessionId];
    if (existing != null) {
      sessions[sessionId] = AuthSessionRecord(
        sessionId: existing.sessionId,
        userId: existing.userId,
        revoked: true,
        expiresAt: existing.expiresAt,
      );
    }
    refreshHashesBySession.remove(sessionId);
    for (final entry in refreshRecordsByHash.entries.toList()) {
      if (entry.value.sessionId == sessionId) {
        refreshRecordsByHash[entry.key] = RefreshTokenRecord(
          sessionId: entry.value.sessionId,
          userId: entry.value.userId,
          tokenHash: entry.value.tokenHash,
          revoked: true,
          expiresAt: entry.value.expiresAt,
        );
      }
    }
  }

  @override
  Future<RefreshTokenRecord?> findRefreshTokenByHash(String tokenHash) async =>
      refreshRecordsByHash[tokenHash];

  @override
  Future<void> rotateRefreshToken({
    required String sessionId,
    required String userId,
    required String previousTokenHash,
    required String newTokenHash,
    required DateTime expiresAt,
  }) async {
    final prev = refreshRecordsByHash[previousTokenHash];
    if (prev != null) {
      refreshRecordsByHash[previousTokenHash] = RefreshTokenRecord(
        sessionId: prev.sessionId,
        userId: prev.userId,
        tokenHash: prev.tokenHash,
        revoked: true,
        expiresAt: prev.expiresAt,
      );
    }
    refreshHashesBySession[sessionId] = newTokenHash;
    refreshRecordsByHash[newTokenHash] = RefreshTokenRecord(
      sessionId: sessionId,
      userId: userId,
      tokenHash: newTokenHash,
      revoked: false,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async =>
      usersById[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-auth-login-tests-only';
  late _InMemoryAuthStore store;
  late PasswordHashService passwordHashService;
  late Handler handler;

  setUp(() async {
    final security = const SecurityConfig(
      jwtSecret: testSecret,
      accessTokenExpiry: '15m',
      refreshTokenExpiry: '30d',
      corsAllowedOrigins: <String>['*'],
      // Fast low-cost Argon2id params strictly for unit test speed.
      argon2MemoryKiB: 1024,
      argon2Iterations: 1,
      argon2Parallelism: 1,
    );
    final config = AppConfig(
      environment: 'test',
      host: '127.0.0.1',
      port: 8080,
      mongodbUri: 'mongodb://127.0.0.1:27017',
      mongodbDatabase: 'cadence_ai_test',
      gridFsBucketName: 'cadence_media_test',
      security: security,
      email: const EmailConfig(
        host: '',
        port: 587,
        username: '',
        password: '',
        fromAddress: '',
      ),
    );

    store = _InMemoryAuthStore();
    passwordHashService = PasswordHashService(security);
    final jwtService = JwtTokenService(security);

    final activeHash = await passwordHashService.hashPassword('StrongPass123!');
    final disabledHash = await passwordHashService.hashPassword('Disabled123!');

    store.addUser(
      AuthCredentialsRecord(
        userId: 'usr_active',
        email: 'listener@cadence.ai',
        passwordHash: activeHash,
        displayName: 'Julian Vane',
        role: 'listener',
        accountStatus: 'active',
        isEmailVerified: true,
        onboardingCompleted: true,
      ),
    );
    store.addUser(
      AuthCredentialsRecord(
        userId: 'usr_disabled',
        email: 'locked@cadence.ai',
        passwordHash: disabledHash,
        displayName: 'Locked User',
        role: 'listener',
        accountStatus: 'suspended',
      ),
    );

    final sessionService = AuthSessionService(
      tokenService: jwtService,
      sessionRepository: store,
    );
    final loginService = AuthLoginService(
      authRepository: store,
      passwordHashService: passwordHashService,
      jwtTokenService: jwtService,
    );
    final authRoutes = AuthRoutes(
      sessionService: sessionService,
      sessionController: AuthSessionController(sessionService),
      authController: AuthController(loginService),
    );

    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        authRouter: authRoutes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  group('PasswordHashService (Argon2id)', () {
    test('hashes password in PHC format and verifies accurately', () async {
      final hash = await passwordHashService.hashPassword('MySecretPass#1');
      expect(hash.startsWith(r'$argon2id$v=19$'), isTrue);
      expect(hash.contains('MySecretPass#1'), isFalse);

      expect(
        await passwordHashService.verifyPassword(
          password: 'MySecretPass#1',
          encodedHash: hash,
        ),
        isTrue,
      );
      expect(
        await passwordHashService.verifyPassword(
          password: 'WrongPassword',
          encodedHash: hash,
        ),
        isFalse,
      );
    });
  });

  group('POST /api/v1/auth/login & POST /api/v1/auth/logout', () {
    test('logs in with valid credentials, stores hashed refresh token, validates session, and revokes on logout', () async {
      final loginReq = Request(
        'POST',
        Uri.parse('http://localhost:8080/api/v1/auth/login'),
        headers: const <String, String>{'content-type': 'application/json'},
        body: jsonEncode(<String, Object?>{
          'email': '  LISTENER@cadence.ai ',
          'password': 'StrongPass123!',
          'rememberMe': true,
        }),
      );

      final loginRes = await handler(loginReq);
      expect(loginRes.statusCode, 200);

      final loginBody =
          jsonDecode(await loginRes.readAsString()) as Map<String, Object?>;
      expect(loginBody['success'], isTrue);
      final data = loginBody['data'] as Map<String, Object?>;
      final user = data['user'] as Map<String, Object?>;
      final session = data['session'] as Map<String, Object?>;
      final tokens = data['tokens'] as Map<String, Object?>;

      expect(user['id'], 'usr_active');
      expect(user.containsKey('passwordHash'), isFalse);

      final accessToken = tokens['accessToken'] as String;
      final refreshToken = tokens['refreshToken'] as String;
      final sessionId = session['id'] as String;
      expect(accessToken, isNotEmpty);
      expect(refreshToken, isNotEmpty);

      // Raw refresh token must never be stored directly.
      expect(store.refreshHashesBySession[sessionId], isNot(refreshToken));
      expect(store.refreshHashesBySession[sessionId]?.length, 64);

      // Issued JWT validates cleanly against GET /api/v1/auth/session.
      final sessionRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/auth/session'),
          headers: <String, String>{'authorization': 'Bearer $accessToken'},
        ),
      );
      expect(sessionRes.statusCode, 200);

      // Logout revokes session so subsequent GET /api/v1/auth/session returns 401.
      final logoutRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/logout'),
          headers: <String, String>{'authorization': 'Bearer $accessToken'},
        ),
      );
      expect(logoutRes.statusCode, 200);

      final afterLogoutRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/auth/session'),
          headers: <String, String>{'authorization': 'Bearer $accessToken'},
        ),
      );
      expect(afterLogoutRes.statusCode, 401);
    });

    test('returns 401 for wrong password and unknown email', () async {
      final wrongPass = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
          body: jsonEncode(<String, Object?>{
            'email': 'listener@cadence.ai',
            'password': 'IncorrectPassword',
          }),
        ),
      );
      expect(wrongPass.statusCode, 401);

      final unknownEmail = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
          body: jsonEncode(<String, Object?>{
            'email': 'nobody@cadence.ai',
            'password': 'StrongPass123!',
          }),
        ),
      );
      expect(unknownEmail.statusCode, 401);
    });

    test('returns 403 for disabled account', () async {
      final res = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
          body: jsonEncode(<String, Object?>{
            'email': 'locked@cadence.ai',
            'password': 'Disabled123!',
          }),
        ),
      );
      expect(res.statusCode, 403);
    });

    test('returns 400 for invalid email or missing password', () async {
      final badEmail = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
          body: jsonEncode(<String, Object?>{
            'email': 'not-an-email',
            'password': 'StrongPass123!',
          }),
        ),
      );
      expect(badEmail.statusCode, 400);

      final missingPass = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
          body: jsonEncode(<String, Object?>{
            'email': 'listener@cadence.ai',
            'password': '',
          }),
        ),
      );
      expect(missingPass.statusCode, 400);
    });

    test(
      'POST /api/v1/auth/refresh rotates refresh token and issues new access JWT, rejecting replayed or revoked tokens',
      () async {
        final loginRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/auth/login'),
            body: jsonEncode(<String, Object?>{
              'email': 'listener@cadence.ai',
              'password': 'StrongPass123!',
              'rememberMe': true,
            }),
          ),
        );
        expect(loginRes.statusCode, 200);
        final loginBody =
            jsonDecode(await loginRes.readAsString()) as Map<String, dynamic>;
        final initialRefresh =
            (loginBody['data']['tokens'] as Map<String, dynamic>)['refreshToken']
                as String;

        // Refresh succeeds and rotates refreshToken.
        final refreshRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/auth/refresh'),
            body: jsonEncode(<String, Object?>{
              'refreshToken': initialRefresh,
            }),
          ),
        );
        expect(refreshRes.statusCode, 200);
        final refreshBody =
            jsonDecode(await refreshRes.readAsString()) as Map<String, dynamic>;
        final newAccess =
            (refreshBody['data']['tokens'] as Map<String, dynamic>)['accessToken']
                as String;
        final rotatedRefresh =
            (refreshBody['data']['tokens'] as Map<String, dynamic>)['refreshToken']
                as String;
        expect(newAccess, isNotEmpty);
        expect(rotatedRefresh, isNotEmpty);
        expect(rotatedRefresh, isNot(initialRefresh));

        // Replaying the previous refresh token fails with 401.
        final replayRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/auth/refresh'),
            body: jsonEncode(<String, Object?>{
              'refreshToken': initialRefresh,
            }),
          ),
        );
        expect(replayRes.statusCode, 401);

        // New access token validates against /api/v1/auth/session.
        final sessionRes = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/auth/session'),
            headers: <String, String>{'authorization': 'Bearer $newAccess'},
          ),
        );
        expect(sessionRes.statusCode, 200);

        // Logout revokes the session so the rotated refresh token also fails.
        final logoutRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/auth/logout'),
            headers: <String, String>{'authorization': 'Bearer $newAccess'},
          ),
        );
        expect(logoutRes.statusCode, 200);

        final postLogoutRefresh = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/auth/refresh'),
            body: jsonEncode(<String, Object?>{
              'refreshToken': rotatedRefresh,
            }),
          ),
        );
        expect(postLogoutRefresh.statusCode, 401);
      },
    );
  });
}
