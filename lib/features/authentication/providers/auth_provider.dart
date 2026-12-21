import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../../../core/utils/logger.dart';
import '../models/user_model.dart';
import '../repositories/auth_repository.dart';
import '../services/secure_auth_storage_service.dart';

/// Manages authentication state, startup session restoration, background
/// session revalidation, and app-wide sign-out cleanup for the presentation
/// layer.
class AuthProvider extends ChangeNotifier {
  AuthProvider({AuthRepository? repository})
    : _repository = repository ?? AuthRepository() {
    _listenToAuthState();
  }

  final AuthRepository _repository;
  StreamSubscription<UserModel?>? _authSubscription;
  final List<FutureOr<void> Function()> _signOutListeners =
      <FutureOr<void> Function()>[];

  UserModel? _user;
  bool _isLoading = false;
  bool _isInitialized = false;
  bool _disposed = false;
  Failure? _failure;

  UserModel? get user => _user;
  bool get isLoading => _isLoading;
  Failure? get failure => _failure;
  bool get isAuthenticated => _user != null;

  /// True when an authenticated first-time user has not completed onboarding.
  bool get requiresOnboarding => _user != null && !_user!.onboardingCompleted;

  /// True once the first auth state (signed in or out) has been received.
  bool get isInitialized => _isInitialized;

  /// Device lifecycle state distinguishing fresh installs from explicitly
  /// logged-out returning users.
  AuthLifecycleState get lifecycleState => _repository.lifecycleState;

  /// True when the user previously had an account on this device and
  /// explicitly signed out (or their persisted session expired/was revoked).
  bool get isReturningLoggedOutUser =>
      !isAuthenticated && lifecycleState == AuthLifecycleState.loggedOut;

  /// True when the session was restored from encrypted offline cache and
  /// awaits online revalidation once the backend is reachable again.
  bool get isSessionPendingRevalidation =>
      _repository.isSessionPendingRevalidation;

  Future<String?> getAccessToken() => _repository.getAccessToken();

  /// Registers a cleanup callback executed automatically whenever [signOut]
  /// runs (clearing user-scoped providers across the entire app).
  void addSignOutListener(FutureOr<void> Function() listener) {
    if (!_signOutListeners.contains(listener)) {
      _signOutListeners.add(listener);
    }
  }

  void removeSignOutListener(FutureOr<void> Function() listener) {
    _signOutListeners.remove(listener);
  }

  /// Marks onboarding complete on the in-memory and persisted user session.
  void markOnboardingCompleted() {
    final current = _user;
    if (current == null || current.onboardingCompleted) return;
    _user = current.copyWith(onboardingCompleted: true);
    unawaited(_repository.updateCachedUser(_user!));
    notifyListeners();
  }

  /// Synchronizes updated display name and avatar URL onto the in-memory and
  /// persisted session after a successful `PATCH /api/v1/users/me`.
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
    unawaited(_repository.updateCachedUser(_user!));
    notifyListeners();
  }

  /// Re-validates an offline-restored session when returning to foreground.
  /// Returns `false` if the backend revoked/expired the session so the shell
  /// can redirect to Login.
  Future<bool> revalidateSessionIfNeeded() async {
    if (!isAuthenticated || !_repository.isSessionPendingRevalidation) {
      return isAuthenticated;
    }
    final stillValid = await _repository.revalidateSessionIfPending();
    if (!stillValid) {
      _user = null;
      await _notifySignOutListeners();
      notifyListeners();
      return false;
    }
    final refreshedUser = _repository.currentUser;
    if (refreshedUser != null) {
      _user = refreshedUser;
      notifyListeners();
    }
    return true;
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
    if (kDebugMode) {
      AppLogger.info(
        '[LOGIN] Authentication provider invoked (rememberMe=$rememberMe)',
        tag: 'LoginFlow',
      );
    }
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
      await _notifySignOutListeners();
    });
  }

  /// Invalidates the backend session, securely clears persisted credentials,
  /// resets all registered user-scoped providers, and notifies listeners.
  Future<void> signOut() async {
    await _repository.signOut();
    _user = null;
    _failure = null;
    await _notifySignOutListeners();
    notifyListeners();
  }

  Future<void> _notifySignOutListeners() async {
    for (final listener in List<FutureOr<void> Function()>.of(_signOutListeners)) {
      try {
        await listener();
      } catch (_) {
        // Cleanup of one feature provider must never block sign-out.
      }
    }
  }

  Future<bool> _guard(Future<void> Function() action) async {
    if (_isLoading) return false;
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
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _authSubscription?.cancel();
    _signOutListeners.clear();
    super.dispose();
  }
}
