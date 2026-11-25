import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../models/home_section_model.dart';
import '../repositories/home_repository.dart';

/// State provider for the Home screen feed.
class HomeProvider extends ChangeNotifier {
  HomeProvider({HomeRepository? repository})
    : _repository = repository ?? HomeRepository();

  final HomeRepository _repository;

  List<HomeSectionModel> _sections = const <HomeSectionModel>[];
  bool _isLoading = false;
  Failure? _failure;

  List<HomeSectionModel> get sections => _sections;
  bool get isLoading => _isLoading;
  Failure? get failure => _failure;

  Future<void> loadSections() async {
    _isLoading = true;
    notifyListeners();
    try {
      _failure = null;
      _sections = await _repository.getHomeSections();
    } catch (e) {
      _failure = ErrorHandler.handle(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
