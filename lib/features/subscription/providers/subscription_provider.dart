import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/subscription_model.dart';
import '../models/subscription_plan_model.dart';
import '../repositories/subscription_repository.dart';

/// `ChangeNotifier` state provider for Cadence AI Pro Membership plans,
/// backend-verified MongoDB entitlement state, trial activation, cancellation,
/// and live premium feature authorization checks (SRS FR-SUB-01, FR-SUB-02,
/// Screen 33, BR-016).
class SubscriptionProvider extends ChangeNotifier {
  SubscriptionProvider({
    SubscriptionRepository? repository,
    this.readAccessToken,
  }) : _repository = repository ?? SubscriptionRepository();

  final SubscriptionRepository _repository;
  final Future<String?> Function()? readAccessToken;

  List<SubscriptionPlanModel> _plans = const <SubscriptionPlanModel>[];
  List<SubscriptionSpecRow> _comparisonMatrix = const <SubscriptionSpecRow>[];
  SubscriptionBillingInfo _billing = const SubscriptionBillingInfo();
  SubscriptionModel? _subscription;
  EntitlementCheckModel? _lastEntitlementCheck;
  List<PaymentTransactionModel> _transactions =
      const <PaymentTransactionModel>[];
  PaymentTransactionModel? _lastCheckoutTransaction;

  String _billingCycle = 'annual';
  bool _isLoading = false;
  bool _isLoadingTransactions = false;
  bool _isMutating = false;
  bool _hasLoadedOnce = false;
  bool _isAuthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  bool _isDisposed = false;
  int _requestToken = 0;

  List<SubscriptionPlanModel> get plans => _plans;
  List<SubscriptionSpecRow> get comparisonMatrix => _comparisonMatrix;
  SubscriptionBillingInfo get billing => _billing;
  SubscriptionModel? get subscription => _subscription;
  EntitlementCheckModel? get lastEntitlementCheck => _lastEntitlementCheck;
  List<PaymentTransactionModel> get transactions => _transactions;
  PaymentTransactionModel? get lastCheckoutTransaction =>
      _lastCheckoutTransaction;
  String get billingCycle => _billingCycle;
  bool get isAnnual => _billingCycle == 'annual';
  bool get isLoading => _isLoading;
  bool get isLoadingTransactions => _isLoadingTransactions;
  bool get isMutating => _isMutating;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isAuthenticated => _isAuthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;

  String get currentPlanId => _subscription?.planId ?? 'free';
  bool get isPremium => _subscription?.isPremium ?? false;
  bool get isTrialEligible =>
      _isAuthenticated && (_subscription?.trialEligible ?? true);

  void setBillingCycle(String cycle) {
    final normalized = cycle == 'monthly' ? 'monthly' : 'annual';
    if (_billingCycle == normalized) return;
    _billingCycle = normalized;
    _safeNotify();
  }

  Future<String?> _getToken() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  /// Loads public plans catalog + caller's verified MongoDB entitlement when
  /// authenticated (falls back cleanly to guest catalog if token is absent or
  /// expired).
  Future<void> loadMembership({bool silent = false}) async {
    final tokenId = ++_requestToken;
    final accessToken = await _getToken();
    if (tokenId != _requestToken || _isDisposed) return;

    final hasToken = accessToken != null && accessToken.trim().isEmpty == false;
    if (!silent) {
      _isLoading = true;
    }
    _errorMessage = null;
    _isSessionExpired = false;
    _safeNotify();

    try {
      final overview = await _repository.loadOverview(
        accessToken: hasToken ? accessToken : null,
      );
      if (tokenId != _requestToken || _isDisposed) return;
      _plans = overview.plans;
      _comparisonMatrix = overview.comparisonMatrix;
      _billing = overview.billing;
      _subscription = overview.currentSubscription;
      _isAuthenticated = hasToken && overview.currentSubscription != null;
      _hasLoadedOnce = true;
    } on UnauthorizedNetworkException {
      if (tokenId != _requestToken || _isDisposed) return;
      _isAuthenticated = false;
      _isSessionExpired = true;
      _subscription = null;
      // Still load the guest-safe public catalog so plans remain visible.
      try {
        final guestOverview = await _repository.loadOverview();
        if (tokenId != _requestToken || _isDisposed) return;
        _plans = guestOverview.plans;
        _comparisonMatrix = guestOverview.comparisonMatrix;
        _billing = guestOverview.billing;
      } catch (_) {}
      _errorMessage = 'Your session expired. Sign in again to view or manage your membership.';
      _hasLoadedOnce = true;
    } on NetworkException catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = e.message;
      _hasLoadedOnce = true;
    } catch (_) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = 'Unable to load membership plans right now.';
      _hasLoadedOnce = true;
    } finally {
      if (tokenId == _requestToken && !_isDisposed) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  /// Backward-compatible helper delegating to [loadMembership].
  Future<void> loadSubscription(String _) => loadMembership();

  /// Starts the one-time server-validated 14-day Cadence Pro trial.
  Future<bool> startProTrial() async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      _errorMessage = 'Sign in to activate your 14-day Cadence Pro trial.';
      _safeNotify();
      return false;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final updated = await _repository.startTrial(
        accessToken: accessToken,
        billingCycle: _billingCycle,
      );
      if (_isDisposed) return false;
      _subscription = updated;
      _isAuthenticated = true;
      _lastEntitlementCheck = null;
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _handleMutationError(e);
      return false;
    } catch (_) {
      if (_isDisposed) return false;
      _errorMessage = 'Unable to activate trial right now.';
      _safeNotify();
      return false;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  /// Cancels an active or trialing subscription after explicit confirmation.
  Future<bool> cancelMembership({bool immediate = false}) async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      _errorMessage = 'Sign in to manage your subscription.';
      _safeNotify();
      return false;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final updated = await _repository.cancelSubscription(
        accessToken: accessToken,
        immediate: immediate,
      );
      if (_isDisposed) return false;
      _subscription = updated;
      _lastEntitlementCheck = null;
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _handleMutationError(e);
      return false;
    } catch (_) {
      if (_isDisposed) return false;
      _errorMessage = 'Unable to cancel membership right now.';
      _safeNotify();
      return false;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  /// Submits a PCI-safe paid plan checkout intent to the backend; surfaces
  /// truthful server errors (e.g., 503 when payment provider is not configured).
  Future<PaymentTransactionModel?> requestCheckout(
    String planId, {
    String paymentMethod = 'google_play',
    String billingCountry = 'US',
    String? billingPostalCode,
    String? idempotencyKey,
  }) async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      _errorMessage = 'Sign in to upgrade your membership plan.';
      _safeNotify();
      return null;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final tx = await _repository.createCheckoutIntent(
        accessToken: accessToken,
        planId: planId,
        billingCycle: _billingCycle,
        paymentMethod: paymentMethod,
        billingCountry: billingCountry,
        billingPostalCode: billingPostalCode,
        idempotencyKey: idempotencyKey,
      );
      if (_isDisposed) return null;
      _lastCheckoutTransaction = tx;
      _transactions = <PaymentTransactionModel>[
        tx,
        ..._transactions.where(
          (item) => item.transactionId != tx.transactionId,
        ),
      ];
      _safeNotify();
      return tx;
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      _handleMutationError(e);
      return null;
    } catch (_) {
      if (_isDisposed) return null;
      _errorMessage = 'Unable to start checkout right now.';
      _safeNotify();
      return null;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  /// Loads owner-scoped sanitized payment transaction records from MongoDB.
  Future<void> loadTransactions({int limit = 20}) async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      _transactions = const <PaymentTransactionModel>[];
      _safeNotify();
      return;
    }

    _isLoadingTransactions = true;
    _safeNotify();

    try {
      final items = await _repository.fetchTransactions(
        accessToken: accessToken,
        limit: limit,
      );
      if (_isDisposed) return;
      _transactions = items;
    } on NetworkException catch (e) {
      if (_isDisposed) return;
      if (e is UnauthorizedNetworkException || e.statusCode == 401) {
        _handleMutationError(e);
      }
    } catch (_) {
      // Keep non-fatal transaction list errors isolated from checkout flow.
    } finally {
      if (!_isDisposed) {
        _isLoadingTransactions = false;
        _safeNotify();
      }
    }
  }

  /// Calls the authoritative backend entitlement verification endpoint
  /// (`GET /api/v1/subscriptions/entitlements/check?feature=<feature>`).
  Future<EntitlementCheckModel?> verifyEntitlement(String feature) async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      _errorMessage = 'Sign in to verify premium entitlements.';
      _safeNotify();
      return null;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final check = await _repository.checkEntitlement(
        accessToken: accessToken,
        feature: feature,
      );
      if (_isDisposed) return null;
      _lastEntitlementCheck = check;
      _safeNotify();
      return check;
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      _handleMutationError(e);
      return null;
    } catch (_) {
      if (_isDisposed) return null;
      _errorMessage = 'Unable to verify entitlement right now.';
      _safeNotify();
      return null;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  void clearForSignOut() {
    _requestToken++;
    _subscription = null;
    _lastEntitlementCheck = null;
    _transactions = const <PaymentTransactionModel>[];
    _lastCheckoutTransaction = null;
    _isAuthenticated = false;
    _isSessionExpired = false;
    _isLoading = false;
    _isLoadingTransactions = false;
    _isMutating = false;
    _hasLoadedOnce = false;
    _errorMessage = null;
    _safeNotify();
  }

  void _handleMutationError(NetworkException e) {
    if (e is UnauthorizedNetworkException || e.statusCode == 401) {
      _isAuthenticated = false;
      _isSessionExpired = true;
      _subscription = null;
      _errorMessage =
          'Your session expired. Sign in again to manage your membership.';
    } else {
      _errorMessage = e.message;
    }
    _safeNotify();
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
