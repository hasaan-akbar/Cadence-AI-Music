import 'dart:async';

import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../models/user_model.dart';
import '../services/auth_api_service.dart';
import '../services/auth_session_api_service.dart';

/// Callback to persist session tokens securely after authentication.
typedef SaveTokensCallback = Future<void> Function({
  required String accessToken,
  required String refreshToken,
  required bool rememberMe,
});

/// Repository coordinating backend-managed authentication and JWT sessions.
class AuthRepository {
  AuthRepository({
    AuthApiService? authApiService,
    AuthSessionApiService? sessionApiService,
    this.saveTokens,
    this.readAccessToken,
    this.clearAccessToken,
  }) : _authApiService = authApiService ?? AuthApiService(),
       _sessionApiService = sessionApiService ?? AuthSessionApiService();

  final AuthApiService _authApiService;
  final AuthSessionApiService _sessionApiService;
  final SaveTokensCallback? saveTokens;
  final Future<String?> Function()? readAccessToken;
  final Future<void> Function()? clearAccessToken;

  UserModel? _currentUser;
  String? _inMemoryAccessToken;
  String? _inMemoryRefreshToken;

  UserModel? get currentUser => _currentUser;

  /// Returns the active bearer access token (in-memory or from storage).
  Future<String?> getAccessToken() async {
    final mem = _inMemoryAccessToken?.trim();
    if (mem != null && mem.isNotEmpty) return mem;
    final stored = (await readAccessToken?.call())?.trim();
    if (stored == null || stored.isEmpty) return null;
    _inMemoryAccessToken = stored;
    return stored;
  }

  /// Returns the current refresh token held in memory (if signed in).
  String? get refreshToken => _inMemoryRefreshToken;

  /// Emits the restored signed-in user (or `null`) on startup.
  ///
  /// When no local session token exists, resolves immediately to `null`
  /// without making unnecessary network or database requests.
  Stream<UserModel?> get authStateChanges async* {
    yield await restoreSession();
  }

  /// Validates any locally stored session token against the Dart backend.
  Future<UserModel?> restoreSession() async {
    final token = await getAccessToken();
    if (token == null || token.isEmpty) {
      _currentUser = null;
      return null;
    }

    try {
      final user = await _sessionApiService.fetchCurrentSession(token);
      _currentUser = user;
      return user;
    } on UnauthorizedNetworkException {
      // Session expired or revoked on the backend; clear stale local token.
      await _clearLocalSession();
      return null;
    } catch (e) {
      AppLogger.warning('Unable to verify stored session during startup: $e');
      _currentUser = null;
      return null;
    }
  }

  /// Authenticates with email and password through `POST /api/v1/auth/login`.
  Future<UserModel?> signIn({
    required String email,
    required String password,
    bool rememberMe = true,
  }) async {
    final result = await _authApiService.login(
      email: email,
      password: password,
      rememberMe: rememberMe,
    );
    _inMemoryAccessToken = result.accessToken;
    _inMemoryRefreshToken = result.refreshToken;
    _currentUser = result.user;

    await saveTokens?.call(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
      rememberMe: rememberMe,
    );
    return result.user;
  }

  /// Creates a new listener account through `POST /api/v1/auth/register` and
  /// stores the issued session tokens.
  Future<UserModel?> register({
    required String email,
    required String password,
    required String displayName,
    List<String> favoriteGenres = const <String>[],
  }) async {
    final result = await _authApiService.register(
      displayName: displayName,
      email: email,
      password: password,
      favoriteGenres: favoriteGenres,
      acceptedTerms: true,
    );
    _inMemoryAccessToken = result.accessToken;
    _inMemoryRefreshToken = result.refreshToken;
    _currentUser = result.user;

    await saveTokens?.call(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
      rememberMe: true,
    );
    return result.user;
  }

  /// Submits an email verification token to `POST /api/v1/auth/verify-email`.
  Future<void> verifyEmail(String token) {
    return _authApiService.verifyEmail(token);
  }

  /// Requests a password recovery email via `POST /api/v1/auth/forgot-password`.
  Future<void> sendPasswordReset(String email) {
    return _authApiService.requestPasswordReset(email);
  }

  /// Updates the user's password via `POST /api/v1/auth/reset-password` and
  /// clears any stale local session tokens.
  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    await _authApiService.resetPassword(token: token, newPassword: newPassword);
    await _clearLocalSession();
  }

  /// Revokes the active backend session (best-effort) and clears local tokens.
  Future<void> signOut() async {
    final token = await getAccessToken();
    if (token != null && token.isNotEmpty) {
      try {
        await _authApiService.logout(token);
      } catch (e) {
        AppLogger.warning('Backend logout request failed: $e');
      }
    }
    await _clearLocalSession();
  }

  Future<void> _clearLocalSession() async {
    _inMemoryAccessToken = null;
    _inMemoryRefreshToken = null;
    _currentUser = null;
    await clearAccessToken?.call();
  }
}
