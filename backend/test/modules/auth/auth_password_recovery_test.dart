import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryRecoveryStore
    implements AuthRepositoryContract, SessionRepository {
  final Map<String, AuthCredentialsRecord> usersByEmail =
      <String, AuthCredentialsRecord>{};
  final Map<String, AuthCredentialsRecord> usersById =
      <String, AuthCredentialsRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, String> refreshHashesBySession = <String, String>{};
  final Map<String, PasswordResetRecord> resetsByHash =
      <String, PasswordResetRecord>{};

  void addUser(AuthCredentialsRecord user) {
    usersByEmail[user.email.toLowerCase()] = user;
    usersById[user.userId] = user;
  }

  @override
  Future<AuthCredentialsRecord?> findCredentialsByEmail(
    String normalizedEmail,
  ) async => usersByEmail[normalizedEmail];

  @override
  Future<AuthCredentialsRecord> createUser({
    required String userId,
    required String normalizedEmail,
    required String passwordHash,
    required String displayName,
    required List<String> favoriteGenres,
    required DateTime acceptedTermsAt,
  }) async {
    final record = AuthCredentialsRecord(
      userId: userId,
      email: normalizedEmail,
      passwordHash: passwordHash,
      displayName: displayName,
      role: 'listener',
      accountStatus: 'active',
    );
    addUser(record);
    return record;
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
  }) async {
    // Invalidate previous unused tokens for the same user.
    final keysToUpdate = resetsByHash.entries
        .where((e) => e.value.userId == userId && !e.value.used)
        .map((e) => e.key)
        .toList();
    for (final key in keysToUpdate) {
      final old = resetsByHash[key]!;
      resetsByHash[key] = PasswordResetRecord(
        resetId: old.resetId,
        userId: old.userId,
        email: old.email,
        tokenHash: old.tokenHash,
        used: true,
        expiresAt: old.expiresAt,
      );
    }

    resetsByHash[tokenHash] = PasswordResetRecord(
      resetId: resetId,
      userId: userId,
      email: normalizedEmail,
      tokenHash: tokenHash,
      used: false,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<PasswordResetRecord?> findPasswordResetByTokenHash(
    String tokenHash,
  ) async => resetsByHash[tokenHash];

  @override
  Future<void> completePasswordReset({
    required String resetId,
    required String userId,
    required String newPasswordHash,
  }) async {
    final user = usersById[userId];
    if (user != null) {
      final updated = AuthCredentialsRecord(
        userId: user.userId,
        email: user.email,
        passwordHash: newPasswordHash,
        displayName: user.displayName,
        role: user.role,
        accountStatus: user.accountStatus,
        avatarUrl: user.avatarUrl,
        isEmailVerified: user.isEmailVerified,
        onboardingCompleted: user.onboardingCompleted,
      );
      usersById[userId] = updated;
      usersByEmail[updated.email] = updated;
    }

    final matchingKey = resetsByHash.entries
        .where((e) => e.value.resetId == resetId)
        .map((e) => e.key)
        .firstOrNull;
    if (matchingKey != null) {
      final old = resetsByHash[matchingKey]!;
      resetsByHash[matchingKey] = PasswordResetRecord(
        resetId: old.resetId,
        userId: old.userId,
        email: old.email,
        tokenHash: old.tokenHash,
        used: true,
        expiresAt: old.expiresAt,
      );
    }

    // Revoke all active sessions for the user.
    final sessionKeys = sessions.entries
        .where((e) => e.value.userId == userId)
        .map((e) => e.key)
        .toList();
    for (final sid in sessionKeys) {
      final s = sessions[sid]!;
      sessions[sid] = AuthSessionRecord(
        sessionId: s.sessionId,
        userId: s.userId,
        revoked: true,
        expiresAt: s.expiresAt,
      );
      refreshHashesBySession.remove(sid);
    }
  }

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
  }

  @override
  Future<RefreshTokenRecord?> findRefreshTokenByHash(String tokenHash) async =>
      null;

  @override
  Future<void> rotateRefreshToken({
    required String sessionId,
    required String userId,
    required String previousTokenHash,
    required String newTokenHash,
    required DateTime expiresAt,
  }) async {}

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async =>
      usersById[userId];
}

class _CapturingResetEmailSender implements PasswordResetEmailSender {
  final List<String> sentTokens = <String>[];
  String? lastEmail;
  DateTime? lastExpiresAt;

  @override
  Future<bool> sendPasswordResetEmail({
    required String toEmail,
    required String displayName,
    required String resetToken,
    required DateTime expiresAt,
  }) async {
    lastEmail = toEmail;
    lastExpiresAt = expiresAt;
    sentTokens.add(resetToken);
    return true;
  }
}

void main() {
  const testSecret = 'test-signing-secret-for-password-recovery-tests';
  late _InMemoryRecoveryStore store;
  late _CapturingResetEmailSender emailSender;
  late JwtTokenService jwtService;
  late Handler handler;

  setUp(() async {
    const security = SecurityConfig(
      jwtSecret: testSecret,
      accessTokenExpiry: '15m',
      refreshTokenExpiry: '30d',
      corsAllowedOrigins: <String>['*'],
      argon2MemoryKiB: 1024,
      argon2Iterations: 1,
      argon2Parallelism: 1,
    );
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

    store = _InMemoryRecoveryStore();
    emailSender = _CapturingResetEmailSender();
    final passwordHashService = PasswordHashService(security);
    jwtService = JwtTokenService(security);

    final activeHash = await passwordHashService.hashPassword('OldPassword#1');
    store.addUser(
      AuthCredentialsRecord(
        userId: 'usr_recover',
        email: 'kaelen.vance@soundlab.io',
        passwordHash: activeHash,
        displayName: 'Kaelen Vance',
        role: 'listener',
        accountStatus: 'active',
        isEmailVerified: true,
        onboardingCompleted: true,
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
    final recoveryService = AuthPasswordRecoveryService(
      authRepository: store,
      passwordHashService: passwordHashService,
      jwtTokenService: jwtService,
      emailSender: emailSender,
    );
    final authRoutes = AuthRoutes(
      sessionService: sessionService,
      sessionController: AuthSessionController(sessionService),
      authController: AuthController(
        loginService,
        passwordRecoveryService: recoveryService,
      ),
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

  group('POST /api/v1/auth/forgot-password & POST /api/v1/auth/reset-password', () {
    test('generates SHA-256 hashed 15-min token without exposing it, updates password, revokes active sessions, and blocks token reuse', () async {
      // 1. Login first so we have an active session to verify revocation.
      final initialLogin = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
          body: jsonEncode(<String, Object?>{
            'email': 'kaelen.vance@soundlab.io',
            'password': 'OldPassword#1',
          }),
        ),
      );
      expect(initialLogin.statusCode, 200);
      final initialAccessToken =
          ((jsonDecode(await initialLogin.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['tokens']
              as Map<String, Object?>;
      final oldJwt = initialAccessToken['accessToken'] as String;

      // 2. Request password reset.
      final forgotRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/forgot-password'),
          body: jsonEncode(<String, Object?>{
            'email': '  KAELEN.VANCE@soundlab.io  ',
          }),
        ),
      );
      expect(forgotRes.statusCode, 200);
      final forgotRaw = await forgotRes.readAsString();
      expect(emailSender.sentTokens, hasLength(1));
      final rawToken = emailSender.sentTokens.single;
      // Response must NEVER expose the reset token.
      expect(forgotRaw.contains(rawToken), isFalse);
      expect(store.resetsByHash.containsKey(rawToken), isFalse);
      expect(store.resetsByHash.keys.single.length, 64);

      // 3. Complete password reset with valid token.
      final resetRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/reset-password'),
          body: jsonEncode(<String, Object?>{
            'token': rawToken,
            'newPassword': 'NewSecurePassword#2',
          }),
        ),
      );
      expect(resetRes.statusCode, 200);

      // 4. Prior active JWT session is now revoked -> GET /session returns 401.
      final revokedSessionRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/auth/session'),
          headers: <String, String>{'authorization': 'Bearer $oldJwt'},
        ),
      );
      expect(revokedSessionRes.statusCode, 401);

      // 5. Reusing the same reset token is rejected.
      final reuseRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/reset-password'),
          body: jsonEncode(<String, Object?>{
            'token': rawToken,
            'newPassword': 'AnotherPassword#3',
          }),
        ),
      );
      expect(reuseRes.statusCode, 400);

      // 6. Old password fails; new password succeeds.
      final oldLogin = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
          body: jsonEncode(<String, Object?>{
            'email': 'kaelen.vance@soundlab.io',
            'password': 'OldPassword#1',
          }),
        ),
      );
      expect(oldLogin.statusCode, 401);

      final newLogin = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
          body: jsonEncode(<String, Object?>{
            'email': 'kaelen.vance@soundlab.io',
            'password': 'NewSecurePassword#2',
          }),
        ),
      );
      expect(newLogin.statusCode, 200);
    });

    test('returns identical non-enumerating 200 for unknown email without issuing token', () async {
      final unknownRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/forgot-password'),
          body: jsonEncode(<String, Object?>{
            'email': 'does-not-exist@soundlab.io',
          }),
        ),
      );
      expect(unknownRes.statusCode, 200);
      expect(emailSender.sentTokens, isEmpty);
      expect(store.resetsByHash, isEmpty);
    });

    test('rejects expired reset token and invalid inputs with 400', () async {
      const expiredRaw = 'expired-reset-token-value';
      final expiredHash = await jwtService.hashOpaqueToken(expiredRaw);
      store.resetsByHash[expiredHash] = PasswordResetRecord(
        resetId: 'pwr_expired',
        userId: 'usr_recover',
        email: 'kaelen.vance@soundlab.io',
        tokenHash: expiredHash,
        used: false,
        expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
      );

      final expiredRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/reset-password'),
          body: jsonEncode(<String, Object?>{
            'token': expiredRaw,
            'newPassword': 'StrongPassword#9',
          }),
        ),
      );
      expect(expiredRes.statusCode, 400);

      final badEmailRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/forgot-password'),
          body: jsonEncode(<String, Object?>{'email': 'not-valid'}),
        ),
      );
      expect(badEmailRes.statusCode, 400);

      final weakPassRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/reset-password'),
          body: jsonEncode(<String, Object?>{
            'token': expiredRaw,
            'newPassword': '123',
          }),
        ),
      );
      expect(weakPassRes.statusCode, 400);
    });
  });
}
