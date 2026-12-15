import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _MemSession {
  _MemSession({
    required this.sessionId,
    required this.userId,
    required this.label,
    required this.createdAt,
    required this.expiresAt,
  });

  final String sessionId;
  final String userId;
  final String label;
  final DateTime createdAt;
  final DateTime expiresAt;
  bool revoked = false;
}

class _InMemoryUserSecurityRepository implements UserSecurityRepository {
  _InMemoryUserSecurityRepository({
    required this.accounts,
    required this.sessions,
  });

  final Map<String, SecurityAccountRecord> accounts;
  final List<_MemSession> sessions;

  @override
  Future<SecurityAccountRecord?> findSecurityAccount(String userId) async {
    return accounts[userId];
  }

  @override
  Future<List<ActiveSessionView>> listActiveSessions({
    required String userId,
    required String? currentSessionId,
  }) async {
    final now = DateTime.now().toUtc();
    final active = sessions
        .where(
          (s) => s.userId == userId && !s.revoked && s.expiresAt.isAfter(now),
        )
        .map(
          (s) => ActiveSessionView(
            sessionId: s.sessionId,
            isCurrent:
                currentSessionId != null && s.sessionId == currentSessionId,
            label: s.label,
            createdAt: s.createdAt,
            expiresAt: s.expiresAt,
          ),
        )
        .toList();
    active.sort((a, b) => a.isCurrent ? -1 : (b.isCurrent ? 1 : 0));
    return active;
  }

  @override
  Future<bool> revokeOwnedSession({
    required String userId,
    required String sessionId,
  }) async {
    for (final s in sessions) {
      if (s.userId == userId && s.sessionId == sessionId && !s.revoked) {
        s.revoked = true;
        return true;
      }
    }
    return false;
  }

  @override
  Future<int> revokeOtherSessions({
    required String userId,
    required String? keepSessionId,
  }) async {
    var count = 0;
    for (final s in sessions) {
      if (s.userId == userId && !s.revoked && s.sessionId != keepSessionId) {
        s.revoked = true;
        count++;
      }
    }
    return count;
  }

  @override
  Future<void> updatePasswordAndRevokeOthers({
    required String userId,
    required String newPasswordHash,
    required String? keepSessionId,
  }) async {
    final existing = accounts[userId];
    if (existing != null) {
      accounts[userId] = SecurityAccountRecord(
        userId: existing.userId,
        email: existing.email,
        passwordHash: newPasswordHash,
        accountStatus: existing.accountStatus,
        isEmailVerified: existing.isEmailVerified,
        passwordUpdatedAt: DateTime.now().toUtc(),
        createdAt: existing.createdAt,
      );
    }
    await revokeOtherSessions(userId: userId, keepSessionId: keepSessionId);
  }

  @override
  Future<AccountDataExportModel?> buildAccountDataExport(String userId) async {
    final acc = accounts[userId];
    if (acc == null) return null;
    return AccountDataExportModel(
      exportedAt: DateTime.now().toUtc(),
      user: <String, Object?>{
        'userId': acc.userId,
        'email': acc.email,
        'isEmailVerified': acc.isEmailVerified,
      },
      preferences: const <String, Object?>{'darkMode': true},
      summary: const <String, int>{'playlistsCount': 1, 'likedTracksCount': 2},
      playlists: const <Map<String, Object?>>[
        <String, Object?>{'id': 'pl_1', 'title': 'Focus'},
      ],
      likedTrackIds: const <String>['trk_1', 'trk_2'],
      savedAlbumIds: const <String>[],
      followedArtistIds: const <String>[],
    );
  }

  @override
  Future<int> clearListeningHistory(String userId) async => 0;

  @override
  Future<int> clearSearchHistory(String userId) async => 0;

  @override
  Future<void> deleteAccountAndUserData(String userId) async {
    accounts.remove(userId);
    sessions.removeWhere((s) => s.userId == userId);
  }
}

class _StubPrefsRepo implements UserPreferencesRepository {
  @override
  Future<UserPreferencesModel?> findPreferencesByUserId(String userId) async =>
      null;

  @override
  Future<UserPreferencesModel?> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  }) async => null;
}

class _StubSessionRepo implements SessionRepository {
  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async => null;

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => null;
}

void main() {
  const testSecret = 'test-signing-secret-security-module';
  late Handler handler;
  late PasswordHashService hashService;
  late _InMemoryUserSecurityRepository securityRepo;

  String signToken(String userId, {String sessionId = 'ses_alice_1'}) {
    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': sessionId,
      'role': 'listener',
    });
    return jwt.sign(
      SecretKey(testSecret),
      expiresIn: const Duration(minutes: 15),
    );
  }

  setUp(() async {
    final env = EnvironmentConfig.fromMap(const <String, String>{
      'APP_ENV': 'test',
      'JWT_SECRET': testSecret,
      'ARGON2_MEMORY_KIB': '1024',
      'ARGON2_ITERATIONS': '1',
      'ARGON2_PARALLELISM': '1',
    });
    final config = AppConfig.fromEnvironment(env);
    hashService = PasswordHashService(config.security);
    final aliceHash = await hashService.hashPassword('CurrentPass123!');
    final bobHash = await hashService.hashPassword('BobPass123!');

    final now = DateTime.now().toUtc();
    securityRepo = _InMemoryUserSecurityRepository(
      accounts: <String, SecurityAccountRecord>{
        'usr_alice': SecurityAccountRecord(
          userId: 'usr_alice',
          email: 'alice@cadence.ai',
          passwordHash: aliceHash,
          accountStatus: 'active',
          isEmailVerified: true,
          createdAt: DateTime.utc(2025, 11, 1),
        ),
        'usr_bob': SecurityAccountRecord(
          userId: 'usr_bob',
          email: 'bob@cadence.ai',
          passwordHash: bobHash,
          accountStatus: 'active',
          isEmailVerified: true,
        ),
      },
      sessions: <_MemSession>[
        _MemSession(
          sessionId: 'ses_alice_1',
          userId: 'usr_alice',
          label: 'Primary Session',
          createdAt: now.subtract(const Duration(hours: 2)),
          expiresAt: now.add(const Duration(days: 7)),
        ),
        _MemSession(
          sessionId: 'ses_alice_2',
          userId: 'usr_alice',
          label: 'Web Session',
          createdAt: now.subtract(const Duration(hours: 5)),
          expiresAt: now.add(const Duration(days: 7)),
        ),
        _MemSession(
          sessionId: 'ses_bob_1',
          userId: 'usr_bob',
          label: 'Bob Session',
          createdAt: now.subtract(const Duration(hours: 1)),
          expiresAt: now.add(const Duration(days: 7)),
        ),
      ],
    );

    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: _StubSessionRepo(),
    );

    final userRoutes = UserRoutes(
      authSessionService: authSessionService,
      preferencesController: UserPreferencesController(
        UserPreferencesService(_StubPrefsRepo()),
      ),
      securityController: UserSecurityController(
        UserSecurityService(
          repository: securityRepo,
          passwordHashService: hashService,
        ),
      ),
    );

    final apiRouter = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(
          HealthController(
            config: config,
            databaseHealthCheck: DatabaseHealthCheck(
              MongoConnection.fromConfig(config),
            ),
          ),
        ),
        usersRouter: userRoutes.router,
      ),
    );
    handler = apiRouter.buildHandler();
  });

  test(
    'rejects unauthenticated requests across security endpoints with 401',
    () async {
      final endpoints = <Request>[
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/users/me/security'),
        ),
        Request(
          'POST',
          Uri.parse(
            'http://localhost:8080/api/v1/users/me/security/change-password',
          ),
        ),
        Request(
          'POST',
          Uri.parse(
            'http://localhost:8080/api/v1/users/me/security/sessions/revoke-others',
          ),
        ),
        Request(
          'DELETE',
          Uri.parse(
            'http://localhost:8080/api/v1/users/me/security/sessions/ses_1',
          ),
        ),
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/users/me/security/export'),
        ),
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/users/me/security/account'),
        ),
      ];

      for (final req in endpoints) {
        final res = await handler(req);
        expect(res.statusCode, 401);
      }
    },
  );

  test('GET /api/v1/users/me/security returns owner-scoped sessions without secrets', () async {
    final token = signToken('usr_alice', sessionId: 'ses_alice_1');
    final res = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost:8080/api/v1/users/me/security'),
        headers: <String, String>{'authorization': 'Bearer $token'},
      ),
    );
    expect(res.statusCode, 200);
    final raw = await res.readAsString();
    expect(raw, isNot(contains(r'$argon2id$')));
    expect(raw, isNot(contains('ses_bob_1')));

    final data =
        (jsonDecode(raw) as Map<String, Object?>)['data']
            as Map<String, Object?>;
    expect(data.containsKey('passwordHash'), isFalse);
    expect(data['email'], 'alice@cadence.ai');
    expect(data['activeSessionsCount'], 2);
    final sessions = data['sessions'] as List;
    expect((sessions.first as Map)['sessionId'], 'ses_alice_1');
    expect((sessions.first as Map)['isCurrent'], isTrue);
  });

  test('POST /api/v1/users/me/security/change-password verifies current password, updates hash, and revokes other sessions', () async {
    final token = signToken('usr_alice', sessionId: 'ses_alice_1');

    // Wrong current password -> 401
    final bad = await handler(
      Request(
        'POST',
        Uri.parse(
          'http://localhost:8080/api/v1/users/me/security/change-password',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $token',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, Object?>{
          'currentPassword': 'WrongPassword!',
          'newPassword': 'NewPassword456!',
        }),
      ),
    );
    expect(bad.statusCode, 401);

    // Valid change -> 200 & revokes ses_alice_2 while keeping ses_alice_1
    final ok = await handler(
      Request(
        'POST',
        Uri.parse(
          'http://localhost:8080/api/v1/users/me/security/change-password',
        ),
        headers: <String, String>{
          'authorization': 'Bearer $token',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, Object?>{
          'currentPassword': 'CurrentPass123!',
          'newPassword': 'NewPassword456!',
        }),
      ),
    );
    expect(ok.statusCode, 200);

    final updatedAccount = securityRepo.accounts['usr_alice']!;
    expect(
      await hashService.verifyPassword(
        password: 'NewPassword456!',
        encodedHash: updatedAccount.passwordHash,
      ),
      isTrue,
    );
    final remaining = await securityRepo.listActiveSessions(
      userId: 'usr_alice',
      currentSessionId: 'ses_alice_1',
    );
    expect(remaining.length, 1);
    expect(remaining.single.sessionId, 'ses_alice_1');
  });

  test('session revocation enforces ownership (blocks revoking Bob session & current session)', () async {
    final token = signToken('usr_alice', sessionId: 'ses_alice_1');

    // Cannot revoke current session -> 400
    final selfRes = await handler(
      Request(
        'DELETE',
        Uri.parse(
          'http://localhost:8080/api/v1/users/me/security/sessions/ses_alice_1',
        ),
        headers: <String, String>{'authorization': 'Bearer $token'},
      ),
    );
    expect(selfRes.statusCode, 400);

    // Cannot revoke Bob's session -> 404
    final bobRes = await handler(
      Request(
        'DELETE',
        Uri.parse(
          'http://localhost:8080/api/v1/users/me/security/sessions/ses_bob_1',
        ),
        headers: <String, String>{'authorization': 'Bearer $token'},
      ),
    );
    expect(bobRes.statusCode, 404);

    // Revoke own non-current session -> 200
    final ownRes = await handler(
      Request(
        'DELETE',
        Uri.parse(
          'http://localhost:8080/api/v1/users/me/security/sessions/ses_alice_2',
        ),
        headers: <String, String>{'authorization': 'Bearer $token'},
      ),
    );
    expect(ownRes.statusCode, 200);
    expect(
      securityRepo.sessions
          .firstWhere((s) => s.sessionId == 'ses_bob_1')
          .revoked,
      isFalse,
    );
  });

  test('export returns sanitized JSON and DELETE /account requires password + DELETE confirmation', () async {
    final token = signToken('usr_alice', sessionId: 'ses_alice_1');

    final exportRes = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost:8080/api/v1/users/me/security/export'),
        headers: <String, String>{'authorization': 'Bearer $token'},
      ),
    );
    expect(exportRes.statusCode, 200);
    final exportBody = await exportRes.readAsString();
    expect(exportBody, contains('alice@cadence.ai'));
    expect(exportBody, isNot(contains('passwordHash')));
    expect(exportBody, isNot(contains('bob@cadence.ai')));

    // Wrong confirmation -> 400
    final badConfirm = await handler(
      Request(
        'DELETE',
        Uri.parse('http://localhost:8080/api/v1/users/me/security/account'),
        headers: <String, String>{
          'authorization': 'Bearer $token',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, Object?>{
          'currentPassword': 'CurrentPass123!',
          'confirmation': 'delete',
        }),
      ),
    );
    expect(badConfirm.statusCode, 400);

    // Wrong password -> 401
    final badPass = await handler(
      Request(
        'DELETE',
        Uri.parse('http://localhost:8080/api/v1/users/me/security/account'),
        headers: <String, String>{
          'authorization': 'Bearer $token',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, Object?>{
          'currentPassword': 'WrongPassword!',
          'confirmation': 'DELETE',
        }),
      ),
    );
    expect(badPass.statusCode, 401);

    // Valid deletion -> 200 & Bob untouched
    final okDelete = await handler(
      Request(
        'DELETE',
        Uri.parse('http://localhost:8080/api/v1/users/me/security/account'),
        headers: <String, String>{
          'authorization': 'Bearer $token',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, Object?>{
          'currentPassword': 'CurrentPass123!',
          'confirmation': 'DELETE',
        }),
      ),
    );
    expect(okDelete.statusCode, 200);
    expect(securityRepo.accounts.containsKey('usr_alice'), isFalse);
    expect(securityRepo.accounts.containsKey('usr_bob'), isTrue);
  });
}
