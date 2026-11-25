import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../models/user_model.dart';
import '../repositories/auth_repository.dart';

/// Manages authentication state for the presentation layer.
class AuthProvider extends ChangeNotifier {
  AuthProvider({AuthRepository? repository})
    : _repository = repository ?? AuthRepository();

  final AuthRepository _repository;

  UserModel? _user;
  bool _isLoading = false;
  Failure? _failure;

  UserModel? get user => _user;
  bool get isLoading => _isLoading;
  Failure? get failure => _failure;
  bool get isAuthenticated => _user != null;

  Future<void> signIn(String email, String password) async {
    _setLoading(true);
    try {
      _failure = null;
      _user = await _repository.signIn(email: email, password: password);
    } catch (e) {
      _failure = ErrorHandler.handle(e);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> signOut() async {
    await _repository.signOut();
    _user = null;
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}
