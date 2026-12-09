/// Service contract for user subscription status persistence.
///
/// Pending integration with the custom Dart backend and MongoDB.
class SubscriptionService {
  const SubscriptionService();

  Future<Map<String, dynamic>?> fetchSubscription(String userId) async {
    throw UnimplementedError(
      'SubscriptionService.fetchSubscription requires Dart backend and MongoDB '
      'integration.',
    );
  }
}
