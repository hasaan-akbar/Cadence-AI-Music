import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/notifications/providers/notification_provider.dart';
import 'package:cadence_ai/features/notifications/repositories/notification_repository.dart';
import 'package:cadence_ai/features/notifications/screens/notifications_screen.dart';
import 'package:cadence_ai/features/notifications/services/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() {
    HttpOverrides.global = null;
  });

  setUp(() {
    HttpOverrides.global = null;
  });

  Future<void> pumpHttpUntil(
    WidgetTester tester,
    bool Function() condition,
  ) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump();
      if (condition()) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
    }
    await tester.pump();
  }

  testWidgets(
    'NotificationsScreen shows Sign In gate for unauthenticated guest',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final provider = NotificationProvider(readAccessToken: () async => null);
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          routes: <String, WidgetBuilder>{
            RouteNames.signIn: (_) =>
                const Scaffold(body: Text('Sign In Route')),
          },
          home: NotificationsScreen(notificationProvider: provider),
        ),
      );

      await pumpHttpUntil(tester, () => provider.hasLoadedOnce);

      expect(find.text('Sign In to View Notifications'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.textContaining('Kaelen Vance'), findsNothing);
      expect(find.textContaining('Sonic Sync'), findsNothing);
    },
  );

  testWidgets(
    'NotificationsScreen supports paginated inbox, read/clear actions, and preference persistence',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final items = <Map<String, Object?>>[
        <String, Object?>{
          'id': 'ntf_1',
          'type': 'releases',
          'title': 'New Release From Followed Artist',
          'body': 'A new studio album is now available to stream.',
          'createdAt': DateTime.now()
              .toUtc()
              .subtract(const Duration(minutes: 4))
              .toIso8601String(),
          'isRead': false,
          'readAt': null,
          'deepLink': RouteNames.discoveryRadar,
        },
        <String, Object?>{
          'id': 'ntf_2',
          'type': 'ai_studio',
          'title': 'AI Studio Render Finished',
          'body': 'Your acoustic prompt finished rendering.',
          'createdAt': DateTime.now()
              .toUtc()
              .subtract(const Duration(hours: 1))
              .toIso8601String(),
          'isRead': false,
          'readAt': null,
          'deepLink': null,
        },
        <String, Object?>{
          'id': 'ntf_3',
          'type': 'system',
          'title': 'Security Audit Complete',
          'body': 'Your account security check completed.',
          'createdAt': DateTime.now()
              .toUtc()
              .subtract(const Duration(hours: 3))
              .toIso8601String(),
          'isRead': true,
          'readAt': DateTime.now().toUtc().toIso8601String(),
          'deepLink': null,
        },
      ];

      final prefsState = <String, Object?>{
        'pushEnabled': true,
        'quietHoursEnabled': false,
        'quietHoursStart': '23:00',
        'quietHoursEnd': '07:00',
        'followedArtistReleases': true,
        'weeklyDiscovery': true,
        'aiStudioCompletions': true,
        'aiPlaylistReady': true,
        'storageWarnings': true,
        'securityAlerts': true,
        'inAppEnabled': true,
        'emailDigestEnabled': false,
      };

      var markReadCalls = 0;
      var markAllReadCalls = 0;
      var clearAllCalls = 0;
      Map<String, dynamic>? lastPrefsPatch;

      late HttpServer server;
      await tester.runAsync(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest request) async {
          final path = request.uri.path;
          final method = request.method;

          if (path == '/api/v1/notifications' && method == 'GET') {
            final page =
                int.tryParse(request.uri.queryParameters['page'] ?? '1') ?? 1;
            const pageSize = 2;
            final skip = (page - 1) * pageSize;
            final slice = skip >= items.length
                ? const <Map<String, Object?>>[]
                : items.skip(skip).take(pageSize).toList();
            final unreadCount = items.where((e) => e['isRead'] != true).length;
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'notifications': slice,
                    'unreadCount': unreadCount,
                    'pagination': <String, Object?>{
                      'page': page,
                      'limit': pageSize,
                      'totalCount': items.length,
                      'hasMore': skip + slice.length < items.length,
                    },
                    'preferences': prefsState,
                  },
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/notifications/ntf_2/read' &&
              method == 'PATCH') {
            markReadCalls++;
            items[1]['isRead'] = true;
            items[1]['readAt'] = DateTime.now().toUtc().toIso8601String();
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': items[1],
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/notifications/read-all' &&
              method == 'POST') {
            markAllReadCalls++;
            for (final item in items) {
              item['isRead'] = true;
              item['readAt'] = DateTime.now().toUtc().toIso8601String();
            }
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{'updatedCount': 1},
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/notifications' && method == 'DELETE') {
            clearAllCalls++;
            final count = items.length;
            items.clear();
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{'clearedCount': count},
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/notifications/preferences' &&
              method == 'PATCH') {
            final raw = await utf8.decoder.bind(request).join();
            final decoded = jsonDecode(raw) as Map<String, dynamic>;
            lastPrefsPatch = decoded;
            prefsState.addAll(decoded);
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': prefsState,
                }),
              );
            await request.response.close();
          } else {
            request.response.statusCode = 404;
            await request.response.close();
          }
        });
      });
      addTearDown(() async {
        await server.close(force: true);
      });

      final httpClient = HttpClient();
      final apiClient = ApiClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        httpClient: httpClient,
      );
      final provider = NotificationProvider(
        repository: NotificationRepository(
          service: NotificationService(apiClient: apiClient),
        ),
        readAccessToken: () async => 'test-jwt-token',
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: NotificationsScreen(notificationProvider: provider),
        ),
      );

      await pumpHttpUntil(
        tester,
        () => provider.hasLoadedOnce && !provider.isLoading,
      );

      // Page 1 shows 2 notifications + Load More button + zero Stitch fake copy.
      expect(find.text('New Release From Followed Artist'), findsOneWidget);
      expect(find.text('AI Studio Render Finished'), findsOneWidget);
      expect(find.text('Load More'), findsOneWidget);
      expect(find.textContaining('Kaelen Vance'), findsNothing);
      expect(find.textContaining('Sonic Sync'), findsNothing);
      expect(find.textContaining('DAC'), findsNothing);

      // Tap Load More to fetch page 2.
      await tester.tap(find.text('Load More'));
      await pumpHttpUntil(
        tester,
        () => provider.notifications.length == 3 && !provider.isLoadingMore,
      );
      expect(find.text('Security Audit Complete'), findsOneWidget);

      // Tap unread notification without deepLink to mark it read.
      await tester.tap(find.text('AI Studio Render Finished'));
      await pumpHttpUntil(tester, () => markReadCalls == 1);
      expect(provider.unreadCount, 1);

      // Mark All Read.
      await tester.tap(find.text('Mark All Read'));
      await pumpHttpUntil(
        tester,
        () => markAllReadCalls == 1 && !provider.isMutating,
      );
      expect(provider.unreadCount, 0);

      // Switch to Preferences tab, toggle Quiet Hours, and save.
      await tester.tap(
        find.byKey(const ValueKey<String>('notifications_tab_preferences')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.byKey(const ValueKey<String>('pref_quiet_hours')));
      await tester.pump();

      final saveBtn = find.byKey(
        const ValueKey<String>('save_notification_preferences_btn'),
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -800));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(saveBtn);
      await tester.pump();
      await tester.tap(saveBtn);
      await pumpHttpUntil(
        tester,
        () => lastPrefsPatch != null && !provider.isMutating,
      );
      expect(lastPrefsPatch?['quietHoursEnabled'], isTrue);
      expect(provider.preferences.quietHoursEnabled, isTrue);

      // Switch back to Inbox and Clear All via confirmation dialog.
      await tester.tap(
        find.byKey(const ValueKey<String>('notifications_tab_inbox')),
      );
      await tester.pump();
      await tester.tap(find.text('Clear All'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      final confirmButtons = find.text('Clear All');
      await tester.tap(confirmButtons.last);
      await pumpHttpUntil(
        tester,
        () => clearAllCalls == 1 && !provider.isMutating,
      );
      expect(provider.notifications, isEmpty);
      expect(find.text('No Notifications'), findsOneWidget);

      httpClient.close(force: true);
    },
  );
}
