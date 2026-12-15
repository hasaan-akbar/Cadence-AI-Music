import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/sponsored_audio/providers/sponsored_audio_provider.dart';
import 'package:cadence_ai/features/sponsored_audio/repositories/sponsored_audio_repository.dart';
import 'package:cadence_ai/features/sponsored_audio/screens/sponsored_audio_screen.dart';
import 'package:cadence_ai/features/sponsored_audio/services/sponsored_audio_service.dart';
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
    'SponsoredAudioScreen truthfully reports unconfigured ad provider, shows real queue track, persists consent, and navigates to Membership',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var consentAccepted = false;
      var consentPatchCalls = 0;

      late HttpServer server;
      await tester.runAsync(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest request) async {
          final path = request.uri.path;
          final method = request.method;

          Map<String, Object?> statusPayload() => <String, Object?>{
            'adProviderConfigured': false,
            'adProvider': 'unconfigured',
            'adFreeEntitled': false,
            'currentTier': 'free',
            'consentRequired': true,
            'consentAccepted': consentAccepted,
            'shouldShowSponsoredBreak': false,
            'reasonCode': 'ad_provider_not_configured',
            'statusMessage': 'No advertising provider is configured on this server (AD_PROVIDER unset). Playback continues uninterrupted.',
            'disclosureText': 'Sponsored audio interludes require explicit disclosure consent and a configured ad provider.',
            'activeSlot': null,
            'savedOffers': const <Object?>[],
          };

          if (path == '/api/v1/sponsored-audio/status' && method == 'GET') {
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': statusPayload(),
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/sponsored-audio/consent' &&
              method == 'PATCH') {
            final raw = await utf8.decoder.bind(request).join();
            final decoded = jsonDecode(raw) as Map<String, dynamic>;
            consentPatchCalls++;
            consentAccepted = decoded['consentAccepted'] == true;
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': statusPayload(),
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
      final provider = SponsoredAudioProvider(
        repository: SponsoredAudioRepository(
          service: SponsoredAudioService(
            apiClient: ApiClient(
              baseUrl: 'http://127.0.0.1:${server.port}',
              httpClient: httpClient,
            ),
          ),
        ),
        readAccessToken: () async => 'valid-jwt',
      );
      addTearDown(provider.dispose);

      final queueProvider = QueueProvider();
      queueProvider.setQueue(const <TrackModel>[
        TrackModel(
          id: 'trk_1',
          title: 'Current Track',
          artistId: 'art_1',
          artistName: 'Artist A',
          audioUrl: 'https://cdn.example.com/trk_1.mp3',
          durationSeconds: 180,
        ),
        TrackModel(
          id: 'trk_2',
          title: 'Next Real Queue Song',
          artistId: 'art_2',
          artistName: 'Real Composer',
          audioUrl: 'https://cdn.example.com/trk_2.mp3',
          durationSeconds: 210,
        ),
      ]);
      addTearDown(queueProvider.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          routes: <String, WidgetBuilder>{
            RouteNames.membership: (_) =>
                const Scaffold(body: Text('Pro Membership Destination')),
          },
          home: SponsoredAudioScreen(
            sponsoredProvider: provider,
            queueProvider: queueProvider,
          ),
        ),
      );

      await pumpHttpUntil(
        tester,
        () => provider.hasLoadedOnce && !provider.isLoading,
      );

      // Verifies honest dependency state and ZERO hardcoded Stitch mock copy.
      expect(
        find.byKey(const ValueKey<String>('sponsored_unavailable_card')),
        findsOneWidget,
      );
      expect(find.text('No Advertising Provider Configured'), findsOneWidget);
      expect(find.textContaining('Sennheiser'), findsNothing);
      expect(find.textContaining('AMBEO'), findsNothing);
      expect(find.textContaining('CADENCE-SPATIAL'), findsNothing);
      expect(find.textContaining('Kaelen Vance'), findsNothing);
      expect(find.textContaining('First Month Free'), findsNothing);

      // Real Up Next track from QueueProvider.
      expect(find.text('Next Real Queue Song • Real Composer'), findsOneWidget);

      // Toggle Ad-Disclosure Consent switch -> persists via PATCH /consent.
      await tester.tap(
        find.byKey(const ValueKey<String>('sponsored_consent_switch')),
      );
      await pumpHttpUntil(
        tester,
        () => consentPatchCalls == 1 && !provider.isMutating,
      );
      expect(provider.status.consentAccepted, isTrue);

      // Tap Explore Cadence Pro -> navigates to Membership route.
      final upgradeBtn = find.byKey(
        const ValueKey<String>('sponsored_upgrade_pro_btn'),
      );
      await tester.ensureVisible(upgradeBtn);
      await tester.pump();
      await tester.tap(upgradeBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Pro Membership Destination'), findsOneWidget);

      httpClient.close(force: true);
    },
  );

  testWidgets(
    'SponsoredAudioScreen shows Ad-Free Listening Active for Pro members with zero upsell',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late HttpServer server;
      await tester.runAsync(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest request) async {
          if (request.uri.path == '/api/v1/sponsored-audio/status') {
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'adProviderConfigured': true,
                    'adProvider': 'approved_ad_network',
                    'adFreeEntitled': true,
                    'currentTier': 'pro',
                    'consentRequired': false,
                    'consentAccepted': false,
                    'shouldShowSponsoredBreak': false,
                    'reasonCode': 'ad_free_membership',
                    'statusMessage': 'Your active membership includes ad-free listening with zero sponsored breaks.',
                    'disclosureText': 'Pro members hear zero sponsored breaks.',
                    'activeSlot': null,
                    'savedOffers': const <Object?>[],
                  },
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
      final provider = SponsoredAudioProvider(
        repository: SponsoredAudioRepository(
          service: SponsoredAudioService(
            apiClient: ApiClient(
              baseUrl: 'http://127.0.0.1:${server.port}',
              httpClient: httpClient,
            ),
          ),
        ),
        readAccessToken: () async => 'pro-jwt',
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: SponsoredAudioScreen(sponsoredProvider: provider),
        ),
      );

      await pumpHttpUntil(
        tester,
        () => provider.hasLoadedOnce && !provider.isLoading,
      );

      expect(
        find.byKey(const ValueKey<String>('sponsored_ad_free_card')),
        findsOneWidget,
      );
      expect(find.text('Ad-Free Listening Active'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('sponsored_upgrade_pro_btn')),
        findsNothing,
      );

      httpClient.close(force: true);
    },
  );
}
