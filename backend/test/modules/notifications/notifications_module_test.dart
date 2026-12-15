import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryNotificationsRepository implements NotificationsRepository {
  _InMemoryNotificationsRepository(this._items, this._preferences);

  final List<NotificationRecord> _items;
  final Map<String, NotificationPreferencesRecord> _preferences;

  @override
  Future<PaginatedNotificationsResult> listForUser({
    required String userId,
    required ListNotificationsQueryDto query,
  }) async {
    final owned = _items.where((item) => item.userId == userId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final unreadCount = owned.where((item) => !item.isRead).length;

    final filtered = owned.where((item) {
      if (query.unreadOnly && item.isRead) return false;
      if (query.type != null && item.type != query.type) return false;
      return true;
    }).toList();

    final skip = (query.page - 1) * query.limit;
    final pageItems = skip >= filtered.length
        ? const <NotificationRecord>[]
        : filtered.skip(skip).take(query.limit).toList(growable: false);

    return PaginatedNotificationsResult(
      items: pageItems,
      page: query.page,
      limit: query.limit,
      totalCount: filtered.length,
      unreadCount: unreadCount,
    );
  }

  @override
  Future<NotificationRecord?> markAsRead({
    required String userId,
    required String notificationId,
  }) async {
    final index = _items.indexWhere(
      (item) => item.notificationId == notificationId && item.userId == userId,
    );
    if (index < 0) return null;

    final existing = _items[index];
    if (existing.isRead) return existing;

    final updated = NotificationRecord(
      notificationId: existing.notificationId,
      userId: existing.userId,
      type: existing.type,
      title: existing.title,
      body: existing.body,
      createdAt: existing.createdAt,
      readAt: DateTime.now().toUtc(),
      deepLink: existing.deepLink,
    );
    _items[index] = updated;
    return updated;
  }

  @override
  Future<int> markAllAsRead(String userId) async {
    var count = 0;
    final now = DateTime.now().toUtc();
    for (var i = 0; i < _items.length; i++) {
      final item = _items[i];
      if (item.userId == userId && !item.isRead) {
        _items[i] = NotificationRecord(
          notificationId: item.notificationId,
          userId: item.userId,
          type: item.type,
          title: item.title,
          body: item.body,
          createdAt: item.createdAt,
          readAt: now,
          deepLink: item.deepLink,
        );
        count++;
      }
    }
    return count;
  }

  @override
  Future<bool> deleteOwnedNotification({
    required String userId,
    required String notificationId,
  }) async {
    final before = _items.length;
    _items.removeWhere(
      (item) => item.notificationId == notificationId && item.userId == userId,
    );
    return _items.length < before;
  }

  @override
  Future<int> clearAllForUser(String userId) async {
    final before = _items.length;
    _items.removeWhere((item) => item.userId == userId);
    return before - _items.length;
  }

  @override
  Future<NotificationPreferencesRecord> getPreferences(String userId) async {
    return _preferences[userId] ?? const NotificationPreferencesRecord();
  }

  @override
  Future<NotificationPreferencesRecord> updatePreferences({
    required String userId,
    required UpdateNotificationPreferencesDto update,
  }) async {
    final current =
        _preferences[userId] ?? const NotificationPreferencesRecord();
    final next = NotificationPreferencesRecord(
      pushEnabled: update.pushEnabled ?? current.pushEnabled,
      quietHoursEnabled: update.quietHoursEnabled ?? current.quietHoursEnabled,
      quietHoursStart: update.quietHoursStart ?? current.quietHoursStart,
      quietHoursEnd: update.quietHoursEnd ?? current.quietHoursEnd,
      followedArtistReleases:
          update.followedArtistReleases ?? current.followedArtistReleases,
      weeklyDiscovery: update.weeklyDiscovery ?? current.weeklyDiscovery,
      aiStudioCompletions:
          update.aiStudioCompletions ?? current.aiStudioCompletions,
      aiPlaylistReady: update.aiPlaylistReady ?? current.aiPlaylistReady,
      storageWarnings: update.storageWarnings ?? current.storageWarnings,
      securityAlerts: update.securityAlerts ?? current.securityAlerts,
      inAppEnabled: update.inAppEnabled ?? current.inAppEnabled,
      emailDigestEnabled:
          update.emailDigestEnabled ?? current.emailDigestEnabled,
    );
    _preferences[userId] = next;
    return next;
  }
}

class _StubSessionRepository implements SessionRepository {
  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async => null;

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => null;
}

void main() {
  const testSecret = 'test-signing-secret-notifications-module-only';
  late Handler handler;
  late _InMemoryNotificationsRepository repo;

  String signToken(String userId) {
    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': 'ses_notif_01',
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

    final baseTime = DateTime.utc(2026, 12, 15, 12, 0, 0);
    repo = _InMemoryNotificationsRepository(
      <NotificationRecord>[
        NotificationRecord(
          notificationId: 'ntf_u1_1',
          userId: 'usr_01',
          type: 'releases',
          title: 'New Track Released',
          body: 'An artist you follow published a new single.',
          createdAt: baseTime.subtract(const Duration(minutes: 5)),
          deepLink: '/discovery',
        ),
        NotificationRecord(
          notificationId: 'ntf_u1_2',
          userId: 'usr_01',
          type: 'ai_studio',
          title: 'AI Studio Render Ready',
          body: 'Your ambient acoustic stem render finished.',
          createdAt: baseTime.subtract(const Duration(hours: 1)),
          deepLink: '/ai-studio',
        ),
        NotificationRecord(
          notificationId: 'ntf_u1_3',
          userId: 'usr_01',
          type: 'system',
          title: 'Password Updated',
          body: 'Your Cadence AI password was updated.',
          createdAt: baseTime.subtract(const Duration(hours: 3)),
          readAt: baseTime.subtract(const Duration(hours: 2)),
          deepLink: '/settings/security',
        ),
        NotificationRecord(
          notificationId: 'ntf_u2_1',
          userId: 'usr_02',
          type: 'discovery',
          title: 'User Two Private Notice',
          body: 'Must never leak to usr_01.',
          createdAt: baseTime.subtract(const Duration(minutes: 1)),
        ),
      ],
      <String, NotificationPreferencesRecord>{
        'usr_01': const NotificationPreferencesRecord(),
        'usr_02': const NotificationPreferencesRecord(pushEnabled: false),
      },
    );

    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: _StubSessionRepository(),
    );
    final notificationsRoutes = NotificationsRoutes(
      sessionService: authSessionService,
      controller: NotificationsController(NotificationsService(repo)),
    );
    final registry = RouteRegistry(
      healthRoutes: HealthRoutes(HealthController(config: config)),
      notificationsRouter: notificationsRoutes.router,
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: registry,
      logSink: (_) {},
    ).buildHandler();
  });

  group('/api/v1/notifications authentication & isolation', () {
    test(
      'rejects unauthenticated requests with 401 across all routes',
      () async {
        final calls = <Request>[
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/notifications'),
          ),
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/notifications/read-all'),
          ),
          Request(
            'DELETE',
            Uri.parse('http://localhost:8080/api/v1/notifications'),
          ),
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/notifications/preferences'),
          ),
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/notifications/preferences'),
            body: jsonEncode(<String, Object?>{'pushEnabled': false}),
          ),
          Request(
            'PATCH',
            Uri.parse(
              'http://localhost:8080/api/v1/notifications/ntf_u1_1/read',
            ),
          ),
          Request(
            'DELETE',
            Uri.parse('http://localhost:8080/api/v1/notifications/ntf_u1_1'),
          ),
        ];

        for (final req in calls) {
          final res = await handler(req);
          expect(res.statusCode, 401, reason: '${req.method} ${req.url}');
        }
      },
    );

    test(
      'paginates strictly for caller and never leaks another user items',
      () async {
        final token = signToken('usr_01');
        final resPage1 = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/notifications?page=1&limit=2',
            ),
            headers: <String, String>{'authorization': 'Bearer $token'},
          ),
        );

        expect(resPage1.statusCode, 200);
        final body1 =
            jsonDecode(await resPage1.readAsString()) as Map<String, Object?>;
        final data1 = body1['data'] as Map<String, Object?>;
        final items1 = data1['notifications'] as List<Object?>;
        expect(items1.length, 2);
        expect((items1[0] as Map<String, Object?>)['id'], 'ntf_u1_1');
        expect((items1[1] as Map<String, Object?>)['id'], 'ntf_u1_2');
        expect(data1['unreadCount'], 2);
        final pagination1 = data1['pagination'] as Map<String, Object?>;
        expect(pagination1['totalCount'], 3);
        expect(pagination1['hasMore'], isTrue);

        final resPage2 = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/notifications?page=2&limit=2',
            ),
            headers: <String, String>{'authorization': 'Bearer $token'},
          ),
        );
        expect(resPage2.statusCode, 200);
        final data2 =
            (jsonDecode(await resPage2.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        final items2 = data2['notifications'] as List<Object?>;
        expect(items2.length, 1);
        expect((items2[0] as Map<String, Object?>)['id'], 'ntf_u1_3');
        expect(
          (data2['pagination'] as Map<String, Object?>)['hasMore'],
          isFalse,
        );
      },
    );

    test(
      'filters by unreadOnly and type and rejects invalid query params',
      () async {
        final token = signToken('usr_01');

        final resUnread = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/notifications?unreadOnly=true',
            ),
            headers: <String, String>{'authorization': 'Bearer $token'},
          ),
        );
        expect(resUnread.statusCode, 200);
        final unreadData =
            (jsonDecode(await resUnread.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        expect((unreadData['notifications'] as List<Object?>).length, 2);

        final resType = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/notifications?type=ai_studio',
            ),
            headers: <String, String>{'authorization': 'Bearer $token'},
          ),
        );
        expect(resType.statusCode, 200);
        final typeData =
            (jsonDecode(await resType.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        final typeItems = typeData['notifications'] as List<Object?>;
        expect(typeItems.length, 1);
        expect((typeItems[0] as Map<String, Object?>)['type'], 'ai_studio');

        final resBadType = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/notifications?type=unknown_cat',
            ),
            headers: <String, String>{'authorization': 'Bearer $token'},
          ),
        );
        expect(resBadType.statusCode, 400);

        final resBadLimit = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/notifications?limit=200'),
            headers: <String, String>{'authorization': 'Bearer $token'},
          ),
        );
        expect(resBadLimit.statusCode, 400);
      },
    );
  });

  group('/api/v1/notifications mutations & ownership', () {
    test('PATCH /<id>/read marks owned notification read and blocks cross-user access', () async {
      final token = signToken('usr_01');

      final resOwned = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/notifications/ntf_u1_1/read'),
          headers: <String, String>{'authorization': 'Bearer $token'},
        ),
      );
      expect(resOwned.statusCode, 200);
      final ownedData =
          (jsonDecode(await resOwned.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(ownedData['isRead'], isTrue);
      expect(ownedData['readAt'], isNotNull);

      final resOtherUser = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/notifications/ntf_u2_1/read'),
          headers: <String, String>{'authorization': 'Bearer $token'},
        ),
      );
      expect(resOtherUser.statusCode, 404);
    });

    test('POST /read-all marks only caller notifications read', () async {
      final tokenU1 = signToken('usr_01');
      final tokenU2 = signToken('usr_02');

      final res = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/notifications/read-all'),
          headers: <String, String>{'authorization': 'Bearer $tokenU1'},
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(data['updatedCount'], 2);

      // Verify usr_02's notification is still unread.
      final resU2 = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/notifications'),
          headers: <String, String>{'authorization': 'Bearer $tokenU2'},
        ),
      );
      final dataU2 =
          (jsonDecode(await resU2.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dataU2['unreadCount'], 1);
    });

    test('DELETE /<id> and DELETE / enforce strict user ownership', () async {
      final tokenU1 = signToken('usr_01');
      final tokenU2 = signToken('usr_02');

      final resCrossDelete = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/notifications/ntf_u2_1'),
          headers: <String, String>{'authorization': 'Bearer $tokenU1'},
        ),
      );
      expect(resCrossDelete.statusCode, 404);

      final resSingle = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/notifications/ntf_u1_2'),
          headers: <String, String>{'authorization': 'Bearer $tokenU1'},
        ),
      );
      expect(resSingle.statusCode, 200);

      final resClear = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/notifications'),
          headers: <String, String>{'authorization': 'Bearer $tokenU1'},
        ),
      );
      expect(resClear.statusCode, 200);
      final clearData =
          (jsonDecode(await resClear.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(clearData['clearedCount'], 2);

      // usr_02 remains untouched.
      final resU2 = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/notifications'),
          headers: <String, String>{'authorization': 'Bearer $tokenU2'},
        ),
      );
      final dataU2 =
          (jsonDecode(await resU2.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect((dataU2['notifications'] as List<Object?>).length, 1);
    });
  });

  group('/api/v1/notifications/preferences', () {
    test(
      'GET and PATCH persist notification preferences and validate payload',
      () async {
        final token = signToken('usr_01');

        final resPatch = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/notifications/preferences'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'pushEnabled': false,
              'quietHoursEnabled': true,
              'quietHoursStart': '22:30',
              'quietHoursEnd': '06:30',
              'emailDigestEnabled': true,
            }),
          ),
        );
        expect(resPatch.statusCode, 200);
        final saved =
            (jsonDecode(await resPatch.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        expect(saved['pushEnabled'], isFalse);
        expect(saved['quietHoursEnabled'], isTrue);
        expect(saved['quietHoursStart'], '22:30');
        expect(saved['quietHoursEnd'], '06:30');
        expect(saved['emailDigestEnabled'], isTrue);

        final resUnknownField = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/notifications/preferences'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{'smsAlerts': true}),
          ),
        );
        expect(resUnknownField.statusCode, 400);

        final resBadClock = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/notifications/preferences'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{'quietHoursStart': '99:99'}),
          ),
        );
        expect(resBadClock.statusCode, 400);
      },
    );
  });
}
