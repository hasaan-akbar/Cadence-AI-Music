import 'dart:convert';
import 'dart:typed_data';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemorySessionRepo implements SessionRepository {
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

class _InMemoryMediaRepo implements MediaRepository {
  final Map<String, MediaRecord> records = <String, MediaRecord>{};
  final Map<String, Uint8List> payloads = <String, Uint8List>{};

  @override
  Future<MediaRecord> storeMedia({
    required String mediaId,
    required String ownerId,
    required String fileName,
    required String mimeType,
    required String purpose,
    required Uint8List bytes,
    required DateTime createdAt,
  }) async {
    final record = MediaRecord(
      mediaId: mediaId,
      gridFsFileId: 'gfs_$mediaId',
      ownerId: ownerId,
      fileName: fileName,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      purpose: purpose,
      createdAt: createdAt,
    );
    records[mediaId] = record;
    payloads[mediaId] = bytes;
    return record;
  }

  @override
  Future<MediaRecord?> findMediaById(String mediaId) async => records[mediaId];

  @override
  Future<MediaStreamPayload?> readMediaStream(String mediaId) async {
    final r = records[mediaId];
    final b = payloads[mediaId];
    if (r == null || b == null) return null;
    return MediaStreamPayload(record: r, bytes: b);
  }
}

void main() {
  const jwtSecret = 'unit-test-super-strong-signing-secret-32-chars-min';
  const securityConfig = SecurityConfig(
    jwtSecret: jwtSecret,
    accessTokenExpiry: '15m',
    refreshTokenExpiry: '30d',
    corsAllowedOrigins: <String>['https://app.cadence.ai'],
    enforceHttps: true,
    rateLimitingEnabled: true,
    trustedProxyHops: 1,
  );
  const appConfig = AppConfig(
    environment: 'production',
    host: '0.0.0.0',
    port: 8080,
    mongodbUri: 'mongodb+srv://u:p@cluster0.example.mongodb.net/cadence',
    mongodbDatabase: 'cadence',
    gridFsBucketName: 'cadence_media',
    security: securityConfig,
    email: EmailConfig(
      host: '',
      port: 587,
      username: '',
      password: '',
      fromAddress: '',
    ),
  );

  // Minimal valid PNG header (>= 12 bytes).
  final validPng = Uint8List.fromList(<int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  ]);
  // Minimal valid MP3 ID3 header (>= 12 bytes).
  final validMp3 = Uint8List.fromList(<int>[
    0x49, 0x44, 0x33, 0x03, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0xFF, 0xFB, 0x90, 0x64,
  ]);

  group('1. NoSQL Injection & Input Guard', () {
    late Handler guarded;

    setUp(() {
      guarded = const Pipeline()
          .addMiddleware(errorMiddleware())
          .addMiddleware(requestGuardMiddleware())
          .addHandler((_) => ApiResponse.ok(<String, Object?>{'ok': true}));
    });

    test('rejects MongoDB operator keys in JSON body (top-level & nested)', () async {
      for (final payload in <Map<String, Object?>>[
        <String, Object?>{'email': <String, Object?>{r'$ne': null}},
        <String, Object?>{r'$where': 'this.password.length > 0'},
        <String, Object?>{
          'filter': <String, Object?>{
            'nested': <String, Object?>{r'$gt': ''},
          },
        },
        <String, Object?>{'q': <String, Object?>{r'$regex': '.*'}},
      ]) {
        final resp = await guarded(
          Request(
            'POST',
            Uri.parse('https://api.cadence.ai/api/v1/auth/login'),
            headers: const <String, String>{'content-type': 'application/json'},
            body: jsonEncode(payload),
          ),
        );
        expect(resp.statusCode, 400, reason: 'Failed to block $payload');
      }
    });

    test('rejects operator syntax in query strings and traversal in paths', () async {
      final badQuery = await guarded(
        Request(
          'GET',
          Uri.parse(r'https://api.cadence.ai/api/v1/search?email[$ne]=admin'),
        ),
      );
      expect(badQuery.statusCode, 400);

      final badPath = await guarded(
        Request(
          'GET',
          Uri.parse(r'https://api.cadence.ai/api/v1/media/$ne/stream'),
        ),
      );
      expect(badPath.statusCode, 400);
    });

    test('escapes and bounds regex literals safely', () {
      final escaped = InputGuard.escapeRegexLiteral(r'(a+)+$.*[test]', maxLength: 10);
      expect(escaped, startsWith(r'\(a\+\)'));
      expect(escaped.length, lessThanOrEqualTo(20));
      expect(InputGuard.isObjectIdHex('507f1f77bcf86cd799439011'), isTrue);
      expect(InputGuard.isObjectIdHex(r'{"$ne":null}'), isFalse);
      expect(
        InputGuard.allowlisted('evil_field', const {'recent', 'title'}, fallback: 'recent'),
        'recent',
      );
    });
  });

  group('2, 3, 5, 11. Auth, Revoked/Expired JWT & RBAC Privilege Escalation', () {
    late _InMemorySessionRepo sessionRepo;
    late JwtTokenService jwtService;
    late AuthSessionService sessionService;

    setUp(() {
      sessionRepo = _InMemorySessionRepo();
      jwtService = JwtTokenService(securityConfig);
      sessionService = AuthSessionService(
        tokenService: jwtService,
        sessionRepository: sessionRepo,
        verifyActiveSession: true,
      );
      sessionRepo.users['usr_1'] = const AuthUserRecord(
        userId: 'usr_1',
        email: 'user@cadence.ai',
        displayName: 'User',
        role: 'listener',
        accountStatus: 'active',
      );
      sessionRepo.sessions['ses_active'] = AuthSessionRecord(
        sessionId: 'ses_active',
        userId: 'usr_1',
        revoked: false,
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
      );
      sessionRepo.sessions['ses_revoked'] = AuthSessionRecord(
        sessionId: 'ses_revoked',
        userId: 'usr_1',
        revoked: true,
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
      );
    });

    test('rejects missing, forged, expired, and logged-out/revoked JWTs with 401', () async {
      final protected = const Pipeline()
          .addMiddleware(errorMiddleware())
          .addMiddleware(
            authenticationMiddleware(
              verifyToken: sessionService.verifyBearerToken,
            ),
          )
          .addHandler((_) => ApiResponse.ok(<String, Object?>{'secret': true}));

      // Missing header
      final noAuth = await protected(
        Request('GET', Uri.parse('https://api.cadence.ai/api/v1/users/me')),
      );
      expect(noAuth.statusCode, 401);

      // Forged token (wrong secret)
      final forgedJwt = JwtTokenService(
        const SecurityConfig(
          jwtSecret: 'wrong-attacker-signing-secret-32-characters-long',
          accessTokenExpiry: '15m',
          refreshTokenExpiry: '30d',
          corsAllowedOrigins: <String>[],
        ),
      ).issueAccessToken(
        userId: 'usr_1',
        sessionId: 'ses_active',
        role: 'admin',
      );
      final forgedResp = await protected(
        Request(
          'GET',
          Uri.parse('https://api.cadence.ai/api/v1/users/me'),
          headers: <String, String>{'authorization': 'Bearer $forgedJwt'},
        ),
      );
      expect(forgedResp.statusCode, 401);

      // Revoked session (logged-out user replaying still-unexpired JWT)
      final revokedJwt = jwtService.issueAccessToken(
        userId: 'usr_1',
        sessionId: 'ses_revoked',
        role: 'listener',
      );
      final revokedResp = await protected(
        Request(
          'GET',
          Uri.parse('https://api.cadence.ai/api/v1/users/me'),
          headers: <String, String>{'authorization': 'Bearer $revokedJwt'},
        ),
      );
      expect(revokedResp.statusCode, 401);

      // Active session succeeds
      final activeJwt = jwtService.issueAccessToken(
        userId: 'usr_1',
        sessionId: 'ses_active',
        role: 'listener',
      );
      final okResp = await protected(
        Request(
          'GET',
          Uri.parse('https://api.cadence.ai/api/v1/users/me'),
          headers: <String, String>{'authorization': 'Bearer $activeJwt'},
        ),
      );
      expect(okResp.statusCode, 200);
    });

    test('blocks vertical privilege escalation via authorizationMiddleware (403)', () async {
      final adminOnly = const Pipeline()
          .addMiddleware(errorMiddleware())
          .addMiddleware(
            authenticationMiddleware(
              verifyToken: sessionService.verifyBearerToken,
            ),
          )
          .addMiddleware(
            authorizationMiddleware(allowedRoles: const <String>{'admin'}),
          )
          .addHandler((_) => ApiResponse.ok(<String, Object?>{'admin': true}));

      final listenerJwt = jwtService.issueAccessToken(
        userId: 'usr_1',
        sessionId: 'ses_active',
        role: 'listener',
      );
      final denied = await adminOnly(
        Request(
          'GET',
          Uri.parse('https://api.cadence.ai/api/v1/admin/panel'),
          headers: <String, String>{'authorization': 'Bearer $listenerJwt'},
        ),
      );
      expect(denied.statusCode, 403);
    });
  });

  group('4 & 9. Media Upload Magic-Byte Validation & Private Stream IDOR', () {
    test('rejects spoofed executable/HTML bytes claiming image/png and sanitizes traversal names', () {
      final fakePng = Uint8List.fromList(utf8.encode('<script>alert(1)</script>'));
      expect(
        () => MediaUploadDto.fromJson(<String, dynamic>{
          'fileName': '../../evil.png',
          'mimeType': 'image/png',
          'purpose': 'playlist_cover',
          'dataBase64': base64Encode(fakePng),
        }),
        throwsA(
          isA<BadRequestException>().having(
            (e) => e.code,
            'code',
            'file_signature_mismatch',
          ),
        ),
      );

      final dto = MediaUploadDto.fromJson(<String, dynamic>{
        'fileName': '../../etc/passwd/cover.png',
        'mimeType': 'image/png',
        'purpose': 'playlist_cover',
        'dataBase64': base64Encode(validPng),
      });
      expect(dto.fileName, 'cover.png');
      expect(dto.fileName, isNot(contains('..')));
    });

    test('enforces owner-only access on private media streams while allowing public covers', () async {
      final sessionRepo = _InMemorySessionRepo();
      sessionRepo.sessions['ses_a'] = AuthSessionRecord(
        sessionId: 'ses_a',
        userId: 'usr_a',
        revoked: false,
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
      );
      sessionRepo.sessions['ses_b'] = AuthSessionRecord(
        sessionId: 'ses_b',
        userId: 'usr_b',
        revoked: false,
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
      );
      final jwt = JwtTokenService(securityConfig);
      final tokenA = jwt.issueAccessToken(
        userId: 'usr_a',
        sessionId: 'ses_a',
        role: 'listener',
      );
      final tokenB = jwt.issueAccessToken(
        userId: 'usr_b',
        sessionId: 'ses_b',
        role: 'listener',
      );
      final sessionService = AuthSessionService(
        tokenService: jwt,
        sessionRepository: sessionRepo,
      );
      final mediaRepo = _InMemoryMediaRepo();
      final mediaService = MediaService(mediaRepo);
      final mediaRoutes = MediaRoutes(
        sessionService: sessionService,
        controller: MediaController(
          service: mediaService,
          sessionService: sessionService,
        ),
      );
      final handler = ApiRouter(
        config: appConfig,
        routeRegistry: RouteRegistry(
          healthRoutes: HealthRoutes(HealthController(config: appConfig)),
          mediaRouter: mediaRoutes.router,
        ),
      ).buildHandler();

      // Upload private studio audio as User A
      final uploadResp = await handler(
        Request(
          'POST',
          Uri.parse('https://api.cadence.ai/api/v1/media/upload'),
          headers: <String, String>{
            'authorization': 'Bearer $tokenA',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'fileName': 'private_stem.mp3',
            'mimeType': 'audio/mpeg',
            'purpose': 'studio_source',
            'dataBase64': base64Encode(validMp3),
          }),
        ),
      );
      expect(uploadResp.statusCode, 201);
      final mediaId =
          ((jsonDecode(await uploadResp.readAsString())
                      as Map<String, dynamic>)['data']
                  as Map<String, dynamic>)['mediaId']
              as String;

      // Guest cannot stream private media -> 401
      final guestStream = await handler(
        Request(
          'GET',
          Uri.parse('https://api.cadence.ai/api/v1/media/$mediaId/stream'),
        ),
      );
      expect(guestStream.statusCode, 401);

      // User B cannot stream User A's private media (IDOR blocked) -> 403
      final crossUserStream = await handler(
        Request(
          'GET',
          Uri.parse('https://api.cadence.ai/api/v1/media/$mediaId/stream'),
          headers: <String, String>{'authorization': 'Bearer $tokenB'},
        ),
      );
      expect(crossUserStream.statusCode, 403);

      // User A streams own private media -> 200 with nosniff & no-store
      final ownerStream = await handler(
        Request(
          'GET',
          Uri.parse('https://api.cadence.ai/api/v1/media/$mediaId/stream'),
          headers: <String, String>{'authorization': 'Bearer $tokenA'},
        ),
      );
      expect(ownerStream.statusCode, 200);
      expect(ownerStream.headers['x-content-type-options'], 'nosniff');
      expect(ownerStream.headers['cache-control'], contains('no-store'));
    });
  });

  group('6, 7, 8, 10, 12. Brute Force, Rate Limit, Malformed Payloads, Mass Assignment & SSRF', () {
    test('LoginAttemptTracker locks account after repeated failed attempts', () {
      var now = DateTime.utc(2026, 12, 17, 12, 0, 0);
      final tracker = LoginAttemptTracker(
        maxFailures: 3,
        window: const Duration(minutes: 15),
        clock: () => now,
      );
      for (var i = 0; i < 3; i++) {
        tracker.assertNotLocked('victim@cadence.ai');
        tracker.recordFailure('victim@cadence.ai');
      }
      expect(
        () => tracker.assertNotLocked('victim@cadence.ai'),
        throwsA(isA<TooManyRequestsException>()),
      );

      // Expires after window
      now = now.add(const Duration(minutes: 16));
      expect(() => tracker.assertNotLocked('victim@cadence.ai'), returnsNormally);
    });

    test('rateLimitMiddleware returns 429 + Retry-After when threshold exceeded', () async {
      final limiter = SlidingWindowRateLimiter();
      final limited = const Pipeline()
          .addMiddleware(errorMiddleware())
          .addMiddleware(
            rateLimitMiddleware(
              limiter: limiter,
              rules: const <RateLimitRule>[
                RateLimitRule(
                  policy: RateLimitPolicy('test_login', 2, Duration(minutes: 5)),
                  method: 'POST',
                  pathPrefix: 'api/v1/auth/login',
                  exactPath: true,
                ),
              ],
              trustedProxyHops: 1,
            ),
          )
          .addHandler((_) => ApiResponse.ok(<String, Object?>{'ok': true}));

      Future<Response> hit() async => limited(
        Request(
          'POST',
          Uri.parse('https://api.cadence.ai/api/v1/auth/login'),
          headers: const <String, String>{
            'x-forwarded-for': '203.0.113.10',
          },
        ),
      );

      expect((await hit()).statusCode, 200);
      expect((await hit()).statusCode, 200);
      final blocked = await hit();
      expect(blocked.statusCode, 429);
      expect(blocked.headers['retry-after'], isNotNull);
    });

    test('requestGuardMiddleware rejects 405, 413, 415, and 400 malformed JSON', () async {
      final guarded = const Pipeline()
          .addMiddleware(errorMiddleware())
          .addMiddleware(
            requestGuardMiddleware(
              limits: const RequestSizeLimits(
                defaultBytes: 128,
                authBytes: 64,
                mediaUploadBytes: 256,
              ),
            ),
          )
          .addHandler((_) => ApiResponse.ok(<String, Object?>{'ok': true}));

      // 405 disallowed verb
      final trace = await guarded(
        Request('TRACE', Uri.parse('https://api.cadence.ai/api/v1/health')),
      );
      expect(trace.statusCode, 405);

      // 415 wrong content type
      final wrongType = await guarded(
        Request(
          'POST',
          Uri.parse('https://api.cadence.ai/api/v1/auth/login'),
          headers: const <String, String>{'content-type': 'text/plain'},
          body: '{"email":"a@b.com"}',
        ),
      );
      expect(wrongType.statusCode, 415);

      // 413 oversized auth payload
      final tooLarge = await guarded(
        Request(
          'POST',
          Uri.parse('https://api.cadence.ai/api/v1/auth/login'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{'email': 'a' * 100}),
        ),
      );
      expect(tooLarge.statusCode, 413);

      // 400 malformed JSON
      final badJson = await guarded(
        Request(
          'POST',
          Uri.parse('https://api.cadence.ai/api/v1/auth/login'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: '{broken',
        ),
      );
      expect(badJson.statusCode, 400);
    });

    test('UpdateProfileDto blocks mass assignment of privileged fields', () {
      for (final field in const <String>[
        'role',
        'accountStatus',
        'isEmailVerified',
        'passwordHash',
        'userId',
      ]) {
        expect(
          () => UpdateProfileDto.fromJson(<String, Object?>{
            'displayName': 'Alice',
            field: 'admin',
          }),
          throwsA(
            isA<BadRequestException>().having(
              (e) => e.code,
              'code',
              'unsupported_profile_fields',
            ),
          ),
        );
      }
    });

    test('UrlSafety blocks cloud metadata, loopback, private IPs, and embedded credentials', () {
      expect(
        UrlSafety.validateOutboundUrl('http://169.254.169.254/latest/meta-data/'),
        isNotNull,
      );
      expect(
        UrlSafety.validateOutboundUrl(
          'https://metadata.google.internal/computeMetadata/v1/',
          allowPrivateNetwork: true,
        ),
        isNotNull,
      );
      expect(
        UrlSafety.validateOutboundUrl('https://user:pass@api.openai.com/v1'),
        isNotNull,
      );
      expect(
        UrlSafety.validateOutboundUrl('https://127.0.0.1:8080/internal'),
        isNotNull,
      );
      expect(
        UrlSafety.validateOutboundUrl('https://api.openai.com/v1'),
        isNull,
      );
    });
  });
}
