import 'package:flutter/foundation.dart';

import '../models/recommendation_model.dart';
import '../repositories/discovery_repository.dart';

/// Manages state for the Discovery Radar and Sound Archetypes screens.
class DiscoveryProvider extends ChangeNotifier {
  DiscoveryProvider({DiscoveryRepository? repository})
    : _repository = repository ?? DiscoveryRepository();

  final DiscoveryRepository _repository;

  List<RecommendationModel> _recommendations = const <RecommendationModel>[];
  bool _isLoading = false;

  List<RecommendationModel> get recommendations => _recommendations;
  bool get isLoading => _isLoading;

  Future<void> loadRecommendations() async {
    _isLoading = true;
    notifyListeners();
    try {
      _recommendations = await _repository.getRecommendations();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
