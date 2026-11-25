import '../models/subscription_model.dart';
import '../services/subscription_service.dart';

/// Repository managing subscription plans and user membership state.
class SubscriptionRepository {
  SubscriptionRepository({SubscriptionService? service})
    : _service = service ?? SubscriptionService();

  final SubscriptionService _service;

  Future<SubscriptionModel?> getUserSubscription(String userId) async {
    final data = await _service.fetchSubscription(userId);
    if (data == null) return null;
    return SubscriptionModel.fromMap(data);
  }
}
