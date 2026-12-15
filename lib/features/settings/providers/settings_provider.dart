import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../../../shared/enums/music_language.dart';
import '../models/settings_model.dart';
import '../repositories/settings_repository.dart';

/// State provider for general application preferences (`SettingsScreen`,
/// SRS FR-SET-01, FR-SET-02), syncing authenticated preferences with MongoDB
/// via `GET` / `PATCH /api/v1/users/me/preferences`.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider({SettingsRepository? repository, this.readAccessToken})
    : _repository = repository ?? SettingsRepository();

  final SettingsRepository _repository;
  final Future<String?> Function()? readAccessToken;

  SettingsModel _settings = const SettingsModel();
  bool _isLoading = false;
  bool _isSyncing = false;
  bool _hasLoadedOnce = false;
  bool _isSyncedWithBackend = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  bool _isDisposed = false;
  int _requestToken = 0;

  SettingsModel get settings => _settings;
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isSyncedWithBackend => _isSyncedWithBackend;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;

  Future<String?> _getToken() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  /// Loads preferences from backend when authenticated, or local defaults for
  /// guest sessions.
  Future<void> load({bool silent = false}) async {
    final tokenId = ++_requestToken;
    final accessToken = await _getToken();
    if (tokenId != _requestToken || _isDisposed) return;

    if (!silent) {
      _isLoading = true;
    }
    _errorMessage = null;
    _isSessionExpired = false;
    _safeNotify();

    try {
      final loaded = await _repository.getSettings(accessToken: accessToken);
      if (tokenId != _requestToken || _isDisposed) return;
      _settings = loaded;
      _hasLoadedOnce = true;
      _isSyncedWithBackend =
          accessToken != null && accessToken.trim().isNotEmpty;
    } on NetworkException catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      if (e is UnauthorizedNetworkException || e.statusCode == 401) {
        _isSessionExpired = true;
        _isSyncedWithBackend = false;
        _errorMessage =
            'Your session expired. Sign in again to sync preferences.';
      } else {
        _errorMessage = e.message;
      }
      _hasLoadedOnce = true;
    } catch (_) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = 'Unable to sync preferences right now.';
      _hasLoadedOnce = true;
    } finally {
      if (tokenId == _requestToken && !_isDisposed) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  /// Updates the full [SettingsModel] optimistically and persists it to MongoDB
  /// when authenticated.
  Future<bool> update(
    SettingsModel newSettings, {
    Map<String, dynamic>? partialBackendPayload,
  }) async {
    final previous = _settings;
    _settings = newSettings;
    _isSyncing = true;
    _errorMessage = null;
    _isSessionExpired = false;
    _safeNotify();

    final accessToken = await _getToken();
    if (_isDisposed) return false;

    try {
      final saved = await _repository.saveSettings(
        newSettings,
        accessToken: accessToken,
        partialBackendPayload: partialBackendPayload,
      );
      if (_isDisposed) return false;
      _settings = saved;
      _isSyncedWithBackend =
          accessToken != null && accessToken.trim().isNotEmpty;
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _settings = previous;
      if (e is UnauthorizedNetworkException || e.statusCode == 401) {
        _isSessionExpired = true;
        _isSyncedWithBackend = false;
        _errorMessage =
            'Your session expired. Sign in again to save preference changes.';
      } else {
        _errorMessage = e.message;
      }
      _safeNotify();
      return false;
    } catch (_) {
      if (_isDisposed) return false;
      _settings = previous;
      _errorMessage = 'Could not save preference change. Please try again.';
      _safeNotify();
      return false;
    } finally {
      if (!_isDisposed) {
        _isSyncing = false;
        _safeNotify();
      }
    }
  }

  Future<bool> setDarkMode(bool enabled) {
    return update(
      _settings.copyWith(darkMode: enabled),
      partialBackendPayload: <String, dynamic>{'darkMode': enabled},
    );
  }

  Future<bool> setPreferredLanguage(MusicLanguage language) {
    return update(
      _settings.copyWith(preferredLanguage: language),
      partialBackendPayload: <String, dynamic>{
        'preferredLanguage': language.code,
      },
    );
  }

  Future<bool> setPushNotificationsEnabled(bool enabled) {
    return update(
      _settings.copyWith(pushNotificationsEnabled: enabled),
      partialBackendPayload: <String, dynamic>{
        'pushNotificationsEnabled': enabled,
      },
    );
  }

  Future<bool> setDataSaverMode(bool enabled) {
    return update(
      _settings.copyWith(dataSaverMode: enabled),
      partialBackendPayload: <String, dynamic>{'dataSaverMode': enabled},
    );
  }

  Future<bool> setWifiOnlyDownloads(bool enabled) {
    return update(
      _settings.copyWith(wifiOnlyDownloads: enabled),
      partialBackendPayload: <String, dynamic>{'wifiOnlyDownloads': enabled},
    );
  }

  Future<bool> setAiCopilotEnabled(bool enabled) {
    return update(
      _settings.copyWith(aiCopilotEnabled: enabled),
      partialBackendPayload: <String, dynamic>{'aiCopilotEnabled': enabled},
    );
  }

  Future<bool> setPrivateSession(bool enabled) {
    return update(
      _settings.copyWith(privateSession: enabled),
      partialBackendPayload: <String, dynamic>{'privateSession': enabled},
    );
  }

  Future<bool> setPersonalizationEnabled(bool enabled) {
    return update(
      _settings.copyWith(personalizationEnabled: enabled),
      partialBackendPayload: <String, dynamic>{
        'personalizationEnabled': enabled,
      },
    );
  }

  Future<bool> setSaveListeningHistory(bool enabled) {
    return update(
      _settings.copyWith(saveListeningHistory: enabled),
      partialBackendPayload: <String, dynamic>{'saveListeningHistory': enabled},
    );
  }

  Future<bool> setAnalyticsEnabled(bool enabled) {
    return update(
      _settings.copyWith(analyticsEnabled: enabled),
      partialBackendPayload: <String, dynamic>{'analyticsEnabled': enabled},
    );
  }

  Future<bool> setAiModelTrainingOptIn(bool enabled) {
    return update(
      _settings.copyWith(aiModelTrainingOptIn: enabled),
      partialBackendPayload: <String, dynamic>{'aiModelTrainingOptIn': enabled},
    );
  }

  /// Deletes the authenticated user's listening history & cached insights from
  /// MongoDB (`DELETE /api/v1/users/me/privacy/listening-history`).
  Future<int?> clearListeningHistory() => _runClearOperation(
    (token) => _repository.clearListeningHistory(accessToken: token),
    fallbackError: 'Unable to clear listening history right now.',
  );

  /// Deletes the authenticated user's recent searches from MongoDB
  /// (`DELETE /api/v1/users/me/privacy/search-history`).
  Future<int?> clearSearchHistory() => _runClearOperation(
    (token) => _repository.clearSearchHistory(accessToken: token),
    fallbackError: 'Unable to clear recent searches right now.',
  );

  Future<int?> _runClearOperation(
    Future<int> Function(String accessToken) action, {
    required String fallbackError,
  }) async {
    final accessToken = await _getToken();
    if (_isDisposed) return null;
    if (accessToken == null || accessToken.trim().isEmpty) {
      _errorMessage = 'Sign in to clear cloud activity history.';
      _safeNotify();
      return null;
    }

    _isSyncing = true;
    _errorMessage = null;
    _isSessionExpired = false;
    _safeNotify();

    try {
      return await action(accessToken);
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      if (e is UnauthorizedNetworkException || e.statusCode == 401) {
        _isSessionExpired = true;
        _isSyncedWithBackend = false;
        _errorMessage =
            'Your session expired. Sign in again to clear stored history.';
      } else {
        _errorMessage = e.message;
      }
      _safeNotify();
      return null;
    } catch (_) {
      if (_isDisposed) return null;
      _errorMessage = fallbackError;
      _safeNotify();
      return null;
    } finally {
      if (!_isDisposed) {
        _isSyncing = false;
        _safeNotify();
      }
    }
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _safeNotify();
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
