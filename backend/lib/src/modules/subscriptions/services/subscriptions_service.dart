import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../../../shared/exceptions/api_exception.dart';
import '../dto/subscription_dto.dart';
import '../models/subscription_models.dart';
import '../repositories/subscriptions_repository.dart';

/// Authoritative backend service for subscription plans, MongoDB entitlement
/// state, one-time trial lifecycle, cancellation, sanitized checkout
/// transactions, HMAC-SHA256 payment provider webhook verification, and
/// server-side premium feature authorization (SRS FR-SUB-01, FR-SUB-02,
/// BR-011, BR-016, §8.2, §11.1, §12.4).
class SubscriptionsService {
  SubscriptionsService(
    this._repository, {
    this.paymentProviderName,
    this.paymentWebhookSecret,
    DateTime Function()? clock,
    Random? random,
  }) : _clock = clock ?? _utcNow,
       _random = random ?? Random.secure();

  final SubscriptionsRepository _repository;
  final String? paymentProviderName;
  final String? paymentWebhookSecret;
  final DateTime Function() _clock;
  final Random _random;

  bool get isPaymentProviderConfigured =>
      paymentProviderName != null && paymentProviderName!.trim().isNotEmpty;

  bool get isWebhookConfigured =>
      paymentWebhookSecret != null && paymentWebhookSecret!.trim().isNotEmpty;

  /// Returns public subscription catalog, comparison matrix, payment gateway
  /// configuration status, and — when [userId] is authenticated — the caller's
  /// live MongoDB entitlement state.
  Future<Map<String, Object?>> getPlansCatalog({String? userId}) async {
    Map<String, Object?>? currentSubscription;
    if (userId != null && userId.isNotEmpty) {
      currentSubscription = await getUserSubscription(userId);
    }

    return <String, Object?>{
      'plans': SubscriptionPlanCatalog.orderedPlans
          .map((plan) => plan.toApiJson())
          .toList(growable: false),
      'comparisonMatrix': SubscriptionPlanCatalog.comparisonMatrix,
      'billing': <String, Object?>{
        'paymentProviderConfigured': isPaymentProviderConfigured,
        'paymentProvider': isPaymentProviderConfigured
            ? paymentProviderName
            : 'unconfigured',
        'webhookVerificationConfigured': isWebhookConfigured,
        'supportedPaymentMethods': <String>['google_play', 'apple_iap', 'card'],
        'trialAvailable': true,
        'trialDurationDays': SubscriptionPlanCatalog.pro.trialDays,
        'statusMessage': isPaymentProviderConfigured
            ? 'Payments verified server-side via $paymentProviderName webhooks.'
            : 'Direct paid checkout requires configuring PAYMENT_PROVIDER and PAYMENT_WEBHOOK_SECRET on the server; eligible accounts may activate the 14-day Pro trial.',
      },
      'currentSubscription': currentSubscription,
    };
  }

  /// Returns the caller's verified MongoDB entitlement record and current
  /// calendar-month AI Studio stem usage.
  Future<Map<String, Object?>> getUserSubscription(String userId) async {
    final now = _clock();
    final record =
        await _repository.findByUserId(userId) ??
        SubscriptionRecord.defaultFree(userId);
    final monthStart = DateTime.utc(now.year, now.month, 1);
    final stemsUsed = await _repository.countMonthlyStemIsolations(
      userId: userId,
      monthStartUtc: monthStart,
    );
    return record.toApiJson(monthlyStemsUsed: stemsUsed, now: now);
  }

  /// Evaluates whether [userId] is entitled to [feature] purely from trusted
  /// MongoDB entitlement state (SRS FR-SUB-02, BR-016).
  Future<EntitlementCheckResult> checkEntitlement({
    required String userId,
    required String feature,
  }) async {
    final now = _clock();
    final record =
        await _repository.findByUserId(userId) ??
        SubscriptionRecord.defaultFree(userId);
    final currentTier = record.effectivePlanId(now: now);
    final plan = SubscriptionPlanCatalog.byId(currentTier);
    final allowed = plan.entitlements.contains(feature);
    final requiredTier = _requiredTierForFeature(feature);

    return EntitlementCheckResult(
      feature: feature,
      allowed: allowed,
      currentTier: currentTier,
      requiredTier: requiredTier,
      reason: allowed
          ? 'Entitled via active ${plan.name} membership.'
          : '${_labelForFeature(feature)} requires Cadence ${_capitalize(requiredTier)} membership.',
    );
  }

  /// Enforces backend authorization for a premium feature, throwing HTTP 403
  /// (`premium_required`) when the caller's MongoDB entitlement does not allow
  /// [feature].
  Future<void> requireFeature({
    required String userId,
    required String feature,
  }) async {
    final check = await checkEntitlement(userId: userId, feature: feature);
    if (!check.allowed) {
      throw ForbiddenException.withCode(
        check.reason,
        code: 'premium_required',
        details: check.toApiJson(),
      );
    }
  }

  /// Enforces server-side monthly AI Studio stem isolation quota based on
  /// trusted MongoDB subscription entitlement (Free: 3/month; Pro/Studio:
  /// unlimited).
  Future<void> requireStemIsolationQuota(String userId) async {
    final now = _clock();
    final record =
        await _repository.findByUserId(userId) ??
        SubscriptionRecord.defaultFree(userId);
    final tier = record.effectivePlanId(now: now);
    final plan = SubscriptionPlanCatalog.byId(tier);
    final limit = plan.monthlyStemLimit;
    if (limit == null) return;

    final monthStart = DateTime.utc(now.year, now.month, 1);
    final used = await _repository.countMonthlyStemIsolations(
      userId: userId,
      monthStartUtc: monthStart,
    );
    if (used >= limit) {
      throw ForbiddenException.withCode(
        'Free tier includes $limit AI stem isolations per month ($used/$limit used). Upgrade to Cadence Pro for unlimited stems.',
        code: 'premium_required',
        details: <String, Object?>{
          'feature': PremiumFeature.unlimitedStems,
          'currentTier': tier,
          'requiredTier': 'pro',
          'monthlyStemsUsed': used,
          'monthlyStemLimit': limit,
        },
      );
    }
  }

  /// Starts a backend-validated, one-time 14-day Cadence Pro trial in MongoDB.
  Future<Map<String, Object?>> startTrial({
    required String userId,
    required StartTrialDto dto,
  }) async {
    final now = _clock();
    final existing = await _repository.findByUserId(userId);
    if (existing != null) {
      if (existing.isPremiumActive(now: now)) {
        throw const ConflictException(
          'Your account already has an active premium membership.',
          code: 'subscription_already_active',
        );
      }
      if (existing.trialUsed) {
        throw const ConflictException(
          'The 14-day Pro trial has already been used on this account.',
          code: 'trial_already_used',
        );
      }
    }

    final record = SubscriptionRecord(
      userId: userId,
      planId: 'pro',
      status: 'trialing',
      billingCycle: dto.billingCycle,
      provider: 'cadence_trial',
      effectiveFrom: now,
      effectiveUntil: now.add(
        Duration(days: SubscriptionPlanCatalog.pro.trialDays),
      ),
      trialUsed: true,
      cancelAtPeriodEnd: false,
      updatedAt: now,
    );
    await _repository.upsertSubscription(record);
    return getUserSubscription(userId);
  }

  /// Cancels an active or trialing subscription after explicit confirmation.
  Future<Map<String, Object?>> cancelSubscription({
    required String userId,
    required CancelSubscriptionDto dto,
  }) async {
    final now = _clock();
    final existing = await _repository.findByUserId(userId);
    if (existing == null || !existing.isPremiumActive(now: now)) {
      throw const BadRequestException(
        'No active premium membership or trial to cancel.',
        code: 'no_active_subscription',
      );
    }

    final updated = SubscriptionRecord(
      userId: existing.userId,
      planId: dto.immediate ? 'free' : existing.planId,
      status: dto.immediate ? 'active' : 'canceled',
      billingCycle: existing.billingCycle,
      provider: dto.immediate ? 'none' : existing.provider,
      effectiveFrom: existing.effectiveFrom,
      effectiveUntil: dto.immediate ? now : existing.effectiveUntil,
      trialUsed: existing.trialUsed,
      cancelAtPeriodEnd: !dto.immediate,
      updatedAt: now,
    );
    await _repository.upsertSubscription(updated);
    return getUserSubscription(userId);
  }

  /// Creates an idempotent, pending payment transaction record in MongoDB when
  /// a payment provider is configured, or truthfully reports HTTP 503 when no
  /// payment gateway is configured (SRS Screen 09, §11.1, BR-011).
  ///
  /// NEVER activates premium entitlements from a client request alone;
  /// activation happens strictly inside [processSignedWebhook].
  Future<({PaymentTransactionRecord transaction, bool replayed})>
  createCheckoutIntent({
    required String userId,
    required CheckoutIntentDto dto,
  }) async {
    if (!isPaymentProviderConfigured) {
      throw const ServiceUnavailableException(
        'Paid billing is unavailable because no payment gateway is configured on this server (PAYMENT_PROVIDER / PAYMENT_WEBHOOK_SECRET unset). Eligible accounts can activate the 14-day Pro trial instead.',
        'payment_provider_not_configured',
      );
    }

    if (dto.idempotencyKey != null) {
      final existing = await _repository.findTransactionByIdempotencyKey(
        userId: userId,
        idempotencyKey: dto.idempotencyKey!,
      );
      if (existing != null) {
        return (transaction: existing, replayed: true);
      }
    }

    final plan = SubscriptionPlanCatalog.byId(dto.planId);
    final amountUsd = dto.billingCycle == 'annual'
        ? double.parse((plan.annualMonthlyPriceUsd * 12).toStringAsFixed(2))
        : plan.monthlyPriceUsd;
    final now = _clock();

    final tx = PaymentTransactionRecord(
      transactionId: _generateTransactionId(),
      userId: userId,
      planId: plan.planId,
      billingCycle: dto.billingCycle,
      paymentMethod: dto.paymentMethod,
      provider: paymentProviderName!.trim(),
      amountUsd: amountUsd,
      currency: 'USD',
      status: 'pending_provider_verification',
      billingCountry: dto.billingCountry,
      billingPostalCode: dto.billingPostalCode,
      idempotencyKey: dto.idempotencyKey,
      createdAt: now,
      updatedAt: now,
    );
    final saved = await _repository.createTransaction(tx);
    return (transaction: saved, replayed: false);
  }

  /// Lists owner-scoped sanitized payment transactions from MongoDB.
  Future<Map<String, Object?>> listTransactions({
    required String userId,
    int limit = 20,
  }) async {
    final clamped = limit.clamp(1, 50);
    final items = await _repository.listTransactionsForUser(
      userId: userId,
      limit: clamped,
    );
    return <String, Object?>{
      'transactions': items.map((t) => t.toApiJson()).toList(growable: false),
      'count': items.length,
    };
  }

  /// Verifies an HMAC-SHA256 signed webhook from the configured payment
  /// provider (`X-Cadence-Signature`) and updates MongoDB transaction +
  /// subscription entitlement state (SRS §11.1, §8.2, BR-016).
  Future<Map<String, Object?>> processSignedWebhook({
    required String rawBody,
    required String? signatureHeader,
  }) async {
    if (!isPaymentProviderConfigured || !isWebhookConfigured) {
      throw const ServiceUnavailableException(
        'Payment webhook verification is not configured on this server.',
        'payment_webhook_not_configured',
      );
    }

    final providedSig = (signatureHeader ?? '').trim().toLowerCase();
    if (providedSig.isEmpty) {
      throw const UnauthorizedException('Missing payment webhook signature.');
    }

    final hmac = Hmac.sha256();
    final mac = await hmac.calculateMac(
      utf8.encode(rawBody),
      secretKey: SecretKey(utf8.encode(paymentWebhookSecret!.trim())),
    );
    final expectedSig = _bytesToHex(mac.bytes);
    if (!_constantTimeEquals(providedSig, expectedSig)) {
      throw const UnauthorizedException('Invalid payment webhook signature.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } on FormatException {
      throw const BadRequestException('Webhook payload must be valid JSON.');
    }
    if (decoded is! Map<String, Object?>) {
      throw const BadRequestException('Webhook payload must be a JSON object.');
    }

    final dto = PaymentWebhookDto.fromJson(decoded);
    final existingTx = await _repository.findTransactionById(dto.transactionId);
    if (existingTx == null) {
      throw const NotFoundException('Payment transaction not found.');
    }

    final now = _clock();
    final String nextTxStatus;
    if (dto.eventType == 'payment.succeeded') {
      nextTxStatus = 'completed';
    } else if (dto.eventType == 'payment.refunded') {
      nextTxStatus = 'refunded';
    } else {
      nextTxStatus = 'failed';
    }

    final updatedTx = await _repository.updateTransaction(
      existingTx.copyWith(
        status: nextTxStatus,
        providerReference:
            dto.providerReference ?? existingTx.providerReference,
        verifiedAt: now,
        updatedAt: now,
      ),
    );

    final existingSub = await _repository.findByUserId(existingTx.userId);
    if (dto.eventType == 'payment.succeeded') {
      final duration = existingTx.billingCycle == 'annual'
          ? const Duration(days: 365)
          : const Duration(days: 30);
      await _repository.upsertSubscription(
        SubscriptionRecord(
          userId: existingTx.userId,
          planId: existingTx.planId,
          status: 'active',
          billingCycle: existingTx.billingCycle,
          provider: existingTx.provider,
          effectiveFrom: now,
          effectiveUntil: now.add(duration),
          trialUsed: existingSub?.trialUsed ?? false,
          cancelAtPeriodEnd: false,
          updatedAt: now,
        ),
      );
    } else if (dto.eventType == 'payment.refunded' && existingSub != null) {
      await _repository.upsertSubscription(
        SubscriptionRecord(
          userId: existingTx.userId,
          planId: 'free',
          status: 'active',
          billingCycle: existingSub.billingCycle,
          provider: 'none',
          effectiveFrom: existingSub.effectiveFrom,
          effectiveUntil: now,
          trialUsed: existingSub.trialUsed,
          cancelAtPeriodEnd: false,
          updatedAt: now,
        ),
      );
    }

    return <String, Object?>{
      'transaction': updatedTx.toApiJson(),
      'subscription': await getUserSubscription(existingTx.userId),
    };
  }

  String _generateTransactionId() {
    final buffer = StringBuffer('tx_');
    for (var i = 0; i < 10; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static String _bytesToHex(List<int> bytes) {
    final buffer = StringBuffer();
    for (final b in bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  static String _requiredTierForFeature(String feature) {
    if (feature == PremiumFeature.studioSynthesisPro) return 'studio';
    return 'pro';
  }

  static String _labelForFeature(String feature) {
    switch (feature) {
      case PremiumFeature.losslessAudio:
        return 'Lossless audio streaming';
      case PremiumFeature.hiresAudio:
        return 'Hi-Res audio streaming';
      case PremiumFeature.unlimitedStems:
        return 'Unlimited AI stem isolation';
      case PremiumFeature.studioSynthesisPro:
        return 'Studio synthesis quota';
      case PremiumFeature.extendedDownloads:
        return 'Extended offline vault';
      default:
        return 'This premium feature';
    }
  }

  static String _capitalize(String value) =>
      value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';

  static DateTime _utcNow() => DateTime.now().toUtc();
}
