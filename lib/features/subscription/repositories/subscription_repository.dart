import '../models/subscription_model.dart';
import '../models/subscription_plan_model.dart';
import '../services/subscription_service.dart';

/// Repository coordinating backend subscription plans, verified MongoDB
/// entitlement state, trial/cancel mutations, and server authorization checks.
class SubscriptionRepository {
  SubscriptionRepository({SubscriptionService? service})
    : _service = service ?? SubscriptionService();

  final SubscriptionService _service;

  Future<SubscriptionOverviewModel> loadOverview({String? accessToken}) async {
    final data = await _service.fetchPlansCatalog(accessToken: accessToken);

    final rawPlans = data['plans'];
    final plans = rawPlans is List
        ? rawPlans
              .whereType<Map>()
              .map(
                (p) =>
                    SubscriptionPlanModel.fromMap(Map<String, dynamic>.from(p)),
              )
              .toList(growable: false)
        : const <SubscriptionPlanModel>[];

    final rawMatrix = data['comparisonMatrix'];
    final matrix = rawMatrix is List
        ? rawMatrix
              .whereType<Map>()
              .map(
                (r) =>
                    SubscriptionSpecRow.fromMap(Map<String, dynamic>.from(r)),
              )
              .toList(growable: false)
        : const <SubscriptionSpecRow>[];

    final rawBilling = data['billing'];
    final billing = rawBilling is Map
        ? SubscriptionBillingInfo.fromMap(Map<String, dynamic>.from(rawBilling))
        : const SubscriptionBillingInfo();

    final rawSub = data['currentSubscription'];
    final currentSubscription = rawSub is Map
        ? SubscriptionModel.fromMap(Map<String, dynamic>.from(rawSub))
        : null;

    return SubscriptionOverviewModel(
      plans: plans,
      comparisonMatrix: matrix,
      billing: billing,
      currentSubscription: currentSubscription,
    );
  }

  Future<SubscriptionModel?> getUserSubscription(String accessToken) async {
    final data = await _service.fetchSubscription(accessToken);
    if (data == null) return null;
    return SubscriptionModel.fromMap(data);
  }

  Future<EntitlementCheckModel> checkEntitlement({
    required String accessToken,
    required String feature,
  }) async {
    final data = await _service.checkEntitlement(
      accessToken: accessToken,
      feature: feature,
    );
    return EntitlementCheckModel.fromMap(data);
  }

  Future<SubscriptionModel> startTrial({
    required String accessToken,
    required String billingCycle,
  }) async {
    final data = await _service.startTrial(
      accessToken: accessToken,
      billingCycle: billingCycle,
    );
    return SubscriptionModel.fromMap(data);
  }

  Future<SubscriptionModel> cancelSubscription({
    required String accessToken,
    bool immediate = false,
  }) async {
    final data = await _service.cancelSubscription(
      accessToken: accessToken,
      immediate: immediate,
    );
    return SubscriptionModel.fromMap(data);
  }

  Future<PaymentTransactionModel> createCheckoutIntent({
    required String accessToken,
    required String planId,
    required String billingCycle,
    String paymentMethod = 'google_play',
    String billingCountry = 'US',
    String? billingPostalCode,
    String? idempotencyKey,
  }) async {
    final data = await _service.createCheckoutIntent(
      accessToken: accessToken,
      planId: planId,
      billingCycle: billingCycle,
      paymentMethod: paymentMethod,
      billingCountry: billingCountry,
      billingPostalCode: billingPostalCode,
      idempotencyKey: idempotencyKey,
    );
    return PaymentTransactionModel.fromMap(data);
  }

  Future<List<PaymentTransactionModel>> fetchTransactions({
    required String accessToken,
    int limit = 20,
  }) async {
    final data = await _service.fetchTransactions(
      accessToken: accessToken,
      limit: limit,
    );
    final raw = data['transactions'];
    if (raw is! List) return const <PaymentTransactionModel>[];
    return raw
        .whereType<Map>()
        .map(
          (item) =>
              PaymentTransactionModel.fromMap(Map<String, dynamic>.from(item)),
        )
        .toList(growable: false);
  }
}
