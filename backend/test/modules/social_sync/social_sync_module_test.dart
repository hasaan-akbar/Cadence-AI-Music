import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemorySocialSyncRepo implements SocialSyncRepository {
  final Map<String, SyncSessionRecord> _sessions =
      <String, SyncSessionRecord>{};
  final Map<String, SyncTrackSnapshot> _tracks = <String, SyncTrackSnapshot>{
    'trk_01': const SyncTrackSnapshot(
      trackId: 'trk_01',
      title: 'Midnight Study',
      artistId: 'art_01',
      artistName: 'Studio Artist',
      audioUrl: 'https://cdn.example.com/trk_01.mp3',
      durationSeconds: 210,
    ),
  };

  @override
  Future<List<SyncSessionRecord>> listActiveSessionsForUser(
    String userId,
  ) async {
    return _sessions.values
        .where((s) => s.isActive && s.isMember(userId))
        .toList(growable: false);
  }

  @override
  Future<SyncSessionRecord?> findSessionById(String sessionId) async =>
      _sessions[sessionId];

  @override
  Future<SyncSessionRecord?> findActiveSessionByInviteCode(
    String inviteCode,
  ) async {
    for (final s in _sessions.values) {
      if (s.isActive && s.inviteCode == inviteCode) return s;
    }
    return null;
  }

  @override
  Future<SyncSessionRecord> createSession(SyncSessionRecord record) async {
    _sessions[record.sessionId] = record;
    return record;
  }

  @override
  Future<SyncSessionRecord> updateSession(SyncSessionRecord record) async {
    _sessions[record.sessionId] = record;
    return record;
  }

  @override
  Future<List<SyncSessionMemberRecord>> fetchMembers({
    required List<String> userIds,
    required String hostUserId,
  }) async {
    return userIds
        .map(
          (id) => SyncSessionMemberRecord(
            userId: id,
            displayName: 'User $id',
            isHost: id == hostUserId,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<SyncTrackSnapshot?> findTrackById(String trackId) async =>
      _tracks[trackId];

  @override
  Future<bool> isPlaylistAccessibleToUser({
    required String playlistId,
    required String userId,
  }) async => playlistId == 'pl_owned_by_host' && userId == 'usr_host';

  @override
  Future<PersonalSonicSummaryRecord> computePersonalSonicSummary(
    String userId,
  ) async {
    return const PersonalSonicSummaryRecord(
      totalPlays: 12,
      topGenre: 'Lo-Fi',
      averageBpm: 94,
      uniqueTrackCount: 8,
    );
  }

  @override
  Future<List<SyncablePlaylistRecord>> listUserPlaylists(String userId) async {
    if (userId != 'usr_host') return const <SyncablePlaylistRecord>[];
    return const <SyncablePlaylistRecord>[
      SyncablePlaylistRecord(
        playlistId: 'pl_owned_by_host',
        name: 'Focus Beats',
        trackCount: 6,
        visibility: 'private',
      ),
    ];
  }
}

class _StubSessionRepository implements SessionRepository {
  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async => null;

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => null;
}

void main() {
  const testSecret = 'test-signing-secret-social-sync-only';
  late Handler handler;

  String signToken(String userId) {
    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': 'ses_sync_01',
      'role': 'listener',
    });
    return jwt.sign(
      SecretKey(testSecret),
      expiresIn: const Duration(minutes: 15),
    );
  }

  setUp(() {
    final env = EnvironmentConfig.fromMap(const <String, String>{
      'APP_ENV': 'test',
      'JWT_SECRET': testSecret,
    });
    final config = AppConfig.fromEnvironment(env);
    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: _StubSessionRepository(),
    );
    final socialSyncRoutes = SocialSyncRoutes(
      sessionService: authSessionService,
      controller: SocialSyncController(
        SocialSyncService(_InMemorySocialSyncRepo()),
      ),
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        socialSyncRouter: socialSyncRoutes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  group('/api/v1/social-sync authentication & private membership', () {
    test('rejects unauthenticated requests with 401 across all routes', () async {
      final calls = <Request>[
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/social-sync/overview'),
        ),
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/social-sync/sessions'),
          body: jsonEncode(<String, Object?>{'title': 'Session'}),
        ),
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/social-sync/sessions/join'),
          body: jsonEncode(<String, Object?>{'inviteCode': 'CAD-1234'}),
        ),
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/social-sync/sessions/syn_1'),
        ),
        Request(
          'PATCH',
          Uri.parse(
            'http://localhost:8080/api/v1/social-sync/sessions/syn_1/playback',
          ),
          body: jsonEncode(<String, Object?>{'isPlaying': true}),
        ),
        Request(
          'POST',
          Uri.parse(
            'http://localhost:8080/api/v1/social-sync/sessions/syn_1/leave',
          ),
        ),
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/social-sync/sessions/syn_1'),
        ),
      ];
      for (final req in calls) {
        final res = await handler(req);
        expect(res.statusCode, 401, reason: '${req.method} ${req.url}');
      }
    });

    test('enforces private invite-only membership, host-only playback & end, and guest leave', () async {
      final hostToken = signToken('usr_host');
      final guestToken = signToken('usr_guest');
      final outsiderToken = signToken('usr_outsider');

      // 1. Host creates a private sync session with a verified track.
      final createRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/social-sync/sessions'),
          headers: <String, String>{
            'authorization': 'Bearer $hostToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'title': 'Evening Focus Room',
            'trackId': 'trk_01',
            'playlistId': 'pl_owned_by_host',
          }),
        ),
      );
      expect(createRes.statusCode, 201);
      final created =
          (jsonDecode(await createRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final sessionId = created['sessionId'] as String;
      final inviteCode = created['inviteCode'] as String;
      expect(created['isPrivate'], isTrue);
      expect(created['isHost'], isTrue);
      expect(created['memberCount'], 1);

      // 2. Outsider cannot view private session (403).
      final outsiderGet = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/social-sync/sessions/$sessionId',
          ),
          headers: <String, String>{'authorization': 'Bearer $outsiderToken'},
        ),
      );
      expect(outsiderGet.statusCode, 403);

      // 3. Invited guest joins with invite code (200).
      final joinRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/social-sync/sessions/join'),
          headers: <String, String>{
            'authorization': 'Bearer $guestToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'inviteCode': inviteCode}),
        ),
      );
      expect(joinRes.statusCode, 200);
      final joined =
          (jsonDecode(await joinRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(joined['memberCount'], 2);
      expect(joined['isHost'], isFalse);

      // 4. Guest cannot mutate playback (403) or end session (403).
      final guestPlayback = await handler(
        Request(
          'PATCH',
          Uri.parse(
            'http://localhost:8080/api/v1/social-sync/sessions/$sessionId/playback',
          ),
          headers: <String, String>{
            'authorization': 'Bearer $guestToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'positionSeconds': 65,
            'isPlaying': true,
          }),
        ),
      );
      expect(guestPlayback.statusCode, 403);

      final guestEnd = await handler(
        Request(
          'DELETE',
          Uri.parse(
            'http://localhost:8080/api/v1/social-sync/sessions/$sessionId',
          ),
          headers: <String, String>{'authorization': 'Bearer $guestToken'},
        ),
      );
      expect(guestEnd.statusCode, 403);

      // 5. Host updates synchronized playback (200).
      final hostPlayback = await handler(
        Request(
          'PATCH',
          Uri.parse(
            'http://localhost:8080/api/v1/social-sync/sessions/$sessionId/playback',
          ),
          headers: <String, String>{
            'authorization': 'Bearer $hostToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'positionSeconds': 65,
            'isPlaying': false,
          }),
        ),
      );
      expect(hostPlayback.statusCode, 200);
      final updated =
          (jsonDecode(await hostPlayback.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(updated['positionSeconds'], 65);
      expect(updated['isPlaying'], isFalse);

      // 6. Guest leaves session (200) and then loses access (403).
      final leaveRes = await handler(
        Request(
          'POST',
          Uri.parse(
            'http://localhost:8080/api/v1/social-sync/sessions/$sessionId/leave',
          ),
          headers: <String, String>{'authorization': 'Bearer $guestToken'},
        ),
      );
      expect(leaveRes.statusCode, 200);

      final afterLeave = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/social-sync/sessions/$sessionId',
          ),
          headers: <String, String>{'authorization': 'Bearer $guestToken'},
        ),
      );
      expect(afterLeave.statusCode, 403);

      // 7. Host ends session (200) and invite code can no longer be joined (404).
      final endRes = await handler(
        Request(
          'DELETE',
          Uri.parse(
            'http://localhost:8080/api/v1/social-sync/sessions/$sessionId',
          ),
          headers: <String, String>{'authorization': 'Bearer $hostToken'},
        ),
      );
      expect(endRes.statusCode, 200);

      final rejoinEnded = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/social-sync/sessions/join'),
          headers: <String, String>{
            'authorization': 'Bearer $guestToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'inviteCode': inviteCode}),
        ),
      );
      expect(rejoinEnded.statusCode, 404);
    });
  });
}
