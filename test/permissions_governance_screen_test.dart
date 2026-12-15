import 'package:cadence_ai/core/routing/app_router.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/services/permission_service.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/settings/providers/permissions_provider.dart';
import 'package:cadence_ai/features/settings/screens/permissions_governance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePermissionGateway extends PermissionPlatformGateway {
  _FakePermissionGateway(Map<AppPermissionType, AppPermissionStatus> initial)
    : statuses = Map<AppPermissionType, AppPermissionStatus>.from(initial);

  final Map<AppPermissionType, AppPermissionStatus> statuses;
  final Map<AppPermissionType, AppPermissionStatus> requestOutcomes =
      <AppPermissionType, AppPermissionStatus>{};
  final List<AppPermissionType> checkCalls = <AppPermissionType>[];
  final List<AppPermissionType> requestCalls = <AppPermissionType>[];
  final List<AppPermissionType?> openSettingsCalls = <AppPermissionType?>[];
  bool openSettingsResult = true;

  @override
  Future<AppPermissionStatus> checkStatus(AppPermissionType permission) async {
    checkCalls.add(permission);
    return statuses[permission] ?? AppPermissionStatus.unavailable;
  }

  @override
  Future<AppPermissionStatus> requestPermission(
    AppPermissionType permission,
  ) async {
    requestCalls.add(permission);
    final next =
        requestOutcomes[permission] ??
        statuses[permission] ??
        AppPermissionStatus.denied;
    statuses[permission] = next;
    return next;
  }

  @override
  Future<bool> openAppSettings({AppPermissionType? permission}) async {
    openSettingsCalls.add(permission);
    return openSettingsResult;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MethodChannelPermissionGateway & PermissionService', () {
    const channel = MethodChannelPermissionGateway.defaultChannel;

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('bridges checkStatus, requestPermission, and openAppSettings over MethodChannel', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            switch (call.method) {
              case 'checkStatus':
                final perm =
                    (call.arguments as Map<Object?, Object?>)['permission'];
                if (perm == 'notifications') return 'granted';
                if (perm == 'microphone') return 'notDetermined';
                if (perm == 'storage') return 'permanentlyDenied';
                return 'unavailable';
              case 'requestPermission':
                return 'granted';
              case 'openAppSettings':
                return true;
              default:
                return null;
            }
          });

      const service = PermissionService();
      final all = await service.checkAllStatuses();
      expect(all[AppPermissionType.notifications], AppPermissionStatus.granted);
      expect(
        all[AppPermissionType.microphone],
        AppPermissionStatus.notDetermined,
      );
      expect(
        all[AppPermissionType.storage],
        AppPermissionStatus.permanentlyDenied,
      );

      final granted = await service.requestPermission(
        AppPermissionType.microphone,
      );
      expect(granted, isTrue);

      final opened = await service.openAppSettings(
        permission: AppPermissionType.storage,
      );
      expect(opened, isTrue);
      expect(
        calls.where((c) => c.method == 'openAppSettings').single.arguments,
        <String, Object?>{'permission': 'storage'},
      );
    });

    test(
      'degrades cleanly to unavailable when native plugin is missing',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);

        const service = PermissionService();
        expect(
          await service.checkStatus(AppPermissionType.notifications),
          AppPermissionStatus.unavailable,
        );
        expect(await service.openAppSettings(), isFalse);
      },
    );
  });

  group('PermissionsGovernanceScreen', () {
    Future<void> pumpScreen(
      WidgetTester tester, {
      required PermissionsProvider provider,
      TargetPlatform platform = TargetPlatform.android,
      ThemeMode themeMode = ThemeMode.dark,
      List<String>? pushedRoutes,
    }) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          home: PermissionsGovernanceScreen(
            permissionsProvider: provider,
            platformOverride: platform,
          ),
          onGenerateRoute: (settings) {
            pushedRoutes?.add(settings.name ?? '');
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => Scaffold(
                body: Center(child: Text('Route: ${settings.name}')),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'explains purpose before OS prompt (FR-ONB-02) and updates status on grant',
      (tester) async {
        final gateway =
            _FakePermissionGateway(<AppPermissionType, AppPermissionStatus>{
                AppPermissionType.notifications: AppPermissionStatus.granted,
                AppPermissionType.microphone: AppPermissionStatus.notDetermined,
                AppPermissionType.storage: AppPermissionStatus.denied,
              })
              ..requestOutcomes[AppPermissionType.microphone] =
                  AppPermissionStatus.granted;

        final provider = PermissionsProvider(
          service: PermissionService(gateway: gateway),
        );
        addTearDown(provider.dispose);

        await pumpScreen(tester, provider: provider);

        // Live summary reflects 1 Granted + 1 Needs Action (denied storage).
        expect(find.textContaining('1 Granted'), findsOneWidget);
        expect(find.textContaining('1 Needs Action'), findsOneWidget);
        expect(find.text('ANDROID OS'), findsOneWidget);

        // Tapping Review & Allow opens rationale dialog BEFORE OS prompt.
        await tester.tap(
          find.byKey(const Key('permission_request_microphone')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Allow Microphone Input?'), findsOneWidget);
        expect(
          find.textContaining('never recorded passively in the background'),
          findsOneWidget,
        );
        expect(gateway.requestCalls, isEmpty);

        // Cancelling dialog does NOT invoke OS prompt.
        await tester.tap(find.byKey(const Key('permission_dialog_cancel')));
        await tester.pumpAndSettle();
        expect(gateway.requestCalls, isEmpty);

        // Confirming dialog invokes OS prompt and transitions card to GRANTED.
        await tester.tap(
          find.byKey(const Key('permission_request_microphone')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('permission_dialog_continue')));
        await tester.pumpAndSettle();

        expect(gateway.requestCalls, <AppPermissionType>[
          AppPermissionType.microphone,
        ]);
        expect(
          provider.statusFor(AppPermissionType.microphone),
          AppPermissionStatus.granted,
        );
        expect(find.textContaining('2 Granted'), findsOneWidget);
      },
    );

    testWidgets(
      'shows denied guidance, opens OS Settings for permanentlyDenied, and auto-refreshes on app resume',
      (tester) async {
        final gateway = _FakePermissionGateway(
          <AppPermissionType, AppPermissionStatus>{
            AppPermissionType.notifications:
                AppPermissionStatus.permanentlyDenied,
            AppPermissionType.microphone: AppPermissionStatus.denied,
            AppPermissionType.storage: AppPermissionStatus.notRequired,
          },
        );

        final provider = PermissionsProvider(
          service: PermissionService(gateway: gateway),
        );
        addTearDown(provider.dispose);

        await pumpScreen(
          tester,
          provider: provider,
          platform: TargetPlatform.iOS,
        );

        expect(find.text('IOS'), findsOneWidget);
        expect(
          find.byKey(const Key('permission_guidance_notifications')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('permission_guidance_microphone')),
          findsOneWidget,
        );
        expect(find.text('BLOCKED IN OS'), findsOneWidget);

        // Open OS Settings handoff for permanently denied notifications.
        await tester.tap(
          find.byKey(const Key('permission_settings_notifications')),
        );
        await tester.pumpAndSettle();
        expect(gateway.openSettingsCalls, <AppPermissionType?>[
          AppPermissionType.notifications,
        ]);

        // Scroll to storage card on iOS to verify NOT REQUIRED badge.
        await tester.scrollUntilVisible(
          find.byKey(const Key('permission_badge_storage')),
          200,
        );
        await tester.pumpAndSettle();
        expect(find.text('NOT REQUIRED'), findsOneWidget);

        // Simulate user enabling notifications in OS Settings and resuming app.
        gateway.statuses[AppPermissionType.notifications] =
            AppPermissionStatus.granted;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(
          provider.statusFor(AppPermissionType.notifications),
          AppPermissionStatus.granted,
        );
        expect(
          find.byKey(const Key('permission_guidance_notifications')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'excludes fabricated Stitch claims and links to Storage and Privacy Settings',
      (tester) async {
        final gateway = _FakePermissionGateway(
          <AppPermissionType, AppPermissionStatus>{
            AppPermissionType.notifications: AppPermissionStatus.granted,
            AppPermissionType.microphone: AppPermissionStatus.granted,
            AppPermissionType.storage: AppPermissionStatus.granted,
          },
        );
        final provider = PermissionsProvider(
          service: PermissionService(gateway: gateway),
        );
        addTearDown(provider.dispose);

        final pushedRoutes = <String>[];
        await pumpScreen(
          tester,
          provider: provider,
          pushedRoutes: pushedRoutes,
        );

        // Verify zero Stitch fabricated strings exist anywhere in the tree.
        for (final forbidden in const <String>[
          'Kernel 6.1-ALSA',
          'iFi Zen DAC',
          'DSD256',
          'Wear OS',
          '68 BPM',
          'Solaris Phase II',
          '3.8 GB',
          'NVMe',
        ]) {
          expect(find.textContaining(forbidden), findsNothing);
        }

        // Scroll to Storage Settings link and tap it.
        final storageLink = find.byKey(
          const Key('permissions_open_storage_link'),
        );
        await tester.scrollUntilVisible(storageLink, 240);
        await tester.pumpAndSettle();
        await tester.tap(storageLink);
        await tester.pumpAndSettle();
        expect(pushedRoutes, contains(RouteNames.storageSettings));

        // Return and verify Privacy Settings link.
        Navigator.of(tester.element(find.textContaining('Route:'))).pop();
        await tester.pumpAndSettle();

        final privacyLink = find.byKey(
          const Key('permissions_open_privacy_link'),
        );
        await tester.scrollUntilVisible(privacyLink, 240);
        await tester.pumpAndSettle();
        await tester.tap(privacyLink);
        await tester.pumpAndSettle();
        expect(pushedRoutes, contains(RouteNames.privacySettings));
      },
    );

    test('AppRouter resolves RouteNames.permissionsGovernance cleanly', () {
      final route = AppRouter.onGenerateRoute(
        const RouteSettings(name: RouteNames.permissionsGovernance),
      );
      expect(route, isA<MaterialPageRoute<dynamic>>());
      expect(route.settings.name, RouteNames.permissionsGovernance);
    });
  });
}
