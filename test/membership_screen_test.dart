import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/subscription/providers/subscription_provider.dart';
import 'package:cadence_ai/features/subscription/repositories/subscription_repository.dart';
import 'package:cadence_ai/features/subscription/screens/membership_screen.dart';
import 'package:cadence_ai/features/subscription/services/subscription_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _catalogPayload({Map<String, Object?>? currentSub}) {
  return <String, Object?>{
    'plans': <Map<String, Object?>>[
      <String, Object?>{
        'id': 'pro',
        'planId': 'pro',
        'name': 'Cadence Pro',
        'tagline': 'Lossless & Hi-Res playback, unlimited AI stem isolation, and expanded offline vault.',
        'badge': 'Most Popular',
        'isFeatured': true,
        'monthlyPriceUsd': 14.99,
        'annualMonthlyPriceUsd': 11.99,
        'annualSavingsPercent': 20,
        'trialDays': 14,
        'priceLabel': '\$11.99 / month',
        'features': <String>[
          'Lossless & Hi-Res audio streaming tiers (server-authorized)',
          'Unlimited AI Studio stem isolation & GridFS stem playback',
        ],
        'entitlements': <String>['lossless_audio', 'hires_audio'],
        'limits': <String, Object?>{
          'monthlyStemLimit': null,
          'monthlyStudioTaskLimit': 100,
          'offlineVaultLimitGb': 100,
          'maxAudioQuality': 'hires',
        },
      },
      <String, Object?>{
        'id': 'studio',
        'planId': 'studio',
        'name': 'Cadence Studio',
        'tagline': 'Built for power creators using high-volume AI Studio.',
        'badge': 'Creator Studio',
        'isFeatured': false,
        'monthlyPriceUsd': 29.99,
        'annualMonthlyPriceUsd': 23.99,
        'annualSavingsPercent': 20,
        'trialDays': 0,
        'priceLabel': '\$23.99 / month',
        'features': <String>['Up to 500 monthly AI Studio tasks'],
        'entitlements': <String>['hires_audio', 'studio_synthesis_pro'],
        'limits': <String, Object?>{
          'monthlyStemLimit': null,
          'monthlyStudioTaskLimit': 500,
          'offlineVaultLimitGb': 250,
          'maxAudioQuality': 'hires',
        },
      },
      <String, Object?>{
        'id': 'free',
        'planId': 'free',
        'name': 'Cadence Free',
        'tagline': 'Core music streaming and discovery.',
        'badge': 'Standard',
        'isFeatured': false,
        'monthlyPriceUsd': 0.0,
        'annualMonthlyPriceUsd': 0.0,
        'annualSavingsPercent': 0,
        'trialDays': 0,
        'priceLabel': '\$0.00 / month',
        'features': <String>['Up to 3 AI Studio stem isolations per month'],
        'entitlements': <String>[],
        'limits': <String, Object?>{
          'monthlyStemLimit': 3,
          'monthlyStudioTaskLimit': 10,
          'offlineVaultLimitGb': 5,
          'maxAudioQuality': 'high',
        },
      },
    ],
    'comparisonMatrix': <Map<String, Object?>>[
      <String, Object?>{
        'feature': 'Audio Quality',
        'free': '320 kbps',
        'pro': 'Hi-Res',
        'studio': 'Hi-Res',
      },
      <String, Object?>{
        'feature': 'AI Stems',
        'free': '3 / mo',
        'pro': 'Unlimited',
        'studio': 'Unlimited',
      },
    ],
    'billing': <String, Object?>{
      'paymentProviderConfigured': false,
      'paymentProvider': 'unconfigured',
      'trialAvailable': true,
      'trialDurationDays': 14,
      'statusMessage': 'Direct paid checkout requires a configured payment provider; eligible accounts may activate the 14-day Pro trial.',
    },
    'currentSubscription': currentSub,
  };
}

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
    'MembershipScreen displays backend plans for guest with Sign In CTA and zero unsupported Stitch claims',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late HttpServer server;
      await tester.runAsync(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest request) async {
          if (request.uri.path == '/api/v1/subscriptions/plans') {
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': _catalogPayload(currentSub: null),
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
      final provider = SubscriptionProvider(
        repository: SubscriptionRepository(
          service: SubscriptionService(
            apiClient: ApiClient(
              baseUrl: 'http://127.0.0.1:${server.port}',
              httpClient: httpClient,
            ),
          ),
        ),
        readAccessToken: () async => null,
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          routes: <String, WidgetBuilder>{
            RouteNames.signIn: (_) =>
                const Scaffold(body: Text('Sign In Route')),
          },
          home: MembershipScreen(subscriptionProvider: provider),
        ),
      );

      await pumpHttpUntil(
        tester,
        () => provider.hasLoadedOnce && !provider.isLoading,
      );

      expect(find.text('Pro Membership'), findsOneWidget);
      expect(find.text('Cadence Pro'), findsOneWidget);
      expect(find.text('\$11.99'), findsOneWidget);
      expect(find.textContaining('432Hz'), findsNothing);
      expect(find.textContaining('Sonic Sync'), findsNothing);
      expect(find.textContaining('VST3'), findsNothing);
      expect(find.textContaining('DSD'), findsNothing);
      expect(find.textContaining('DAC & Amp'), findsNothing);

      // Toggle Monthly -> price switches to $14.99.
      await tester.tap(
        find.byKey(const ValueKey<String>('billing_cycle_monthly')),
      );
      await tester.pump();
      expect(find.text('\$14.99'), findsOneWidget);

      httpClient.close(force: true);
    },
  );

  testWidgets(
    'MembershipScreen activates 14-day Pro trial, verifies backend entitlement, and cancels with confirmation',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var subState = <String, Object?>{
        'userId': 'usr_01',
        'planId': 'free',
        'planName': 'Cadence Free',
        'status': 'active',
        'isActive': true,
        'isPremium': false,
        'billingCycle': 'annual',
        'provider': 'none',
        'trialUsed': false,
        'trialEligible': true,
        'cancelAtPeriodEnd': false,
        'entitlements': <String>[],
        'usage': <String, Object?>{
          'monthlyStemsUsed': 1,
          'monthlyStemLimit': 3,
          'monthlyStudioTaskLimit': 10,
          'offlineVaultLimitGb': 5,
          'maxAudioQuality': 'high',
        },
      };

      var trialCalls = 0;
      var verifyCalls = 0;
      var cancelCalls = 0;

      late HttpServer server;
      await tester.runAsync(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest request) async {
          final path = request.uri.path;
          final method = request.method;

          if (path == '/api/v1/subscriptions/plans' && method == 'GET') {
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': _catalogPayload(currentSub: subState),
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/subscriptions/trial' &&
              method == 'POST') {
            trialCalls++;
            subState = <String, Object?>{
              'userId': 'usr_01',
              'planId': 'pro',
              'planName': 'Cadence Pro',
              'status': 'trialing',
              'isActive': true,
              'isPremium': true,
              'billingCycle': 'annual',
              'provider': 'cadence_trial',
              'renewsAt': DateTime.now()
                  .toUtc()
                  .add(const Duration(days: 14))
                  .toIso8601String(),
              'trialUsed': true,
              'trialEligible': false,
              'cancelAtPeriodEnd': false,
              'entitlements': <String>['lossless_audio', 'hires_audio'],
              'usage': <String, Object?>{
                'monthlyStemsUsed': 1,
                'monthlyStemLimit': null,
                'monthlyStudioTaskLimit': 100,
                'offlineVaultLimitGb': 100,
                'maxAudioQuality': 'hires',
              },
            };
            request.response
              ..statusCode = 201
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': subState,
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/subscriptions/entitlements/check' &&
              method == 'GET') {
            verifyCalls++;
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'feature': 'hires_audio',
                    'allowed': subState['isPremium'] == true,
                    'currentTier': subState['planId'],
                    'requiredTier': 'pro',
                    'reason': subState['isPremium'] == true
                        ? 'Entitled via active Cadence Pro membership.'
                        : 'Hi-Res audio requires Cadence Pro membership.',
                  },
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/subscriptions/cancel' &&
              method == 'POST') {
            cancelCalls++;
            subState = <String, Object?>{
              ...subState,
              'planId': 'free',
              'planName': 'Cadence Free',
              'status': 'active',
              'isPremium': false,
              'entitlements': <String>[],
            };
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': subState,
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
      final provider = SubscriptionProvider(
        repository: SubscriptionRepository(
          service: SubscriptionService(
            apiClient: ApiClient(
              baseUrl: 'http://127.0.0.1:${server.port}',
              httpClient: httpClient,
            ),
          ),
        ),
        readAccessToken: () async => 'valid-jwt',
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: MembershipScreen(subscriptionProvider: provider),
        ),
      );

      await pumpHttpUntil(
        tester,
        () => provider.hasLoadedOnce && !provider.isLoading,
      );

      expect(find.text('Eligible for Trial'), findsOneWidget);
      expect(find.text('Start 14-Day Free Trial'), findsOneWidget);

      // Tap Start 14-Day Free Trial.
      final proCta = find.byKey(const ValueKey<String>('plan_cta_pro'));
      await tester.drag(find.byType(ListView).first, const Offset(0, -240));
      await tester.pump();
      await tester.ensureVisible(proCta);
      await tester.pump();
      await tester.tap(proCta);
      await pumpHttpUntil(
        tester,
        () => trialCalls == 1 && !provider.isMutating,
      );
      expect(provider.isPremium, isTrue);
      expect(provider.currentPlanId, 'pro');

      // Scroll down to Server-Verified Entitlement card & verify Hi-Res Access.
      final verifyBtn = find.byKey(
        const ValueKey<String>('verify_entitlement_btn'),
      );
      for (var i = 0; i < 4 && verifyBtn.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -500));
        await tester.pump();
      }
      await tester.drag(find.byType(ListView).first, const Offset(0, -250));
      await tester.pump();
      await tester.ensureVisible(verifyBtn);
      await tester.pump();
      await tester.tap(verifyBtn);
      await pumpHttpUntil(
        tester,
        () => verifyCalls == 1 && !provider.isMutating,
      );
      expect(provider.lastEntitlementCheck?.allowed, isTrue);

      // Dismiss SnackBar and tap Cancel Membership -> confirm dialog.
      await tester.drag(find.byType(ListView).first, const Offset(0, -180));
      await tester.pump();
      final cancelBtn = find.byKey(
        const ValueKey<String>('cancel_membership_btn'),
      );
      await tester.ensureVisible(cancelBtn);
      await tester.pump();
      await tester.tap(cancelBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.text('Cancel Membership').last);
      await pumpHttpUntil(
        tester,
        () => cancelCalls == 1 && !provider.isMutating,
      );
      expect(provider.isPremium, isFalse);
      expect(provider.currentPlanId, 'free');

      httpClient.close(force: true);
    },
  );
}
