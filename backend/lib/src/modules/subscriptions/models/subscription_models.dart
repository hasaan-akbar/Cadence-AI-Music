/// Canonical feature keys enforced server-side by [SubscriptionsService]
/// (SRS FR-SUB-02, BR-016, §12.4).
abstract final class PremiumFeature {
  static const String losslessAudio = 'lossless_audio';
  static const String hiresAudio = 'hires_audio';
  static const String unlimitedStems = 'unlimited_stems';
  static const String studioSynthesisPro = 'studio_synthesis_pro';
  static const String extendedDownloads = 'extended_downloads';

  static const Set<String> all = <String>{
    losslessAudio,
    hiresAudio,
    unlimitedStems,
    studioSynthesisPro,
    extendedDownloads,
  };
}

/// Publicly readable subscription plan definition returned by
/// `GET /api/v1/subscriptions/plans`.
class SubscriptionPlanRecord {
  const SubscriptionPlanRecord({
    required this.planId,
    required this.name,
    required this.tagline,
    required this.badge,
    required this.isFeatured,
    required this.monthlyPriceUsd,
    required this.annualMonthlyPriceUsd,
    required this.annualSavingsPercent,
    required this.trialDays,
    required this.features,
    required this.entitlements,
    required this.monthlyStemLimit,
    required this.monthlyStudioTaskLimit,
    required this.offlineVaultLimitGb,
    required this.maxAudioQuality,
  });

  final String planId;
  final String name;
  final String tagline;
  final String badge;
  final bool isFeatured;
  final double monthlyPriceUsd;
  final double annualMonthlyPriceUsd;
  final int annualSavingsPercent;
  final int trialDays;
  final List<String> features;
  final List<String> entitlements;

  /// `null` means unlimited.
  final int? monthlyStemLimit;
  final int monthlyStudioTaskLimit;
  final int offlineVaultLimitGb;
  final String maxAudioQuality;

  Map<String, Object?> toApiJson() => <String, Object?>{
    'id': planId,
    'planId': planId,
    'name': name,
    'tagline': tagline,
    'badge': badge,
    'isFeatured': isFeatured,
    'monthlyPriceUsd': monthlyPriceUsd,
    'annualMonthlyPriceUsd': annualMonthlyPriceUsd,
    'annualSavingsPercent': annualSavingsPercent,
    'trialDays': trialDays,
    'priceLabel': monthlyPriceUsd <= 0
        ? '\$0.00 / month'
        : '\$${annualMonthlyPriceUsd.toStringAsFixed(2)} / month',
    'features': features,
    'entitlements': entitlements,
    'limits': <String, Object?>{
      'monthlyStemLimit': monthlyStemLimit,
      'monthlyStudioTaskLimit': monthlyStudioTaskLimit,
      'offlineVaultLimitGb': offlineVaultLimitGb,
      'maxAudioQuality': maxAudioQuality,
    },
  };
}

/// Authoritative catalog of Cadence AI membership tiers and spec matrix rows
/// (SRS Screen 33, FR-SUB-01, FR-SUB-02).
abstract final class SubscriptionPlanCatalog {
  static const int freeMonthlyStemLimit = 3;

  static const SubscriptionPlanRecord free = SubscriptionPlanRecord(
    planId: 'free',
    name: 'Cadence Free',
    tagline: 'Core music streaming, personal playlists, lyrics, and discovery.',
    badge: 'Standard',
    isFeatured: false,
    monthlyPriceUsd: 0.0,
    annualMonthlyPriceUsd: 0.0,
    annualSavingsPercent: 0,
    trialDays: 0,
    features: <String>[
      'Standard & High streaming quality (up to 320 kbps)',
      'Personal playlists, synchronized lyrics & AI discovery',
      'Up to 3 AI Studio stem isolations per month',
      'Up to 5 GB local offline download vault',
    ],
    entitlements: <String>[],
    monthlyStemLimit: freeMonthlyStemLimit,
    monthlyStudioTaskLimit: 10,
    offlineVaultLimitGb: 5,
    maxAudioQuality: 'high',
  );

  static const SubscriptionPlanRecord pro = SubscriptionPlanRecord(
    planId: 'pro',
    name: 'Cadence Pro',
    tagline: 'Lossless & Hi-Res playback, unlimited AI stem isolation, and expanded offline vault.',
    badge: 'Most Popular',
    isFeatured: true,
    monthlyPriceUsd: 14.99,
    annualMonthlyPriceUsd: 11.99,
    annualSavingsPercent: 20,
    trialDays: 14,
    features: <String>[
      'Lossless & Hi-Res audio streaming tiers (server-authorized)',
      'Unlimited AI Studio stem isolation & GridFS stem playback',
      'Expanded 100 GB local offline vault & priority AI queue',
      'Full Listening Insights history & account data export',
      'Uninterrupted continuous AI Radio & playlist curation',
    ],
    entitlements: <String>[
      PremiumFeature.losslessAudio,
      PremiumFeature.hiresAudio,
      PremiumFeature.unlimitedStems,
      PremiumFeature.extendedDownloads,
    ],
    monthlyStemLimit: null,
    monthlyStudioTaskLimit: 100,
    offlineVaultLimitGb: 100,
    maxAudioQuality: 'hires',
  );

  static const SubscriptionPlanRecord studio = SubscriptionPlanRecord(
    planId: 'studio',
    name: 'Cadence Studio',
    tagline: 'Built for power creators using high-volume AI Studio synthesis and stem workflows.',
    badge: 'Creator Studio',
    isFeatured: false,
    monthlyPriceUsd: 29.99,
    annualMonthlyPriceUsd: 23.99,
    annualSavingsPercent: 20,
    trialDays: 0,
    features: <String>[
      'Everything included in Cadence Pro',
      'Up to 500 monthly AI Studio synthesis & stem tasks',
      'Priority AI Studio processing & GridFS master storage',
      'Up to 250 GB local offline download vault',
    ],
    entitlements: <String>[
      PremiumFeature.losslessAudio,
      PremiumFeature.hiresAudio,
      PremiumFeature.unlimitedStems,
      PremiumFeature.studioSynthesisPro,
      PremiumFeature.extendedDownloads,
    ],
    monthlyStemLimit: null,
    monthlyStudioTaskLimit: 500,
    offlineVaultLimitGb: 250,
    maxAudioQuality: 'hires',
  );

  static const List<SubscriptionPlanRecord> orderedPlans =
      <SubscriptionPlanRecord>[pro, studio, free];

  static SubscriptionPlanRecord byId(String planId) {
    switch (planId.trim().toLowerCase()) {
      case 'pro':
        return pro;
      case 'studio':
        return studio;
      default:
        return free;
    }
  }

  static List<Map<String, Object?>> get comparisonMatrix =>
      <Map<String, Object?>>[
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
        <String, Object?>{
          'feature': 'AI Studio Quota',
          'free': '10 / mo',
          'pro': '100 / mo',
          'studio': '500 / mo',
        },
        <String, Object?>{
          'feature': 'Offline Vault',
          'free': '5 GB',
          'pro': '100 GB',
          'studio': '250 GB',
        },
      ];
}

/// Trusted MongoDB subscription/entitlement record persisted in `subscriptions`
/// (SRS §10.1, §8.2, BR-016).
class SubscriptionRecord {
  const SubscriptionRecord({
    required this.userId,
    required this.planId,
    required this.status,
    required this.billingCycle,
    required this.provider,
    required this.effectiveFrom,
    this.effectiveUntil,
    this.trialUsed = false,
    this.cancelAtPeriodEnd = false,
    required this.updatedAt,
  });

  final String userId;

  /// `'free' | 'pro' | 'studio'`
  final String planId;

  /// `'active' | 'trialing' | 'canceled' | 'expired'`
  final String status;

  /// `'monthly' | 'annual'`
  final String billingCycle;

  /// `'none' | 'cadence_trial' | 'stripe' | 'google_play' | 'apple_iap'`
  final String provider;
  final DateTime effectiveFrom;
  final DateTime? effectiveUntil;
  final bool trialUsed;
  final bool cancelAtPeriodEnd;
  final DateTime updatedAt;

  factory SubscriptionRecord.defaultFree(String userId) {
    final now = DateTime.now().toUtc();
    return SubscriptionRecord(
      userId: userId,
      planId: 'free',
      status: 'active',
      billingCycle: 'annual',
      provider: 'none',
      effectiveFrom: now,
      effectiveUntil: null,
      trialUsed: false,
      cancelAtPeriodEnd: false,
      updatedAt: now,
    );
  }

  /// Resolves the effective plan tier strictly using server clock + effective
  /// dates (SRS §8.2). Expired or canceled-past-period records revert to `free`.
  String effectivePlanId({DateTime? now}) {
    final clock = (now ?? DateTime.now()).toUtc();
    if (planId == 'free') return 'free';
    if (status == 'expired') return 'free';
    if (status == 'canceled') {
      if (effectiveUntil == null || !effectiveUntil!.isAfter(clock)) {
        return 'free';
      }
      return planId;
    }
    if (status == 'active' || status == 'trialing') {
      if (effectiveUntil != null && !effectiveUntil!.isAfter(clock)) {
        return 'free';
      }
      return planId;
    }
    return 'free';
  }

  String effectiveStatus({DateTime? now}) {
    final clock = (now ?? DateTime.now()).toUtc();
    if (planId == 'free') return 'active';
    if (effectiveUntil != null && !effectiveUntil!.isAfter(clock)) {
      return 'expired';
    }
    return status;
  }

  bool isPremiumActive({DateTime? now}) => effectivePlanId(now: now) != 'free';

  bool isTrialEligible({DateTime? now}) =>
      !trialUsed && !isPremiumActive(now: now);

  factory SubscriptionRecord.fromDocument(Map<String, dynamic> doc) {
    return SubscriptionRecord(
      userId: (doc['userId'] as String?) ?? '',
      planId: (doc['planId'] as String?) ?? 'free',
      status: (doc['status'] as String?) ?? 'active',
      billingCycle: (doc['billingCycle'] as String?) ?? 'annual',
      provider: (doc['provider'] as String?) ?? 'none',
      effectiveFrom: _readDate(doc['effectiveFrom']) ?? DateTime.now().toUtc(),
      effectiveUntil: _readDate(doc['effectiveUntil']),
      trialUsed: (doc['trialUsed'] as bool?) ?? false,
      cancelAtPeriodEnd: (doc['cancelAtPeriodEnd'] as bool?) ?? false,
      updatedAt: _readDate(doc['updatedAt']) ?? DateTime.now().toUtc(),
    );
  }

  Map<String, Object?> toDocument() => <String, Object?>{
    'userId': userId,
    'planId': planId,
    'status': status,
    'billingCycle': billingCycle,
    'provider': provider,
    'effectiveFrom': effectiveFrom.toUtc(),
    'effectiveUntil': effectiveUntil?.toUtc(),
    'trialUsed': trialUsed,
    'cancelAtPeriodEnd': cancelAtPeriodEnd,
    'updatedAt': updatedAt.toUtc(),
  };

  Map<String, Object?> toApiJson({
    required int monthlyStemsUsed,
    DateTime? now,
  }) {
    final resolvedPlanId = effectivePlanId(now: now);
    final resolvedStatus = effectiveStatus(now: now);
    final plan = SubscriptionPlanCatalog.byId(resolvedPlanId);
    final premium = resolvedPlanId != 'free';
    return <String, Object?>{
      'userId': userId,
      'planId': resolvedPlanId,
      'planName': plan.name,
      'status': resolvedStatus,
      'isActive': true,
      'isPremium': premium,
      'billingCycle': billingCycle,
      'provider': provider,
      'effectiveFrom': effectiveFrom.toUtc().toIso8601String(),
      'effectiveUntil': effectiveUntil?.toUtc().toIso8601String(),
      'renewsAt': effectiveUntil?.toUtc().toIso8601String(),
      'trialUsed': trialUsed,
      'trialEligible': isTrialEligible(now: now),
      'cancelAtPeriodEnd': cancelAtPeriodEnd,
      'entitlements': plan.entitlements,
      'usage': <String, Object?>{
        'monthlyStemsUsed': monthlyStemsUsed,
        'monthlyStemLimit': plan.monthlyStemLimit,
        'monthlyStudioTaskLimit': plan.monthlyStudioTaskLimit,
        'offlineVaultLimitGb': plan.offlineVaultLimitGb,
        'maxAudioQuality': plan.maxAudioQuality,
      },
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  static DateTime? _readDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }
}

/// Structured result of a backend entitlement check (`FR-SUB-02`, `BR-016`).
class EntitlementCheckResult {
  const EntitlementCheckResult({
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

  Map<String, Object?> toApiJson() => <String, Object?>{
    'feature': feature,
    'allowed': allowed,
    'currentTier': currentTier,
    'requiredTier': requiredTier,
    'reason': reason,
  };
}

/// Sanitized MongoDB payment transaction record persisted in
/// `payment_transactions` (SRS §11.1, BR-011).
///
/// Strictly NEVER stores raw card numbers, CVVs, or card expiry dates.
class PaymentTransactionRecord {
  const PaymentTransactionRecord({
    required this.transactionId,
    required this.userId,
    required this.planId,
    required this.billingCycle,
    required this.paymentMethod,
    required this.provider,
    required this.amountUsd,
    this.currency = 'USD',
    required this.status,
    required this.billingCountry,
    this.billingPostalCode,
    this.idempotencyKey,
    this.providerReference,
    required this.createdAt,
    this.verifiedAt,
    required this.updatedAt,
  });

  final String transactionId;
  final String userId;
  final String planId;
  final String billingCycle;

  /// `'google_play' | 'apple_iap' | 'card'`
  final String paymentMethod;
  final String provider;
  final double amountUsd;
  final String currency;

  /// `'pending_provider_verification' | 'completed' | 'failed' | 'refunded'`
  final String status;
  final String billingCountry;
  final String? billingPostalCode;
  final String? idempotencyKey;
  final String? providerReference;
  final DateTime createdAt;
  final DateTime? verifiedAt;
  final DateTime updatedAt;

  PaymentTransactionRecord copyWith({
    String? status,
    String? providerReference,
    DateTime? verifiedAt,
    DateTime? updatedAt,
  }) {
    return PaymentTransactionRecord(
      transactionId: transactionId,
      userId: userId,
      planId: planId,
      billingCycle: billingCycle,
      paymentMethod: paymentMethod,
      provider: provider,
      amountUsd: amountUsd,
      currency: currency,
      status: status ?? this.status,
      billingCountry: billingCountry,
      billingPostalCode: billingPostalCode,
      idempotencyKey: idempotencyKey,
      providerReference: providerReference ?? this.providerReference,
      createdAt: createdAt,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory PaymentTransactionRecord.fromDocument(Map<String, dynamic> doc) {
    return PaymentTransactionRecord(
      transactionId: (doc['transactionId'] as String?) ?? '',
      userId: (doc['userId'] as String?) ?? '',
      planId: (doc['planId'] as String?) ?? 'pro',
      billingCycle: (doc['billingCycle'] as String?) ?? 'annual',
      paymentMethod: (doc['paymentMethod'] as String?) ?? 'google_play',
      provider: (doc['provider'] as String?) ?? 'unconfigured',
      amountUsd: (doc['amountUsd'] as num?)?.toDouble() ?? 0.0,
      currency: (doc['currency'] as String?) ?? 'USD',
      status: (doc['status'] as String?) ?? 'pending_provider_verification',
      billingCountry: (doc['billingCountry'] as String?) ?? 'US',
      billingPostalCode: doc['billingPostalCode'] as String?,
      idempotencyKey: doc['idempotencyKey'] as String?,
      providerReference: doc['providerReference'] as String?,
      createdAt: _parseDate(doc['createdAt']) ?? DateTime.now().toUtc(),
      verifiedAt: _parseDate(doc['verifiedAt']),
      updatedAt: _parseDate(doc['updatedAt']) ?? DateTime.now().toUtc(),
    );
  }

  Map<String, Object?> toDocument() => <String, Object?>{
    'transactionId': transactionId,
    'userId': userId,
    'planId': planId,
    'billingCycle': billingCycle,
    'paymentMethod': paymentMethod,
    'provider': provider,
    'amountUsd': amountUsd,
    'currency': currency,
    'status': status,
    'billingCountry': billingCountry,
    'billingPostalCode': billingPostalCode,
    'idempotencyKey': idempotencyKey,
    'providerReference': providerReference,
    'createdAt': createdAt.toUtc(),
    'verifiedAt': verifiedAt?.toUtc(),
    'updatedAt': updatedAt.toUtc(),
  };

  Map<String, Object?> toApiJson() => <String, Object?>{
    'transactionId': transactionId,
    'planId': planId,
    'planName': SubscriptionPlanCatalog.byId(planId).name,
    'billingCycle': billingCycle,
    'paymentMethod': paymentMethod,
    'provider': provider,
    'amountUsd': amountUsd,
    'currency': currency,
    'status': status,
    'billingCountry': billingCountry,
    'providerReference': providerReference,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'verifiedAt': verifiedAt?.toUtc().toIso8601String(),
  };

  static DateTime? _parseDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }
}
