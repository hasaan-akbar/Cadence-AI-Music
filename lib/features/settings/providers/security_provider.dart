import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/security_models.dart';
import '../repositories/security_repository.dart';

/// Manages authenticated security overview, password rotation, active session
/// revocation, sanitized data export, and confirmed account deletion
/// (`SecuritySettingsScreen`, SRS FR-AUTH-06, FR-SEC-01, FR-SEC-02).
class SecurityProvider extends ChangeNotifier {
  SecurityProvider({SecurityRepository? repository, this.readAccessToken})
    : _repository = repository ?? SecurityRepository();

  final SecurityRepository _repository;
  final Future<String?> Function()? readAccessToken;

  SecurityOverviewModel? _overview;
  bool _isLoading = false;
  bool _isMutating = false;
  bool _isExporting = false;
  bool _hasLoadedOnce = false;
  bool _isUnauthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  String? _lastExportJson;
  bool _isDisposed = false;
  int _requestToken = 0;

  SecurityOverviewModel? get overview => _overview;
  bool get isLoading => _isLoading;
  bool get isMutating => _isMutating;
  bool get isExporting => _isExporting;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isUnauthenticated => _isUnauthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;
  String? get lastExportJson => _lastExportJson;

  Future<String?> _getToken() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  Future<void> loadOverview({bool silent = false}) async {
    final tokenId = ++_requestToken;
    final accessToken = await _getToken();
    if (tokenId != _requestToken || _isDisposed) return;

    if (accessToken == null || accessToken.trim().isEmpty) {
      _overview = null;
      _isLoading = false;
      _hasLoadedOnce = true;
      _isUnauthenticated = true;
      _isSessionExpired = false;
      _errorMessage = null;
      _safeNotify();
      return;
    }

    if (!silent) {
      _isLoading = true;
    }
    _isUnauthenticated = false;
    _isSessionExpired = false;
    _errorMessage = null;
    _safeNotify();

    try {
      final fetched = await _repository.getSecurityOverview(
        accessToken: accessToken,
      );
      if (tokenId != _requestToken || _isDisposed) return;
      _overview = fetched;
      _hasLoadedOnce = true;
    } on NetworkException catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      _handleNetworkError(e);
      _hasLoadedOnce = true;
    } catch (_) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = 'Unable to load security details right now.';
      _hasLoadedOnce = true;
    } finally {
      if (tokenId == _requestToken && !_isDisposed) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final accessToken = await _getToken();
    if (_isDisposed) return 'Operation cancelled.';
    if (accessToken == null || accessToken.trim().isEmpty) {
      return 'Sign in to change your password.';
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      await _repository.changePassword(
        accessToken: accessToken,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      await loadOverview(silent: true);
      return null;
    } on NetworkException catch (e) {
      if (_isDisposed) return e.message;
      // Note: wrong current password returns 401 with invalid_current_password;
      // do not expire session on password typo!
      if (e.code != 'invalid_current_password' &&
          (e is UnauthorizedNetworkException || e.statusCode == 401) &&
          !e.message.toLowerCase().contains('current password')) {
        _handleNetworkError(e);
      } else {
        _errorMessage = e.message;
      }
      _safeNotify();
      return e.message;
    } catch (_) {
      const msg = 'Unable to update password right now.';
      _errorMessage = msg;
      _safeNotify();
      return msg;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  Future<bool> revokeSession(String sessionId) async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      return false;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      await _repository.revokeSession(
        accessToken: accessToken,
        sessionId: sessionId,
      );
      await loadOverview(silent: true);
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _handleNetworkError(e);
      _safeNotify();
      return false;
    } catch (_) {
      _errorMessage = 'Could not revoke session.';
      _safeNotify();
      return false;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  Future<int?> revokeOtherSessions() async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      return null;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final count = await _repository.revokeOtherSessions(
        accessToken: accessToken,
      );
      await loadOverview(silent: true);
      return count;
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      _handleNetworkError(e);
      _safeNotify();
      return null;
    } catch (_) {
      _errorMessage = 'Could not revoke other sessions.';
      _safeNotify();
      return null;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  Future<String?> exportAccountData() async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      return null;
    }

    _isExporting = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final data = await _repository.exportAccountData(
        accessToken: accessToken,
      );
      final pretty = const JsonEncoder.withIndent('  ').convert(data);
      _lastExportJson = pretty;
      _safeNotify();
      return pretty;
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      _handleNetworkError(e);
      _safeNotify();
      return null;
    } catch (_) {
      _errorMessage = 'Unable to export account data right now.';
      _safeNotify();
      return null;
    } finally {
      if (!_isDisposed) {
        _isExporting = false;
        _safeNotify();
      }
    }
  }

  Future<String?> deleteAccount({
    required String currentPassword,
    required String confirmation,
  }) async {
    final accessToken = await _getToken();
    if (_isDisposed) return 'Operation cancelled.';
    if (accessToken == null || accessToken.trim().isEmpty) {
      return 'Sign in to delete your account.';
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      await _repository.deleteAccount(
        accessToken: accessToken,
        currentPassword: currentPassword,
        confirmation: confirmation,
      );
      clearForSignOut();
      return null;
    } on NetworkException catch (e) {
      if (_isDisposed) return e.message;
      _errorMessage = e.message;
      _safeNotify();
      return e.message;
    } catch (_) {
      const msg = 'Unable to delete account right now.';
      _errorMessage = msg;
      _safeNotify();
      return msg;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  void clearForSignOut() {
    _requestToken++;
    _overview = null;
    _isLoading = false;
    _isMutating = false;
    _isExporting = false;
    _hasLoadedOnce = false;
    _isUnauthenticated = true;
    _isSessionExpired = false;
    _errorMessage = null;
    _lastExportJson = null;
    _safeNotify();
  }

  void _handleNetworkError(NetworkException e) {
    if (e is UnauthorizedNetworkException || e.statusCode == 401) {
      _overview = null;
      _isUnauthenticated = true;
      _isSessionExpired = true;
      _errorMessage =
          'Your session has expired. Please sign in again to manage security.';
    } else {
      _errorMessage = e.message;
    }
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
