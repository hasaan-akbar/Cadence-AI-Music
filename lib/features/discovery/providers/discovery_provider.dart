import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../models/recommendation_model.dart';
import '../repositories/discovery_repository.dart';

/// Manages state for personalized discovery recommendations and category
/// filtering on `RecommendationsScreen` and discovery surfaces.
class DiscoveryProvider extends ChangeNotifier {
  DiscoveryProvider({DiscoveryRepository? repository, this.readAccessToken})
    : _repository = repository ?? DiscoveryRepository();

  final DiscoveryRepository _repository;
  final Future<String?> Function()? readAccessToken;

  List<RecommendationModel> _recommendations = const <RecommendationModel>[];
  List<String> _categories = DiscoveryRecommendationsPayload.defaultCategories;
  List<String> _favoriteGenres = const <String>[];
  String _selectedCategory = 'All';
  bool _isLoading = false;
  bool _hasLoadedOnce = false;
  Failure? _failure;

  List<RecommendationModel> get recommendations => _recommendations;
  List<String> get categories => _categories;
  List<String> get favoriteGenres => _favoriteGenres;
  String get selectedCategory => _selectedCategory;
  bool get isLoading => _isLoading;
  bool get hasLoadedOnce => _hasLoadedOnce;
  Failure? get failure => _failure;

  Future<void> loadRecommendations({String? category}) async {
    final target = category ?? _selectedCategory;
    _selectedCategory = target;
    _isLoading = true;
    notifyListeners();

    try {
      _failure = null;
      final token = await readAccessToken?.call();
      final payload = await _repository.getDiscoveryPayload(
        category: target,
        accessToken: token,
      );
      _recommendations = payload.recommendations;
      _categories = payload.categories;
      _favoriteGenres = payload.favoriteGenres;
      _hasLoadedOnce = true;
    } catch (e) {
      _failure = ErrorHandler.handle(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> selectCategory(String category) async {
    if (category == _selectedCategory && _hasLoadedOnce) return;
    await loadRecommendations(category: category);
  }
}
