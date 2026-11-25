import 'package:flutter/foundation.dart';

import '../models/profile_model.dart';
import '../repositories/profile_repository.dart';

/// Manages user profile state.
class ProfileProvider extends ChangeNotifier {
  ProfileProvider({ProfileRepository? repository})
    : _repository = repository ?? ProfileRepository();

  final ProfileRepository _repository;

  ProfileModel? _profile;
  bool _isLoading = false;

  ProfileModel? get profile => _profile;
  bool get isLoading => _isLoading;

  Future<void> loadProfile(String userId) async {
    _isLoading = true;
    notifyListeners();
    try {
      _profile = await _repository.getProfile(userId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
