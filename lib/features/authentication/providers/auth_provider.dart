import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../models/user_model.dart';
import '../repositories/auth_repository.dart';

/// Manages authentication state for the presentation layer.
class AuthProvider extends ChangeNotifier {
  AuthProvider({AuthRepository? repository})
    : _repository = repository ?? AuthRepository() {
    _listenToAuthState();
  }

  final AuthRepository _repository;
  StreamSubscription<UserModel?>? _authSubscription;

  UserModel? _user;
  bool _isLoading = false;
  bool _isInitialized = false;
  Failure? _failure;

  UserModel? get user => _user;
  bool get isLoading => _isLoading;
  Failure? get failure => _failure;
  bool get isAuthenticated => _user != null;

  /// True when an authenticated first-time user has not completed onboarding.
  bool get requiresOnboarding => _user != null && !_user!.onboardingCompleted;

  /// True once the first auth state (signed in or out) has been received.
  bool get isInitialized => _isInitialized;

  Future<String?> getAccessToken() => _repository.getAccessToken();

  /// Marks onboarding complete on the in-memory authenticated user session.
  void markOnboardingCompleted() {
    final current = _user;
    if (current == null || current.onboardingCompleted) return;
    _user = current.copyWith(onboardingCompleted: true);
    notifyListeners();
  }

  /// Synchronizes updated display name and avatar URL onto the in-memory
  /// authenticated session after a successful `PATCH /api/v1/users/me`.
  void syncProfileSummary({
    String? displayName,
    String? avatarUrl,
    bool clearAvatarUrl = false,
  }) {
    final current = _user;
    if (current == null) return;
    final nextAvatar = clearAvatarUrl ? null : (avatarUrl ?? current.avatarUrl);
    _user = UserModel(
      id: current.id,
      email: current.email,
      displayName: displayName ?? current.displayName,
      avatarUrl: nextAvatar,
      role: current.role,
      isEmailVerified: current.isEmailVerified,
      onboardingCompleted: current.onboardingCompleted,
      createdAt: current.createdAt,
    );
    notifyListeners();
  }

  void _listenToAuthState() {
    try {
      _authSubscription = _repository.authStateChanges.listen(
        _onAuthStateChanged,
        onError: (Object error) {
          _failure = ErrorHandler.handle(error);
          _isInitialized = true;
          notifyListeners();
        },
      );
    } catch (e) {
      // Auth backend unavailable: treat as signed out so the app can still start.
      _failure = ErrorHandler.handle(e);
      _isInitialized = true;
    }
  }

  void _onAuthStateChanged(UserModel? user) {
    _user = user;
    _isInitialized = true;
    notifyListeners();
  }

  /// Returns true on success; on failure [failure] holds a user-safe message.
  Future<bool> signIn(String email, String password, {bool rememberMe = true}) {
    return _guard(() async {
      _user = await _repository.signIn(
        email: email.trim(),
        password: password,
        rememberMe: rememberMe,
      );
      _isInitialized = true;
    });
  }

  Future<bool> register({
    required String displayName,
    required String email,
    required String password,
    List<String> favoriteGenres = const <String>[],
  }) {
    return _guard(() async {
      _user = await _repository.register(
        email: email.trim(),
        password: password,
        displayName: displayName.trim(),
        favoriteGenres: favoriteGenres,
      );
      _isInitialized = true;
    });
  }

  Future<bool> sendPasswordReset(String email) {
    return _guard(() => _repository.sendPasswordReset(email.trim()));
  }

  Future<bool> resetPassword({
    required String token,
    required String newPassword,
  }) {
    return _guard(() async {
      await _repository.resetPassword(
        token: token.trim(),
        newPassword: newPassword,
      );
      _user = null;
    });
  }

  Future<void> signOut() async {
    await _repository.signOut();
    _user = null;
    notifyListeners();
  }

  Future<bool> _guard(Future<void> Function() action) async {
    _failure = null;
    _setLoading(true);
    try {
      await action();
      return true;
    } catch (e) {
      _failure = ErrorHandler.handle(e);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
