import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/subscription/providers/subscription_provider.dart';
import 'package:cadence_ai/features/subscription/repositories/subscription_repository.dart';
import 'package:cadence_ai/features/subscription/screens/checkout_screen.dart';
import 'package:cadence_ai/features/subscription/services/subscription_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _checkoutCatalog({
  required Map<String, Object?>? currentSub,
  required bool gatewayConfigured,
}) {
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
        'features': <String>['Lossless & Hi-Res audio streaming tiers'],
        'entitlements': <String>['lossless_audio', 'hires_audio'],
      },
      <String, Object?>{
        'id': 'studio',
        'planId': 'studio',
        'name': 'Cadence Studio',
        'tagline': 'High-volume AI Studio synthesis and stem workflows.',
        'badge': 'Creator Studio',
        'isFeatured': false,
        'monthlyPriceUsd': 29.99,
        'annualMonthlyPriceUsd': 23.99,
        'annualSavingsPercent': 20,
        'trialDays': 0,
        'priceLabel': '\$23.99 / month',
        'features': <String>['500 monthly AI Studio tasks'],
        'entitlements': <String>['hires_audio', 'studio_synthesis_pro'],
      },
    ],
    'comparisonMatrix': const <Map<String, Object?>>[],
    'billing': <String, Object?>{
      'paymentProviderConfigured': gatewayConfigured,
      'paymentProvider': gatewayConfigured ? 'stripe' : 'unconfigured',
      'trialAvailable': true,
      'trialDurationDays': 14,
      'statusMessage': gatewayConfigured
          ? 'Payments verified via stripe webhooks.'
          : 'Direct paid checkout requires configuring PAYMENT_PROVIDER.',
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
    'CheckoutScreen shows Sign In gate for unauthenticated guest with zero raw card inputs',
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
                  'data': _checkoutCatalog(
                    currentSub: null,
                    gatewayConfigured: false,
                  ),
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
          home: CheckoutScreen(subscriptionProvider: provider),
        ),
      );

      await pumpHttpUntil(tester, () => provider.hasLoadedOnce);
      expect(find.text('Sign In to Continue Checkout'), findsOneWidget);
      expect(find.textContaining('Elena Rostova'), findsNothing);
      expect(find.textContaining('8842'), findsNothing);
      expect(find.textContaining('Web3 Sonic Vault'), findsNothing);

      httpClient.close(force: true);
    },
  );

  testWidgets(
    'CheckoutScreen surfaces gateway dependency without faking payment, never renders raw card fields, and activates 14-day Pro trial',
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
        'entitlements': <String>[],
      };

      var checkoutCalls = 0;
      var trialCalls = 0;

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
                  'data': _checkoutCatalog(
                    currentSub: subState,
                    gatewayConfigured: false,
                  ),
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/subscriptions/transactions' &&
              method == 'GET') {
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'transactions': const <Object?>[],
                    'count': 0,
                  },
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/subscriptions/checkout' &&
              method == 'POST') {
            checkoutCalls++;
            request.response
              ..statusCode = 503
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': false,
                  'error': <String, Object?>{
                    'code': 'payment_provider_not_configured',
                    'message': 'Paid billing is unavailable because no payment gateway is configured on this server.',
                  },
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/subscriptions/trial' &&
              method == 'POST') {
            trialCalls++;
            subState = <String, Object?>{
              ...subState,
              'planId': 'pro',
              'planName': 'Cadence Pro',
              'status': 'trialing',
              'isPremium': true,
              'trialUsed': true,
              'trialEligible': false,
              'entitlements': <String>['lossless_audio', 'hires_audio'],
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
          home: CheckoutScreen(
            initialPlanId: 'studio',
            initialBillingCycle: 'annual',
            subscriptionProvider: provider,
          ),
        ),
      );

      await pumpHttpUntil(
        tester,
        () => provider.hasLoadedOnce && !provider.isLoading,
      );

      // Verifies honest gateway dependency banner and zero fake/card fields.
      expect(
        find.byKey(const ValueKey<String>('payment_gateway_dependency_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('Elena Rostova'), findsNothing);
      expect(find.textContaining('AUDIOPHILE20'), findsNothing);
      expect(find.textContaining('Web3 Sonic Vault'), findsNothing);
      expect(find.textContaining('Card Number'), findsNothing);
      expect(find.textContaining('Security CVV'), findsNothing);

      // Selecting Credit / Debit Card (Hosted) shows PCI non-storage notice.
      final cardMethod = find.byKey(
        const ValueKey<String>('payment_method_card'),
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pump();
      await tester.ensureVisible(cardMethod);
      await tester.pump();
      await tester.tap(cardMethod);
      await tester.pump();
      expect(
        find.textContaining('never collects or stores raw card numbers'),
        findsOneWidget,
      );

      // Attempting paid Studio checkout truthfully hits backend 503 (never fakes success).
      final submitBtn = find.byKey(
        const ValueKey<String>('checkout_submit_btn'),
      );
      for (var i = 0; i < 4 && submitBtn.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -450));
        await tester.pump();
      }
      await tester.drag(find.byType(ListView).first, const Offset(0, -250));
      await tester.pump();
      await tester.ensureVisible(submitBtn);
      await tester.pump();
      await tester.tap(submitBtn);
      await pumpHttpUntil(
        tester,
        () => checkoutCalls == 1 && !provider.isMutating,
      );
      expect(provider.isPremium, isFalse);
      expect(
        provider.errorMessage,
        contains('no payment gateway is configured'),
      );

      // Scroll back up, switch to Pro plan -> eligible for 14-day free trial ($0.00).
      for (var i = 0; i < 5; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, 500));
        await tester.pump();
      }
      await tester.tap(find.text('Pro'));
      await tester.pump();
      expect(find.text('\$0.00'), findsOneWidget);

      // Scroll down to CTA and activate the server-validated 14-day Pro trial.
      for (var i = 0; i < 5; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -450));
        await tester.pump();
      }
      await tester.ensureVisible(submitBtn);
      await tester.pump();
      await tester.tap(submitBtn);
      await pumpHttpUntil(
        tester,
        () => trialCalls == 1 && !provider.isMutating,
      );
      expect(provider.isPremium, isTrue);
      expect(provider.currentPlanId, 'pro');

      httpClient.close(force: true);
    },
  );
}
