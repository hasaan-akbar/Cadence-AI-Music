import 'subscription_plan_model.dart';

/// Server-reported monthly quota & audio limits derived from the user's active
/// MongoDB entitlement record.
class SubscriptionUsageModel {
  const SubscriptionUsageModel({
    this.monthlyStemsUsed = 0,
    this.monthlyStemLimit = 3,
    this.monthlyStudioTaskLimit = 10,
    this.offlineVaultLimitGb = 5,
    this.maxAudioQuality = 'high',
  });

  final int monthlyStemsUsed;
  final int? monthlyStemLimit;
  final int monthlyStudioTaskLimit;
  final int offlineVaultLimitGb;
  final String maxAudioQuality;

  factory SubscriptionUsageModel.fromMap(Map<String, dynamic> map) {
    return SubscriptionUsageModel(
      monthlyStemsUsed: (map['monthlyStemsUsed'] as num?)?.round() ?? 0,
      monthlyStemLimit: (map['monthlyStemLimit'] as num?)?.round(),
      monthlyStudioTaskLimit:
          (map['monthlyStudioTaskLimit'] as num?)?.round() ?? 10,
      offlineVaultLimitGb: (map['offlineVaultLimitGb'] as num?)?.round() ?? 5,
      maxAudioQuality: (map['maxAudioQuality'] as String?) ?? 'high',
    );
  }
}

/// Represents a user's backend-verified subscription & entitlement record from
/// MongoDB (`GET /api/v1/subscriptions/me`, SRS §8.2, §10.1, BR-016).
class SubscriptionModel {
  const SubscriptionModel({
    required this.userId,
    required this.planId,
    required this.isActive,
    this.planName = 'Cadence Free',
    this.status = 'active',
    this.isPremium = false,
    this.billingCycle = 'annual',
    this.provider = 'none',
    this.effectiveFrom,
    this.renewsAt,
    this.trialUsed = false,
    this.trialEligible = true,
    this.cancelAtPeriodEnd = false,
    this.entitlements = const <String>[],
    this.usage = const SubscriptionUsageModel(),
  });

  final String userId;
  final String planId;
  final bool isActive;
  final String planName;
  final String status;
  final bool isPremium;
  final String billingCycle;
  final String provider;
  final DateTime? effectiveFrom;
  final DateTime? renewsAt;
  final bool trialUsed;
  final bool trialEligible;
  final bool cancelAtPeriodEnd;
  final List<String> entitlements;
  final SubscriptionUsageModel usage;

  bool get isTrialing => status == 'trialing' && isPremium;

  bool hasEntitlement(String feature) => entitlements.contains(feature);

  factory SubscriptionModel.fromMap(Map<String, dynamic> map) {
    final rawUsage = map['usage'];
    final usage = rawUsage is Map
        ? SubscriptionUsageModel.fromMap(Map<String, dynamic>.from(rawUsage))
        : const SubscriptionUsageModel();

    return SubscriptionModel(
      userId: (map['userId'] as String?) ?? '',
      planId: (map['planId'] as String?) ?? 'free',
      planName: (map['planName'] as String?) ?? 'Cadence Free',
      status: (map['status'] as String?) ?? 'active',
      isActive: (map['isActive'] as bool?) ?? true,
      isPremium: (map['isPremium'] as bool?) ?? false,
      billingCycle: (map['billingCycle'] as String?) ?? 'annual',
      provider: (map['provider'] as String?) ?? 'none',
      effectiveFrom: _parseDate(map['effectiveFrom']),
      renewsAt: _parseDate(map['renewsAt'] ?? map['effectiveUntil']),
      trialUsed: (map['trialUsed'] as bool?) ?? false,
      trialEligible: (map['trialEligible'] as bool?) ?? true,
      cancelAtPeriodEnd: (map['cancelAtPeriodEnd'] as bool?) ?? false,
      entitlements: List<String>.from(
        map['entitlements'] as Iterable? ?? const <String>[],
      ),
      usage: usage,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'userId': userId,
      'planId': planId,
      'planName': planName,
      'status': status,
      'isActive': isActive,
      'isPremium': isPremium,
      'billingCycle': billingCycle,
      'provider': provider,
      'effectiveFrom': effectiveFrom?.toUtc().toIso8601String(),
      'renewsAt': renewsAt?.toUtc().toIso8601String(),
      'trialUsed': trialUsed,
      'trialEligible': trialEligible,
      'cancelAtPeriodEnd': cancelAtPeriodEnd,
      'entitlements': entitlements,
    };
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is String && raw.isNotEmpty) {
      return DateTime.tryParse(raw)?.toUtc();
    }
    return null;
  }
}

/// Authoritative server-side entitlement verification response from
/// `GET /api/v1/subscriptions/entitlements/check`.
class EntitlementCheckModel {
  const EntitlementCheckModel({
    required this.feature,
    required this.allowed,
    required this.currentTier,
    required this.requiredTier,
    required this.reason,
  });

  final String feature;
  final bool allowed;
  final String currentTier;
  final String requiredTier;
  final String reason;

  factory EntitlementCheckModel.fromMap(Map<String, dynamic> map) {
    return EntitlementCheckModel(
      feature: (map['feature'] as String?) ?? '',
      allowed: (map['allowed'] as bool?) ?? false,
      currentTier: (map['currentTier'] as String?) ?? 'free',
      requiredTier: (map['requiredTier'] as String?) ?? 'pro',
      reason: (map['reason'] as String?) ?? '',
    );
  }
}

/// Combined catalog + user entitlement payload returned by
/// [SubscriptionRepository.loadOverview].
class SubscriptionOverviewModel {
  const SubscriptionOverviewModel({
    required this.plans,
    required this.comparisonMatrix,
    required this.billing,
    this.currentSubscription,
  });

  final List<SubscriptionPlanModel> plans;
  final List<SubscriptionSpecRow> comparisonMatrix;
  final SubscriptionBillingInfo billing;
  final SubscriptionModel? currentSubscription;
}

/// Sanitized payment transaction record returned by
/// `GET /api/v1/subscriptions/transactions` and
/// `POST /api/v1/subscriptions/checkout` (never contains raw card details).
class PaymentTransactionModel {
  const PaymentTransactionModel({
    required this.transactionId,
    required this.planId,
    required this.planName,
    required this.billingCycle,
    required this.paymentMethod,
    required this.provider,
    required this.amountUsd,
    this.currency = 'USD',
    required this.status,
    required this.billingCountry,
    this.providerReference,
    required this.createdAt,
    this.verifiedAt,
  });

  final String transactionId;
  final String planId;
  final String planName;
  final String billingCycle;
  final String paymentMethod;
  final String provider;
  final double amountUsd;
  final String currency;
  final String status;
  final String billingCountry;
  final String? providerReference;
  final DateTime createdAt;
  final DateTime? verifiedAt;

  factory PaymentTransactionModel.fromMap(Map<String, dynamic> map) {
    return PaymentTransactionModel(
      transactionId: (map['transactionId'] as String?) ?? '',
      planId: (map['planId'] as String?) ?? 'pro',
      planName: (map['planName'] as String?) ?? 'Cadence Pro',
      billingCycle: (map['billingCycle'] as String?) ?? 'annual',
      paymentMethod: (map['paymentMethod'] as String?) ?? 'google_play',
      provider: (map['provider'] as String?) ?? 'unconfigured',
      amountUsd: (map['amountUsd'] as num?)?.toDouble() ?? 0.0,
      currency: (map['currency'] as String?) ?? 'USD',
      status: (map['status'] as String?) ?? 'pending_provider_verification',
      billingCountry: (map['billingCountry'] as String?) ?? 'US',
      providerReference: map['providerReference'] as String?,
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      verifiedAt: map['verifiedAt'] is String
          ? DateTime.tryParse(map['verifiedAt'] as String)?.toUtc()
          : null,
    );
  }
}

/// Typed navigation arguments passed to `RouteNames.checkout`.
class CheckoutRouteArgs {
  const CheckoutRouteArgs({this.planId = 'pro', this.billingCycle = 'annual'});

  final String planId;
  final String billingCycle;
}
