import 'package:flutter/foundation.dart';

import '../models/listening_insights_model.dart';
import '../repositories/insights_repository.dart';

/// Manages state for the Listening Insights feature.
class InsightsProvider extends ChangeNotifier {
  InsightsProvider({InsightsRepository? repository})
    : _repository = repository ?? InsightsRepository();

  final InsightsRepository _repository;

  ListeningInsightsModel? _insights;
  bool _isLoading = false;

  ListeningInsightsModel? get insights => _insights;
  bool get isLoading => _isLoading;

  Future<void> loadInsights(String userId) async {
    _isLoading = true;
    notifyListeners();
    try {
      _insights = await _repository.getInsights(userId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
