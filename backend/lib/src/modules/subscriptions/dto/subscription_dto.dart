import '../../../shared/exceptions/api_exception.dart';
import '../models/subscription_models.dart';

/// Request DTO for `POST /api/v1/subscriptions/trial`.
///
/// Rejects any client-supplied entitlement overrides (`status`, `provider`,
/// `isActive`, `effectiveUntil`, `trialUsed`) per SRS §12.4.
class StartTrialDto {
  const StartTrialDto({required this.billingCycle});

  final String billingCycle;

  static const Set<String> _allowedKeys = <String>{'billingCycle'};
  static const Set<String> _allowedCycles = <String>{'monthly', 'annual'};

  factory StartTrialDto.fromJson(Map<String, Object?> json) {
    for (final key in json.keys) {
      if (!_allowedKeys.contains(key)) {
        throw BadRequestException(
          'Unsupported or restricted subscription field "$key".',
          code: 'invalid_subscription_field',
        );
      }
    }
    final rawCycle = (json['billingCycle'] as String? ?? 'annual')
        .trim()
        .toLowerCase();
    if (!_allowedCycles.contains(rawCycle)) {
      throw const BadRequestException(
        'billingCycle must be either "monthly" or "annual".',
        code: 'invalid_billing_cycle',
      );
    }
    return StartTrialDto(billingCycle: rawCycle);
  }
}

/// Request DTO for `POST /api/v1/subscriptions/cancel` (SRS §6.5 / BR-017).
class CancelSubscriptionDto {
  const CancelSubscriptionDto({required this.confirm, this.immediate = false});

  final bool confirm;
  final bool immediate;

  static const Set<String> _allowedKeys = <String>{'confirm', 'immediate'};

  factory CancelSubscriptionDto.fromJson(Map<String, Object?> json) {
    for (final key in json.keys) {
      if (!_allowedKeys.contains(key)) {
        throw BadRequestException(
          'Unsupported cancellation field "$key".',
          code: 'invalid_cancel_field',
        );
      }
    }
    final confirm = json['confirm'];
    if (confirm is! bool || !confirm) {
      throw const BadRequestException(
        'Explicit confirmation (confirm: true) is required to cancel a subscription.',
        code: 'confirmation_required',
      );
    }
    final immediate = json['immediate'];
    if (immediate != null && immediate is! bool) {
      throw const BadRequestException('immediate must be a boolean.');
    }
    return CancelSubscriptionDto(
      confirm: true,
      immediate: immediate as bool? ?? false,
    );
  }
}

/// Request DTO for `POST /api/v1/subscriptions/checkout`.
///
/// Strictly prohibits raw payment card fields (`cardNumber`, `pan`, `cvv`,
/// `expiry`) and client-submitted payment success flags (`status`, `paid`,
/// `succeeded`) per PCI safety and SRS §11.1 / §12.4.
class CheckoutIntentDto {
  const CheckoutIntentDto({
    required this.planId,
    required this.billingCycle,
    required this.paymentMethod,
    required this.billingCountry,
    this.billingPostalCode,
    this.idempotencyKey,
  });

  final String planId;
  final String billingCycle;
  final String paymentMethod;
  final String billingCountry;
  final String? billingPostalCode;
  final String? idempotencyKey;

  static const Set<String> _allowedKeys = <String>{
    'planId',
    'billingCycle',
    'paymentMethod',
    'billingCountry',
    'billingPostalCode',
    'idempotencyKey',
  };
  static const Set<String> _prohibitedCardKeys = <String>{
    'cardnumber',
    'pan',
    'cvv',
    'cvc',
    'securitycode',
    'expiry',
    'expirydate',
    'expmonth',
    'expyear',
    'cardholdername',
  };
  static const Set<String> _paidPlans = <String>{'pro', 'studio'};
  static const Set<String> _allowedCycles = <String>{'monthly', 'annual'};
  static const Set<String> _allowedMethods = <String>{
    'google_play',
    'apple_iap',
    'card',
  };
  static final RegExp _iso2Country = RegExp(r'^[A-Z]{2}$');

  factory CheckoutIntentDto.fromJson(Map<String, Object?> json) {
    for (final key in json.keys) {
      if (_prohibitedCardKeys.contains(key.toLowerCase())) {
        throw BadRequestException(
          'Raw card field "$key" is strictly prohibited. Card entry must occur only through a hosted payment provider.',
          code: 'raw_card_data_prohibited',
        );
      }
      if (!_allowedKeys.contains(key)) {
        throw BadRequestException(
          'Unsupported or restricted checkout field "$key".',
          code: 'invalid_checkout_field',
        );
      }
    }

    final rawPlan = (json['planId'] as String? ?? '').trim().toLowerCase();
    if (!_paidPlans.contains(rawPlan)) {
      throw const BadRequestException(
        'planId must be "pro" or "studio".',
        code: 'invalid_plan_id',
      );
    }

    final rawCycle = (json['billingCycle'] as String? ?? 'annual')
        .trim()
        .toLowerCase();
    if (!_allowedCycles.contains(rawCycle)) {
      throw const BadRequestException(
        'billingCycle must be either "monthly" or "annual".',
        code: 'invalid_billing_cycle',
      );
    }

    final rawMethod = (json['paymentMethod'] as String? ?? 'google_play')
        .trim()
        .toLowerCase();
    if (!_allowedMethods.contains(rawMethod)) {
      throw const BadRequestException(
        'paymentMethod must be one of: google_play, apple_iap, card.',
        code: 'invalid_payment_method',
      );
    }

    final rawCountry = (json['billingCountry'] as String? ?? 'US')
        .trim()
        .toUpperCase();
    if (!_iso2Country.hasMatch(rawCountry)) {
      throw const BadRequestException(
        'billingCountry must be a 2-letter ISO country code (e.g. US, GB, PK, DE).',
        code: 'invalid_billing_country',
      );
    }

    final rawPostal = json['billingPostalCode'];
    if (rawPostal != null && rawPostal is! String) {
      throw const BadRequestException('billingPostalCode must be a string.');
    }
    final postal = (rawPostal as String?)?.trim();
    if (postal != null && postal.length > 20) {
      throw const BadRequestException(
        'billingPostalCode must be at most 20 characters.',
      );
    }

    final rawIdempotency = json['idempotencyKey'];
    if (rawIdempotency != null && rawIdempotency is! String) {
      throw const BadRequestException('idempotencyKey must be a string.');
    }
    final idempotency = (rawIdempotency as String?)?.trim();
    if (idempotency != null && idempotency.length > 80) {
      throw const BadRequestException(
        'idempotencyKey must be at most 80 characters.',
      );
    }

    return CheckoutIntentDto(
      planId: rawPlan,
      billingCycle: rawCycle,
      paymentMethod: rawMethod,
      billingCountry: rawCountry,
      billingPostalCode: (postal == null || postal.isEmpty) ? null : postal,
      idempotencyKey: (idempotency == null || idempotency.isEmpty)
          ? null
          : idempotency,
    );
  }
}

/// Signed webhook payload sent by the configured payment provider to
/// `POST /api/v1/subscriptions/webhook` (SRS §11.1).
class PaymentWebhookDto {
  const PaymentWebhookDto({
    required this.transactionId,
    required this.eventType,
    this.providerReference,
  });

  final String transactionId;
  final String eventType;
  final String? providerReference;

  static const Set<String> _allowedEvents = <String>{
    'payment.succeeded',
    'payment.failed',
    'payment.refunded',
  };

  factory PaymentWebhookDto.fromJson(Map<String, Object?> json) {
    final txId = (json['transactionId'] as String? ?? '').trim();
    if (txId.isEmpty) {
      throw const BadRequestException('transactionId is required.');
    }
    final eventType = (json['eventType'] as String? ?? '').trim().toLowerCase();
    if (!_allowedEvents.contains(eventType)) {
      throw const BadRequestException(
        'eventType must be payment.succeeded, payment.failed, or payment.refunded.',
      );
    }
    final ref = (json['providerReference'] as String?)?.trim();
    return PaymentWebhookDto(
      transactionId: txId,
      eventType: eventType,
      providerReference: (ref == null || ref.isEmpty) ? null : ref,
    );
  }
}

/// Query validator for `GET /api/v1/subscriptions/entitlements/check?feature=`.
class EntitlementCheckQueryDto {
  const EntitlementCheckQueryDto({required this.feature});

  final String feature;

  factory EntitlementCheckQueryDto.fromQuery(Map<String, String> query) {
    final feature = (query['feature'] ?? '').trim().toLowerCase();
    if (feature.isEmpty || !PremiumFeature.all.contains(feature)) {
      throw BadRequestException(
        'feature must be one of: ${PremiumFeature.all.join(', ')}.',
        code: 'invalid_entitlement_feature',
      );
    }
    return EntitlementCheckQueryDto(feature: feature);
  }
}
