import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryRegistrationStore
    implements AuthRepositoryContract, SessionRepository {
  final Map<String, AuthCredentialsRecord> usersByEmail =
      <String, AuthCredentialsRecord>{};
  final Map<String, AuthCredentialsRecord> usersById =
      <String, AuthCredentialsRecord>{};
  final Map<String, List<String>> genresByUserId = <String, List<String>>{};
  final Map<String, DateTime> termsByUserId = <String, DateTime>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, String> refreshHashesBySession = <String, String>{};
  final Map<String, EmailVerificationRecord> verificationsByHash =
      <String, EmailVerificationRecord>{};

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
    final record = AuthCredentialsRecord(
      userId: userId,
      email: normalizedEmail,
      passwordHash: passwordHash,
      displayName: displayName,
      role: 'listener',
      accountStatus: 'active',
      isEmailVerified: false,
      onboardingCompleted: false,
    );
    usersByEmail[normalizedEmail] = record;
    usersById[userId] = record;
    genresByUserId[userId] = List<String>.from(favoriteGenres);
    termsByUserId[userId] = acceptedTermsAt;
    return record;
  }

  @override
  Future<void> createEmailVerification({
    required String verificationId,
    required String userId,
    required String normalizedEmail,
    required String tokenHash,
    required DateTime expiresAt,
  }) async {
    verificationsByHash[tokenHash] = EmailVerificationRecord(
      verificationId: verificationId,
      userId: userId,
      email: normalizedEmail,
      tokenHash: tokenHash,
      used: false,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<EmailVerificationRecord?> findEmailVerificationByTokenHash(
    String tokenHash,
  ) async {
    return verificationsByHash[tokenHash];
  }

  @override
  Future<void> markEmailVerified({
    required String verificationId,
    required String userId,
  }) async {
    final matchingHash = verificationsByHash.entries
        .where((e) => e.value.verificationId == verificationId)
        .map((e) => e.key)
        .firstOrNull;
    if (matchingHash != null) {
      final old = verificationsByHash[matchingHash]!;
      verificationsByHash[matchingHash] = EmailVerificationRecord(
        verificationId: old.verificationId,
        userId: old.userId,
        email: old.email,
        tokenHash: old.tokenHash,
        used: true,
        expiresAt: old.expiresAt,
      );
    }
    final user = usersById[userId];
    if (user != null) {
      final updated = AuthCredentialsRecord(
        userId: user.userId,
        email: user.email,
        passwordHash: user.passwordHash,
        displayName: user.displayName,
        role: user.role,
        accountStatus: user.accountStatus,
        avatarUrl: user.avatarUrl,
        isEmailVerified: true,
        onboardingCompleted: user.onboardingCompleted,
      );
      usersById[userId] = updated;
      usersByEmail[updated.email] = updated;
    }
  }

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

class _CapturingVerificationEmailSender implements VerificationEmailSender {
  String? lastEmail;
  String? lastToken;

  @override
  Future<bool> sendVerificationEmail({
    required String toEmail,
    required String displayName,
    required String verificationToken,
    required DateTime expiresAt,
  }) async {
    lastEmail = toEmail;
    lastToken = verificationToken;
    return true;
  }
}

void main() {
  const testSecret = 'test-signing-secret-for-auth-registration-tests';
  late _InMemoryRegistrationStore store;
  late _CapturingVerificationEmailSender emailSender;
  late Handler handler;

  setUp(() {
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

    store = _InMemoryRegistrationStore();
    emailSender = _CapturingVerificationEmailSender();
    final passwordHashService = PasswordHashService(security);
    final jwtService = JwtTokenService(security);
    final sessionService = AuthSessionService(
      tokenService: jwtService,
      sessionRepository: store,
    );
    final loginService = AuthLoginService(
      authRepository: store,
      passwordHashService: passwordHashService,
      jwtTokenService: jwtService,
    );
    final registrationService = AuthRegistrationService(
      authRepository: store,
      passwordHashService: passwordHashService,
      jwtTokenService: jwtService,
      verificationEmailSender: emailSender,
    );
    final authRoutes = AuthRoutes(
      sessionService: sessionService,
      sessionController: AuthSessionController(sessionService),
      authController: AuthController(
        loginService,
        registrationService: registrationService,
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

  group('POST /api/v1/auth/register & POST /api/v1/auth/verify-email', () {
    test('registers user with Argon2id hash, creates hashed verification token & JWT session, verifies email, and allows subsequent login', () async {
      final registerRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/register'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{
            'displayName': '  Elena Vance  ',
            'email': '  Curator@Soundscape.FM ',
            'password': 'HarmonicSecret#40',
            'favoriteGenres': <String>[
              'Ambient & Lo-Fi',
              'Pop',
              'ambient & lo-fi',
            ],
            'acceptedTerms': true,
          }),
        ),
      );

      expect(registerRes.statusCode, 201);
      final body =
          jsonDecode(await registerRes.readAsString()) as Map<String, Object?>;
      expect(body['success'], isTrue);

      final data = body['data'] as Map<String, Object?>;
      final user = data['user'] as Map<String, Object?>;
      final tokens = data['tokens'] as Map<String, Object?>;
      final verification = data['emailVerification'] as Map<String, Object?>;

      expect(user['email'], 'curator@soundscape.fm');
      expect(user['displayName'], 'Elena Vance');
      expect(user['role'], 'listener');
      expect(user['accountStatus'], 'active');
      expect(user['isEmailVerified'], isFalse);
      expect(user['onboardingCompleted'], isFalse);
      expect(user.containsKey('passwordHash'), isFalse);

      expect(verification['status'], 'pending');
      expect(verification['emailDispatched'], isTrue);

      final userId = user['id'] as String;
      expect(store.genresByUserId[userId], <String>['Ambient & Lo-Fi', 'Pop']);
      expect(store.termsByUserId[userId], isNotNull);

      // Password stored as Argon2id PHC hash, never plaintext.
      final storedUser = store.usersByEmail['curator@soundscape.fm']!;
      expect(storedUser.passwordHash.startsWith(r'$argon2id$v=19$'), isTrue);
      expect(storedUser.passwordHash.contains('HarmonicSecret#40'), isFalse);

      // Raw verification token is never stored directly; only SHA-256 hash is persisted.
      final rawToken = emailSender.lastToken!;
      expect(rawToken, isNotEmpty);
      expect(store.verificationsByHash.containsKey(rawToken), isFalse);
      expect(store.verificationsByHash.keys.single.length, 64);

      // Issued access token validates on GET /api/v1/auth/session.
      final accessToken = tokens['accessToken'] as String;
      final sessionRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/auth/session'),
          headers: <String, String>{'authorization': 'Bearer $accessToken'},
        ),
      );
      expect(sessionRes.statusCode, 200);

      // Verify email with issued token.
      final verifyRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/verify-email'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{'token': rawToken}),
        ),
      );
      expect(verifyRes.statusCode, 200);
      expect(store.usersById[userId]!.isEmailVerified, isTrue);

      // Reusing the same verification token is rejected.
      final reuseRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/verify-email'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{'token': rawToken}),
        ),
      );
      expect(reuseRes.statusCode, 400);

      // Subsequent sign-in succeeds with the registered credentials.
      final loginRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{
            'email': 'curator@soundscape.fm',
            'password': 'HarmonicSecret#40',
          }),
        ),
      );
      expect(loginRes.statusCode, 200);
    });

    test(
      'returns 409 conflict for duplicate email (case-insensitive)',
      () async {
        Future<Response> register(String email) async => handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/auth/register'),
            body: jsonEncode(<String, Object?>{
              'displayName': 'Elena Vance',
              'email': email,
              'password': 'StrongPassword1!',
              'acceptedTerms': true,
            }),
          ),
        );

        final first = await register('duplicate@cadence.ai');
        expect(first.statusCode, 201);

        final second = await register('DUPLICATE@cadence.ai');
        expect(second.statusCode, 409);
        final err =
            (jsonDecode(await second.readAsString())
                    as Map<String, Object?>)['error']
                as Map<String, Object?>;
        expect(err['code'], 'email_already_in_use');
      },
    );

    test('returns 400 for missing terms, weak password, invalid email, or short name', () async {
      final noTerms = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/register'),
          body: jsonEncode(<String, Object?>{
            'displayName': 'Elena Vance',
            'email': 'a@cadence.ai',
            'password': 'StrongPassword1!',
            'acceptedTerms': false,
          }),
        ),
      );
      expect(noTerms.statusCode, 400);

      final weakPassword = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/register'),
          body: jsonEncode(<String, Object?>{
            'displayName': 'Elena Vance',
            'email': 'b@cadence.ai',
            'password': 'short',
            'acceptedTerms': true,
          }),
        ),
      );
      expect(weakPassword.statusCode, 400);

      final badEmail = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/register'),
          body: jsonEncode(<String, Object?>{
            'displayName': 'Elena Vance',
            'email': 'not-an-email',
            'password': 'StrongPassword1!',
            'acceptedTerms': true,
          }),
        ),
      );
      expect(badEmail.statusCode, 400);

      final shortName = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/register'),
          body: jsonEncode(<String, Object?>{
            'displayName': 'A',
            'email': 'c@cadence.ai',
            'password': 'StrongPassword1!',
            'acceptedTerms': true,
          }),
        ),
      );
      expect(shortName.statusCode, 400);
    });
  });
}
