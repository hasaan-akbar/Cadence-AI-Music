import 'package:flutter/foundation.dart' show kDebugMode;

import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/utils/logger.dart';
import '../models/auth_session_result.dart';

/// REST client for email/password authentication endpoints on the Dart backend.
class AuthApiService {
  AuthApiService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Registers a new account via `POST /api/v1/auth/register` and returns the
  /// created user + JWT session tokens.
  Future<AuthSessionResult> register({
    required String displayName,
    required String email,
    required String password,
    List<String> favoriteGenres = const <String>[],
    bool acceptedTerms = true,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.authRegister,
      body: <String, dynamic>{
        'displayName': displayName.trim(),
        'email': email.trim(),
        'password': password,
        'favoriteGenres': favoriteGenres,
        'acceptedTerms': acceptedTerms,
      },
    );
    return AuthSessionResult.fromResponse(response);
  }

  /// Verifies an email verification token via `POST /api/v1/auth/verify-email`.
  Future<void> verifyEmail(String token) async {
    await _apiClient.post(
      ApiEndpoints.authVerifyEmail,
      body: <String, dynamic>{'token': token.trim()},
    );
  }

  /// Authenticates via `POST /api/v1/auth/login` and returns user + JWT tokens.
  Future<AuthSessionResult> login({
    required String email,
    required String password,
    bool rememberMe = true,
  }) async {
    if (kDebugMode) {
      final resolvedUri = _apiClient.buildUri(ApiEndpoints.authLogin);
      AppLogger.info('[LOGIN] Auth service invoked', tag: 'LoginFlow');
      AppLogger.info(
        '[LOGIN] API base URL resolved: ${_apiClient.baseUrl}',
        tag: 'LoginFlow',
      );
      AppLogger.info(
        '[LOGIN] Sending authentication request -> POST $resolvedUri',
        tag: 'LoginFlow',
      );
    }
    final response = await _apiClient.post(
      ApiEndpoints.authLogin,
      body: <String, dynamic>{
        'email': email.trim(),
        'password': password,
        'rememberMe': rememberMe,
      },
    );
    if (kDebugMode) {
      AppLogger.info(
        '[LOGIN] Response received (success=${response['success']})',
        tag: 'LoginFlow',
      );
    }
    return AuthSessionResult.fromResponse(response);
  }

  /// Exchanges a valid opaque refresh token via `POST /api/v1/auth/refresh`
  /// for a rotated refresh token, fresh access JWT, and current user summary.
  Future<AuthSessionResult> refreshSession(String refreshToken) async {
    final response = await _apiClient.post(
      ApiEndpoints.authRefresh,
      body: <String, dynamic>{'refreshToken': refreshToken.trim()},
    );
    return AuthSessionResult.fromResponse(response);
  }

  /// Revokes the active backend session via `POST /api/v1/auth/logout`.
  Future<void> logout(String accessToken) async {
    await _apiClient.post(
      ApiEndpoints.authLogout,
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Requests a time-limited password recovery email via
  /// `POST /api/v1/auth/forgot-password`.
  Future<void> requestPasswordReset(String email) async {
    await _apiClient.post(
      ApiEndpoints.authForgotPassword,
      body: <String, dynamic>{'email': email.trim()},
    );
  }

  /// Completes a password reset using a valid recovery token via
  /// `POST /api/v1/auth/reset-password`.
  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    await _apiClient.post(
      ApiEndpoints.authResetPassword,
      body: <String, dynamic>{
        'token': token.trim(),
        'newPassword': newPassword,
      },
    );
  }
}
