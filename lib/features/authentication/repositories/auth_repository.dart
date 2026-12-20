import 'dart:async';
import 'dart:convert';

import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../models/auth_session_result.dart';
import '../models/user_model.dart';
import '../services/auth_api_service.dart';
import '../services/auth_session_api_service.dart';
import '../services/secure_auth_storage_service.dart';

/// Callback to persist session tokens securely after authentication.
typedef SaveTokensCallback = Future<void> Function({
  required String accessToken,
  required String refreshToken,
  required bool rememberMe,
});

/// Repository coordinating backend-managed authentication, JWT session
/// validation, refresh-token rotation, and encrypted on-device persistence.
class AuthRepository {
  AuthRepository({
    AuthApiService? authApiService,
    AuthSessionApiService? sessionApiService,
    SecureAuthStorageService? secureStorage,
    this.saveTokens,
    this.readAccessToken,
    this.clearAccessToken,
  }) : _authApiService = authApiService ?? AuthApiService(),
       _sessionApiService = sessionApiService ?? AuthSessionApiService(),
       _secureStorage =
           secureStorage ??
           ((saveTokens == null &&
                   readAccessToken == null &&
                   clearAccessToken == null)
               ? SecureAuthStorageService()
               : null);

  final AuthApiService _authApiService;
  final AuthSessionApiService _sessionApiService;
  final SecureAuthStorageService? _secureStorage;
  final SaveTokensCallback? saveTokens;
  final Future<String?> Function()? readAccessToken;
  final Future<void> Function()? clearAccessToken;

  UserModel? _currentUser;
  String? _inMemoryAccessToken;
  String? _inMemoryRefreshToken;
  String _inMemorySessionId = '';
  DateTime? _sessionExpiresAt;
  bool _persistSession = true;
  AuthLifecycleState _lifecycleState = AuthLifecycleState.newUser;
  bool _pendingOnlineRevalidation = false;
  Future<UserModel?>? _inFlightRefresh;

  UserModel? get currentUser => _currentUser;
  AuthLifecycleState get lifecycleState => _lifecycleState;
  bool get isSessionPendingRevalidation => _pendingOnlineRevalidation;

  /// Returns the active bearer access token (in-memory or from encrypted storage).
  ///
  /// When the stored token is a JWT whose `exp` claim has expired (or is within
  /// 30 seconds of expiry) and a refresh token is available, transparently
  /// performs a single-flight token refresh via `POST /api/v1/auth/refresh`.
  Future<String?> getAccessToken() => _readAccessToken(autoRefresh: true);

  Future<String?> _readAccessToken({required bool autoRefresh}) async {
    String? candidate = _inMemoryAccessToken?.trim();
    if (candidate == null || candidate.isEmpty) {
      final storage = _secureStorage;
      if (storage != null) {
        final persisted = await storage.readSession();
        if (persisted != null && persisted.accessToken.isNotEmpty) {
          _inMemoryAccessToken = persisted.accessToken;
          _inMemoryRefreshToken = persisted.refreshToken;
          _inMemorySessionId = persisted.sessionId;
          _sessionExpiresAt = persisted.expiresAt;
          candidate = persisted.accessToken;
        }
      }
    }

    if (candidate == null || candidate.isEmpty) {
      final stored = (await readAccessToken?.call())?.trim();
      if (stored == null || stored.isEmpty) return null;
      _inMemoryAccessToken = stored;
      candidate = stored;
    }

    final hasRefresh =
        _inMemoryRefreshToken != null && _inMemoryRefreshToken!.isNotEmpty;
    if (autoRefresh && hasRefresh && isJwtExpiredOrExpiringSoon(candidate)) {
      final refreshedUser = await _refreshAndPersistSession();
      if (refreshedUser != null &&
          _inMemoryAccessToken != null &&
          _inMemoryAccessToken!.isNotEmpty) {
        return _inMemoryAccessToken;
      }
      return _inMemoryAccessToken;
    }

    return candidate;
  }

  /// Inspects a standard 3-segment JWT's `exp` claim without external packages.
  /// Returns `false` for opaque/non-JWT strings or tokens without an `exp` claim.
  static bool isJwtExpiredOrExpiringSoon(
    String token, {
    Duration skew = const Duration(seconds: 30),
    DateTime? now,
  }) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is! Map) return false;
      final rawExp = payload['exp'];
      if (rawExp is! num) return false;
      final expTime = DateTime.fromMillisecondsSinceEpoch(
        rawExp.toInt() * 1000,
        isUtc: true,
      );
      final threshold = (now ?? DateTime.now().toUtc()).add(skew);
      return !expTime.isAfter(threshold);
    } catch (_) {
      return false;
    }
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

  /// Restores and validates any persisted session against the Dart backend.
  ///
  /// - If the access token has expired (`401`), automatically attempts a token
  ///   refresh via `POST /api/v1/auth/refresh` using the stored refresh token.
  /// - If validation and refresh fail with `401`/`403`, securely clears stale
  ///   credentials and marks the user as logged out so the app navigates to
  ///   Sign In.
  /// - If the backend is temporarily unreachable (offline/timeout), preserves
  ///   non-expired credentials and restores the cached user profile so offline
  ///   local music playback continues without falsely logging the user out,
  ///   flagging [isSessionPendingRevalidation] for background re-check.
  Future<UserModel?> restoreSession() async {
    final storage = _secureStorage;
    PersistedAuthSession? persisted;
    if (storage != null) {
      _lifecycleState = await storage.readLifecycleState();
      persisted = await storage.readSession();
      if (persisted != null) {
        _inMemoryAccessToken = persisted.accessToken.isNotEmpty
            ? persisted.accessToken
            : null;
        _inMemoryRefreshToken = persisted.refreshToken.isNotEmpty
            ? persisted.refreshToken
            : null;
        _inMemorySessionId = persisted.sessionId;
        _sessionExpiresAt = persisted.expiresAt;
      }
    }

    final token = await _readAccessToken(autoRefresh: false);
    final hasRefresh =
        _inMemoryRefreshToken != null && _inMemoryRefreshToken!.isNotEmpty;

    if ((token == null || token.isEmpty) && !hasRefresh) {
      _currentUser = null;
      _pendingOnlineRevalidation = false;
      return null;
    }

    if (token != null && token.isNotEmpty) {
      try {
        final user = await _sessionApiService.fetchCurrentSession(token);
        if (user == null) {
          await _clearLocalSession(markLoggedOut: true);
          return null;
        }
        _currentUser = user;
        _pendingOnlineRevalidation = false;
        _lifecycleState = AuthLifecycleState.authenticated;
        if (storage != null && persisted != null) {
          await storage.saveSession(persisted.copyWith(user: user));
        }
        return user;
      } on UnauthorizedNetworkException {
        if (hasRefresh) {
          return _refreshAndPersistSession(persistedFallback: persisted);
        }
        await _clearLocalSession(markLoggedOut: true);
        return null;
      } on NetworkException catch (e) {
        if (e.statusCode == 401 || e.statusCode == 403) {
          await _clearLocalSession(markLoggedOut: true);
          return null;
        }
        return _restoreOfflineFallbackIfValid(persisted, e);
      } catch (e) {
        return _restoreOfflineFallbackIfValid(persisted, e);
      }
    }

    return _refreshAndPersistSession(persistedFallback: persisted);
  }

  /// Re-validates a session that was restored from encrypted offline cache
  /// once the app returns to foreground or connectivity resumes.
  ///
  /// Returns `true` if the session remains valid (or still offline), or
  /// `false` if the backend rejected/revoked the session and credentials were
  /// securely cleared.
  Future<bool> revalidateSessionIfPending() async {
    if (!_pendingOnlineRevalidation) return true;
    final token = await _readAccessToken(autoRefresh: false);
    if (token == null || token.isEmpty) {
      await _clearLocalSession(markLoggedOut: true);
      return false;
    }
    try {
      final user = await _sessionApiService.fetchCurrentSession(token);
      if (user == null) {
        await _clearLocalSession(markLoggedOut: true);
        return false;
      }
      _currentUser = user;
      _pendingOnlineRevalidation = false;
      await updateCachedUser(user);
      return true;
    } on UnauthorizedNetworkException {
      if (_inMemoryRefreshToken != null && _inMemoryRefreshToken!.isNotEmpty) {
        final refreshed = await _refreshAndPersistSession();
        return refreshed != null;
      }
      await _clearLocalSession(markLoggedOut: true);
      return false;
    } on NetworkException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        await _clearLocalSession(markLoggedOut: true);
        return false;
      }
      return true; // Still offline; keep pending flag for next check.
    } catch (_) {
      return true;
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
    await _applyAuthenticatedResult(result, rememberMe: rememberMe);
    return result.user;
  }

  /// Creates a new listener account through `POST /api/v1/auth/register` and
  /// stores the issued session tokens securely.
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
    await _applyAuthenticatedResult(result, rememberMe: true);
    return result.user;
  }

  /// Persists updated user metadata (e.g. onboardingCompleted or profile edit)
  /// into the encrypted session cache so subsequent launches stay accurate.
  Future<void> updateCachedUser(UserModel user) async {
    _currentUser = user;
    if (_persistSession) {
      await _secureStorage?.updateCachedUser(user);
    }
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
    await _clearLocalSession(markLoggedOut: true);
  }

  /// Revokes the active backend session (best-effort) and securely wipes local
  /// credentials while recording explicit logout state.
  Future<void> signOut() async {
    final token = await _readAccessToken(autoRefresh: false);
    if (token != null && token.isNotEmpty) {
      try {
        await _authApiService.logout(token);
      } catch (e) {
        AppLogger.warning('Backend logout request failed: $e');
      }
    }
    await _clearLocalSession(markLoggedOut: true);
  }

  Future<UserModel?> _refreshAndPersistSession({
    PersistedAuthSession? persistedFallback,
  }) {
    final existing = _inFlightRefresh;
    if (existing != null) return existing;

    final future = _refreshAndPersistSessionInternal(
      persistedFallback: persistedFallback,
    );
    _inFlightRefresh = future;
    return future.whenComplete(() {
      if (identical(_inFlightRefresh, future)) {
        _inFlightRefresh = null;
      }
    });
  }

  Future<UserModel?> _refreshAndPersistSessionInternal({
    PersistedAuthSession? persistedFallback,
  }) async {
    final refresh = _inMemoryRefreshToken?.trim();
    if (refresh == null || refresh.isEmpty) {
      await _clearLocalSession(markLoggedOut: true);
      return null;
    }
    try {
      final result = await _authApiService.refreshSession(refresh);
      await _applyAuthenticatedResult(result, rememberMe: true);
      AppLogger.info(
        'Expired access token silently refreshed via backend.',
        tag: 'AuthRepository',
      );
      return result.user;
    } on UnauthorizedNetworkException {
      await _clearLocalSession(markLoggedOut: true);
      return null;
    } on NetworkException catch (e) {
      if (e.statusCode == 400 || e.statusCode == 401 || e.statusCode == 403) {
        await _clearLocalSession(markLoggedOut: true);
        return null;
      }
      return _restoreOfflineFallbackIfValid(persistedFallback, e);
    } catch (e) {
      return _restoreOfflineFallbackIfValid(persistedFallback, e);
    }
  }

  UserModel? _restoreOfflineFallbackIfValid(
    PersistedAuthSession? persisted,
    Object error,
  ) {
    AppLogger.warning(
      'Unable to verify stored session online during startup: $error',
      tag: 'AuthRepository',
    );
    if (persisted != null &&
        persisted.user != null &&
        !persisted.isExpiredAt(DateTime.now().toUtc())) {
      _currentUser = persisted.user;
      _pendingOnlineRevalidation = true;
      _lifecycleState = AuthLifecycleState.authenticated;
      return persisted.user;
    }
    _currentUser = null;
    _pendingOnlineRevalidation = false;
    return null;
  }

  Future<void> _applyAuthenticatedResult(
    AuthSessionResult result, {
    required bool rememberMe,
  }) async {
    _inMemoryAccessToken = result.accessToken;
    _inMemoryRefreshToken = result.refreshToken;
    _inMemorySessionId = result.sessionId;
    _sessionExpiresAt = result.expiresAt;
    _currentUser = result.user;
    _persistSession = rememberMe;
    _pendingOnlineRevalidation = false;
    _lifecycleState = AuthLifecycleState.authenticated;

    if (_secureStorage != null) {
      if (rememberMe) {
        await _secureStorage.saveSession(
          PersistedAuthSession(
            accessToken: result.accessToken,
            refreshToken: result.refreshToken,
            sessionId: result.sessionId,
            expiresAt: result.expiresAt,
            user: result.user,
          ),
        );
      } else {
        // User opted out of "Stay patched in": keep in memory only and wipe
        // any prior persisted credentials so next app launch asks to sign in.
        await _secureStorage.clearSession(markLoggedOut: true);
      }
    }

    await saveTokens?.call(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
      rememberMe: rememberMe,
    );
  }

  Future<void> _clearLocalSession({required bool markLoggedOut}) async {
    _inMemoryAccessToken = null;
    _inMemoryRefreshToken = null;
    _inMemorySessionId = '';
    _sessionExpiresAt = null;
    _currentUser = null;
    _pendingOnlineRevalidation = false;
    if (markLoggedOut) {
      _lifecycleState = AuthLifecycleState.loggedOut;
    }
    await _secureStorage?.clearSession(markLoggedOut: markLoggedOut);
    await clearAccessToken?.call();
  }

  /// Session identifier for diagnostics (never exposes raw JWTs).
  String get currentSessionId => _inMemorySessionId;

  /// Session expiration timestamp when known.
  DateTime? get sessionExpiresAt => _sessionExpiresAt;
}
