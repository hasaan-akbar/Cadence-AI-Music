import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemorySponsoredRepo implements SponsoredAudioRepository {
  _InMemorySponsoredRepo({this.campaign});

  final SponsoredCampaignRecord? campaign;
  final Map<String, bool> _consent = <String, bool>{};
  final Map<String, List<SavedSponsoredOfferRecord>> _offers =
      <String, List<SavedSponsoredOfferRecord>>{};

  @override
  Future<UserSponsoredStateRecord> getUserSponsoredState(String userId) async {
    return UserSponsoredStateRecord(
      consentAccepted: _consent[userId] ?? false,
      savedOffers: _offers[userId] ?? const <SavedSponsoredOfferRecord>[],
    );
  }

  @override
  Future<UserSponsoredStateRecord> updateConsent({
    required String userId,
    required bool consentAccepted,
  }) async {
    _consent[userId] = consentAccepted;
    return getUserSponsoredState(userId);
  }

  @override
  Future<SponsoredCampaignRecord?> findActiveCampaign() async => campaign;

  @override
  Future<SponsoredCampaignRecord?> findCampaignById(String campaignId) async =>
      campaign?.campaignId == campaignId ? campaign : null;

  @override
  Future<List<SavedSponsoredOfferRecord>> saveOffer({
    required String userId,
    required SavedSponsoredOfferRecord offer,
  }) async {
    final current = _offers[userId] ?? const <SavedSponsoredOfferRecord>[];
    final next = <SavedSponsoredOfferRecord>[
      offer,
      ...current.where((o) => o.campaignId != offer.campaignId),
    ];
    _offers[userId] = next;
    return next;
  }

  @override
  Future<List<SavedSponsoredOfferRecord>> removeOffer({
    required String userId,
    required String campaignId,
  }) async {
    final current = _offers[userId] ?? const <SavedSponsoredOfferRecord>[];
    final next = current
        .where((o) => o.campaignId != campaignId)
        .toList(growable: false);
    _offers[userId] = next;
    return next;
  }
}

class _InMemorySubsRepo implements SubscriptionsRepository {
  _InMemorySubsRepo(this._records);

  final Map<String, SubscriptionRecord> _records;

  @override
  Future<SubscriptionRecord?> findByUserId(String userId) async =>
      _records[userId];

  @override
  Future<SubscriptionRecord> upsertSubscription(
    SubscriptionRecord record,
  ) async {
    _records[record.userId] = record;
    return record;
  }

  @override
  Future<int> countMonthlyStemIsolations({
    required String userId,
    required DateTime monthStartUtc,
  }) async => 0;

  @override
  Future<PaymentTransactionRecord?> findTransactionById(
    String transactionId,
  ) async => null;

  @override
  Future<PaymentTransactionRecord?> findTransactionByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  }) async => null;

  @override
  Future<PaymentTransactionRecord> createTransaction(
    PaymentTransactionRecord record,
  ) async => record;

  @override
  Future<PaymentTransactionRecord> updateTransaction(
    PaymentTransactionRecord record,
  ) async => record;

  @override
  Future<List<PaymentTransactionRecord>> listTransactionsForUser({
    required String userId,
    int limit = 20,
  }) async => const <PaymentTransactionRecord>[];
}

class _StubSessionRepository implements SessionRepository {
  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async => null;

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => null;
}

void main() {
  const testSecret = 'test-signing-secret-sponsored-audio-only';

  String signToken(String userId) {
    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': 'ses_sp_01',
      'role': 'listener',
    });
    return jwt.sign(
      SecretKey(testSecret),
      expiresIn: const Duration(minutes: 15),
    );
  }

  Handler buildHandler({
    String? adProviderName,
    SponsoredCampaignRecord? campaign,
  }) {
    final env = EnvironmentConfig.fromMap(const <String, String>{
      'APP_ENV': 'test',
      'JWT_SECRET': testSecret,
    });
    final config = AppConfig.fromEnvironment(env);
    final subsRepo = _InMemorySubsRepo(<String, SubscriptionRecord>{
      'usr_pro': SubscriptionRecord(
        userId: 'usr_pro',
        planId: 'pro',
        status: 'active',
        billingCycle: 'annual',
        provider: 'stripe',
        effectiveFrom: DateTime.now().toUtc().subtract(const Duration(days: 1)),
        effectiveUntil: DateTime.now().toUtc().add(const Duration(days: 30)),
        updatedAt: DateTime.now().toUtc(),
      ),
    });
    final subsService = SubscriptionsService(subsRepo);
    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: _StubSessionRepository(),
    );
    final sponsoredService = SponsoredAudioService(
      repository: _InMemorySponsoredRepo(campaign: campaign),
      subscriptionsService: subsService,
      adProviderName: adProviderName,
    );
    final routes = SponsoredAudioRoutes(
      sessionService: authSessionService,
      controller: SponsoredAudioController(
        service: sponsoredService,
        sessionService: authSessionService,
      ),
    );
    return ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        sponsoredAudioRouter: routes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  }

  group('/api/v1/sponsored-audio truthfulness & entitlement rules', () {
    test('reports ad_provider_not_configured without simulated ads when AD_PROVIDER is unset', () async {
      final handler = buildHandler();
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/sponsored-audio/status'),
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(data['adProviderConfigured'], isFalse);
      expect(data['shouldShowSponsoredBreak'], isFalse);
      expect(data['activeSlot'], isNull);
      expect(data['reasonCode'], 'ad_provider_not_configured');

      // Saving an offer returns 503 when no ad provider is configured.
      final token = signToken('usr_free');
      final saveRes = await handler(
        Request(
          'POST',
          Uri.parse(
            'http://localhost:8080/api/v1/sponsored-audio/offers/cmp_1/save',
          ),
          headers: <String, String>{'authorization': 'Bearer $token'},
        ),
      );
      expect(saveRes.statusCode, 503);
    });

    test('exempts active Pro members from sponsored breaks even when an ad provider is configured', () async {
      final handler = buildHandler(
        adProviderName: 'approved_ad_network',
        campaign: const SponsoredCampaignRecord(
          campaignId: 'cmp_real_01',
          sponsorName: 'Audio Partner',
          headline: 'Studio Acoustic Showcase',
          description: 'Real campaign description.',
          audioUrl: 'https://cdn.example.com/ad.mp3',
          durationSeconds: 30,
          skipAfterSeconds: 5,
          offerTitle: 'Partner Offer',
          offerCode: 'PARTNER10',
        ),
      );

      final proToken = signToken('usr_pro');
      final proRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/sponsored-audio/status'),
          headers: <String, String>{'authorization': 'Bearer $proToken'},
        ),
      );
      expect(proRes.statusCode, 200);
      final proData =
          (jsonDecode(await proRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(proData['adFreeEntitled'], isTrue);
      expect(proData['shouldShowSponsoredBreak'], isFalse);
      expect(proData['activeSlot'], isNull);
      expect(proData['reasonCode'], 'ad_free_membership');
    });

    test('requires explicit consent before delivering configured campaign and supports owner-scoped offer save/remove', () async {
      final handler = buildHandler(
        adProviderName: 'approved_ad_network',
        campaign: const SponsoredCampaignRecord(
          campaignId: 'cmp_real_01',
          sponsorName: 'Audio Partner',
          headline: 'Studio Acoustic Showcase',
          description: 'Real campaign description.',
          audioUrl: 'https://cdn.example.com/ad.mp3',
          durationSeconds: 30,
          skipAfterSeconds: 5,
          offerTitle: 'Partner Offer',
          offerCode: 'PARTNER10',
        ),
      );

      // Unauthenticated consent mutation rejected with 401.
      final unauthConsent = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/sponsored-audio/consent'),
          body: jsonEncode(<String, Object?>{'consentAccepted': true}),
        ),
      );
      expect(unauthConsent.statusCode, 401);

      final freeToken = signToken('usr_free');

      // Before consent: slot withheld.
      final beforeRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/sponsored-audio/status'),
          headers: <String, String>{'authorization': 'Bearer $freeToken'},
        ),
      );
      final beforeData =
          (jsonDecode(await beforeRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(beforeData['reasonCode'], 'consent_required');
      expect(beforeData['activeSlot'], isNull);

      // Persist explicit consent.
      final consentRes = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/sponsored-audio/consent'),
          headers: <String, String>{
            'authorization': 'Bearer $freeToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'consentAccepted': true}),
        ),
      );
      expect(consentRes.statusCode, 200);
      final consentData =
          (jsonDecode(await consentRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(consentData['consentAccepted'], isTrue);
      expect(consentData['shouldShowSponsoredBreak'], isTrue);
      expect(
        (consentData['activeSlot'] as Map<String, Object?>)['campaignId'],
        'cmp_real_01',
      );

      // Unknown campaign offer returns 404.
      final missingRes = await handler(
        Request(
          'POST',
          Uri.parse(
            'http://localhost:8080/api/v1/sponsored-audio/offers/fake_id/save',
          ),
          headers: <String, String>{'authorization': 'Bearer $freeToken'},
        ),
      );
      expect(missingRes.statusCode, 404);

      // Valid campaign offer saves and removes cleanly.
      final saveRes = await handler(
        Request(
          'POST',
          Uri.parse(
            'http://localhost:8080/api/v1/sponsored-audio/offers/cmp_real_01/save',
          ),
          headers: <String, String>{'authorization': 'Bearer $freeToken'},
        ),
      );
      expect(saveRes.statusCode, 200);
      final saveData =
          (jsonDecode(await saveRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect((saveData['savedOffers'] as List<Object?>).length, 1);

      final removeRes = await handler(
        Request(
          'DELETE',
          Uri.parse(
            'http://localhost:8080/api/v1/sponsored-audio/offers/cmp_real_01',
          ),
          headers: <String, String>{'authorization': 'Bearer $freeToken'},
        ),
      );
      expect(removeRes.statusCode, 200);
      final removeData =
          (jsonDecode(await removeRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(removeData['savedOffers'], isEmpty);
    });
  });
}
