import 'package:flutter/foundation.dart';

import '../models/subscription_model.dart';
import '../repositories/subscription_repository.dart';

/// State provider for membership status and plan selection.
class SubscriptionProvider extends ChangeNotifier {
  SubscriptionProvider({SubscriptionRepository? repository})
    : _repository = repository ?? SubscriptionRepository();

  final SubscriptionRepository _repository;

  SubscriptionModel? _subscription;
  bool _isLoading = false;

  SubscriptionModel? get subscription => _subscription;
  bool get isLoading => _isLoading;

  Future<void> loadSubscription(String userId) async {
    _isLoading = true;
    notifyListeners();
    try {
      _subscription = await _repository.getUserSubscription(userId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
