import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// REST API client service for Cadence AI subscription plans, MongoDB
/// entitlement state, trial activation, cancellation, and backend premium
/// authorization checks (SRS FR-SUB-01, FR-SUB-02, BR-016).
class SubscriptionService {
  SubscriptionService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Map<String, String>? _optionalAuthHeaders(String? accessToken) {
    if (accessToken == null || accessToken.trim().isEmpty) return null;
    return <String, String>{'Authorization': 'Bearer ${accessToken.trim()}'};
  }

  Map<String, String> _requiredAuthHeaders(String accessToken) =>
      <String, String>{'Authorization': 'Bearer ${accessToken.trim()}'};

  /// Fetches public plans catalog, comparison matrix, billing status, and
  /// caller's entitlement if [accessToken] is provided.
  Future<Map<String, dynamic>> fetchPlansCatalog({String? accessToken}) async {
    final response = await _apiClient.get(
      ApiEndpoints.subscriptionPlans,
      headers: _optionalAuthHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Fetches the authenticated user's verified MongoDB entitlement record.
  Future<Map<String, dynamic>> fetchCurrentSubscription({
    required String accessToken,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.subscriptionMe,
      headers: _requiredAuthHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Backward-compatible wrapper accepting a token or returning null when empty.
  Future<Map<String, dynamic>?> fetchSubscription(String accessToken) async {
    if (accessToken.trim().isEmpty) return null;
    return fetchCurrentSubscription(accessToken: accessToken);
  }

  /// Queries backend authorization for a specific premium feature key.
  Future<Map<String, dynamic>> checkEntitlement({
    required String accessToken,
    required String feature,
  }) async {
    final encoded = Uri.encodeQueryComponent(feature);
    final response = await _apiClient.get(
      '${ApiEndpoints.subscriptionEntitlementCheck}?feature=$encoded',
      headers: _requiredAuthHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Activates the one-time server-validated 14-day Cadence Pro trial.
  Future<Map<String, dynamic>> startTrial({
    required String accessToken,
    required String billingCycle,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.subscriptionTrial,
      headers: _requiredAuthHeaders(accessToken),
      body: <String, dynamic>{'billingCycle': billingCycle},
    );
    return _unwrapData(response);
  }

  /// Cancels an active or trialing subscription after explicit confirmation.
  Future<Map<String, dynamic>> cancelSubscription({
    required String accessToken,
    bool immediate = false,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.subscriptionCancel,
      headers: _requiredAuthHeaders(accessToken),
      body: <String, dynamic>{'confirm': true, 'immediate': immediate},
    );
    return _unwrapData(response);
  }

  /// Requests a PCI-safe backend checkout intent for a paid tier.
  /// Never transmits raw card numbers, CVVs, or expiry dates.
  Future<Map<String, dynamic>> createCheckoutIntent({
    required String accessToken,
    required String planId,
    required String billingCycle,
    String paymentMethod = 'google_play',
    String billingCountry = 'US',
    String? billingPostalCode,
    String? idempotencyKey,
  }) async {
    final body = <String, dynamic>{
      'planId': planId,
      'billingCycle': billingCycle,
      'paymentMethod': paymentMethod,
      'billingCountry': billingCountry,
      if (billingPostalCode != null && billingPostalCode.trim().isNotEmpty)
        'billingPostalCode': billingPostalCode.trim(),
      if (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
        'idempotencyKey': idempotencyKey.trim(),
    };
    final response = await _apiClient.post(
      ApiEndpoints.subscriptionCheckout,
      headers: _requiredAuthHeaders(accessToken),
      body: body,
    );
    return _unwrapData(response);
  }

  /// Lists owner-scoped sanitized payment transaction records from MongoDB.
  Future<Map<String, dynamic>> fetchTransactions({
    required String accessToken,
    int limit = 20,
  }) async {
    final response = await _apiClient.get(
      '${ApiEndpoints.subscriptionTransactions}?limit=$limit',
      headers: _requiredAuthHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  static Map<String, dynamic> _unwrapData(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return response;
  }
}
