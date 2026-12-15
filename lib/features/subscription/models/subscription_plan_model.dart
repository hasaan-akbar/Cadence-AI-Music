/// Represents an available Cadence AI membership tier returned by
/// `GET /api/v1/subscriptions/plans` (SRS FR-SUB-01, Screen 33).
class SubscriptionPlanModel {
  const SubscriptionPlanModel({
    required this.id,
    required this.name,
    required this.priceLabel,
    this.tagline = '',
    this.badge = '',
    this.isFeatured = false,
    this.monthlyPriceUsd = 0.0,
    this.annualMonthlyPriceUsd = 0.0,
    this.annualSavingsPercent = 0,
    this.trialDays = 0,
    this.features = const <String>[],
    this.entitlements = const <String>[],
    this.monthlyStemLimit,
    this.monthlyStudioTaskLimit = 10,
    this.offlineVaultLimitGb = 5,
    this.maxAudioQuality = 'high',
  });

  final String id;
  final String name;
  final String priceLabel;
  final String tagline;
  final String badge;
  final bool isFeatured;
  final double monthlyPriceUsd;
  final double annualMonthlyPriceUsd;
  final int annualSavingsPercent;
  final int trialDays;
  final List<String> features;
  final List<String> entitlements;
  final int? monthlyStemLimit;
  final int monthlyStudioTaskLimit;
  final int offlineVaultLimitGb;
  final String maxAudioQuality;

  bool get isFree => id == 'free' || monthlyPriceUsd <= 0;

  double priceForCycle(String billingCycle) =>
      billingCycle == 'monthly' ? monthlyPriceUsd : annualMonthlyPriceUsd;

  String formattedPrice(String billingCycle) =>
      '\$${priceForCycle(billingCycle).toStringAsFixed(2)}';

  String billingCaption(String billingCycle) {
    if (isFree) return '/ month';
    return billingCycle == 'monthly'
        ? '/ month, billed monthly'
        : '/ month, billed annually';
  }

  factory SubscriptionPlanModel.fromMap(Map<String, dynamic> map) {
    final limits = map['limits'] is Map
        ? Map<String, dynamic>.from(map['limits'] as Map)
        : const <String, dynamic>{};

    return SubscriptionPlanModel(
      id: (map['id'] as String?) ?? (map['planId'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      priceLabel: (map['priceLabel'] as String?) ?? '',
      tagline: (map['tagline'] as String?) ?? '',
      badge: (map['badge'] as String?) ?? '',
      isFeatured: (map['isFeatured'] as bool?) ?? false,
      monthlyPriceUsd: (map['monthlyPriceUsd'] as num?)?.toDouble() ?? 0.0,
      annualMonthlyPriceUsd:
          (map['annualMonthlyPriceUsd'] as num?)?.toDouble() ?? 0.0,
      annualSavingsPercent: (map['annualSavingsPercent'] as num?)?.round() ?? 0,
      trialDays: (map['trialDays'] as num?)?.round() ?? 0,
      features: List<String>.from(
        map['features'] as Iterable? ?? const <String>[],
      ),
      entitlements: List<String>.from(
        map['entitlements'] as Iterable? ?? const <String>[],
      ),
      monthlyStemLimit: (limits['monthlyStemLimit'] as num?)?.round(),
      monthlyStudioTaskLimit:
          (limits['monthlyStudioTaskLimit'] as num?)?.round() ?? 10,
      offlineVaultLimitGb:
          (limits['offlineVaultLimitGb'] as num?)?.round() ?? 5,
      maxAudioQuality: (limits['maxAudioQuality'] as String?) ?? 'high',
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'priceLabel': priceLabel,
      'tagline': tagline,
      'badge': badge,
      'isFeatured': isFeatured,
      'monthlyPriceUsd': monthlyPriceUsd,
      'annualMonthlyPriceUsd': annualMonthlyPriceUsd,
      'annualSavingsPercent': annualSavingsPercent,
      'trialDays': trialDays,
      'features': features,
      'entitlements': entitlements,
    };
  }
}

/// Comparison spec matrix row returned by `GET /api/v1/subscriptions/plans`.
class SubscriptionSpecRow {
  const SubscriptionSpecRow({
    required this.feature,
    required this.free,
    required this.pro,
    required this.studio,
  });

  final String feature;
  final String free;
  final String pro;
  final String studio;

  factory SubscriptionSpecRow.fromMap(Map<String, dynamic> map) {
    return SubscriptionSpecRow(
      feature: (map['feature'] as String?) ?? '',
      free: (map['free'] as String?) ?? '',
      pro: (map['pro'] as String?) ?? '',
      studio: (map['studio'] as String?) ?? '',
    );
  }
}

/// Server-reported billing gateway configuration & trial availability metadata.
class SubscriptionBillingInfo {
  const SubscriptionBillingInfo({
    this.paymentProviderConfigured = false,
    this.paymentProvider = 'unconfigured',
    this.trialAvailable = true,
    this.trialDurationDays = 14,
    this.statusMessage = '',
  });

  final bool paymentProviderConfigured;
  final String paymentProvider;
  final bool trialAvailable;
  final int trialDurationDays;
  final String statusMessage;

  factory SubscriptionBillingInfo.fromMap(Map<String, dynamic> map) {
    return SubscriptionBillingInfo(
      paymentProviderConfigured:
          (map['paymentProviderConfigured'] as bool?) ?? false,
      paymentProvider: (map['paymentProvider'] as String?) ?? 'unconfigured',
      trialAvailable: (map['trialAvailable'] as bool?) ?? true,
      trialDurationDays: (map['trialDurationDays'] as num?)?.round() ?? 14,
      statusMessage: (map['statusMessage'] as String?) ?? '',
    );
  }
}
