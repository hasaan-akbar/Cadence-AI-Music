import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/notification_model.dart';
import '../repositories/notification_repository.dart';

/// Manages paginated user notification inbox, unread badge count, read/delete
/// actions, and persisted notification preferences using `ChangeNotifier`
/// (SRS FR-NOT-01, Screen 26).
class NotificationProvider extends ChangeNotifier {
  NotificationProvider({
    NotificationRepository? repository,
    this.readAccessToken,
  }) : _repository = repository ?? NotificationRepository();

  final NotificationRepository _repository;
  final Future<String?> Function()? readAccessToken;

  List<NotificationModel> _notifications = const <NotificationModel>[];
  NotificationPreferencesModel _preferences =
      const NotificationPreferencesModel();
  int _unreadCount = 0;
  int _currentPage = 1;
  int _totalCount = 0;
  bool _hasMore = false;
  bool _unreadOnly = false;
  String _selectedType = 'all';

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _isMutating = false;
  bool _hasLoadedOnce = false;
  bool _isUnauthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  bool _isDisposed = false;
  int _requestToken = 0;

  List<NotificationModel> get notifications => _notifications;
  NotificationPreferencesModel get preferences => _preferences;
  int get unreadCount => _unreadCount;
  int get currentPage => _currentPage;
  int get totalCount => _totalCount;
  bool get hasMore => _hasMore;
  bool get unreadOnly => _unreadOnly;
  String get selectedType => _selectedType;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get isMutating => _isMutating;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isUnauthenticated => _isUnauthenticated;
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

  /// Loads page 1 of the authenticated user's notification inbox and
  /// preferences.
  Future<void> loadNotifications({
    bool silent = false,
    bool? unreadOnly,
    String? type,
    int limit = 20,
  }) async {
    if (unreadOnly != null) _unreadOnly = unreadOnly;
    if (type != null) _selectedType = type;

    final tokenId = ++_requestToken;
    final accessToken = await _getToken();
    if (tokenId != _requestToken || _isDisposed) return;

    if (accessToken == null || accessToken.trim().isEmpty) {
      _notifications = const <NotificationModel>[];
      _unreadCount = 0;
      _hasMore = false;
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
      final result = await _repository.getNotifications(
        accessToken: accessToken,
        page: 1,
        limit: limit,
        unreadOnly: _unreadOnly,
        type: _selectedType,
      );
      if (tokenId != _requestToken || _isDisposed) return;
      _notifications = result.notifications;
      _unreadCount = result.unreadCount;
      _currentPage = result.page;
      _totalCount = result.totalCount;
      _hasMore = result.hasMore;
      _preferences = result.preferences;
      _hasLoadedOnce = true;
    } on NetworkException catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      _handleNetworkError(e);
      _hasLoadedOnce = true;
    } catch (_) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = 'Unable to load notifications right now.';
      _hasLoadedOnce = true;
    } finally {
      if (tokenId == _requestToken && !_isDisposed) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  /// Loads the next page of notifications and appends unique items.
  Future<void> loadMore({int limit = 20}) async {
    if (_isLoading || _isLoadingMore || !_hasMore) return;
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      return;
    }

    _isLoadingMore = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final nextPage = _currentPage + 1;
      final result = await _repository.getNotifications(
        accessToken: accessToken,
        page: nextPage,
        limit: limit,
        unreadOnly: _unreadOnly,
        type: _selectedType,
      );
      if (_isDisposed) return;
      final existingIds = _notifications.map((n) => n.id).toSet();
      _notifications = <NotificationModel>[
        ..._notifications,
        for (final item in result.notifications)
          if (!existingIds.contains(item.id)) item,
      ];
      _unreadCount = result.unreadCount;
      _currentPage = result.page;
      _totalCount = result.totalCount;
      _hasMore = result.hasMore;
    } on NetworkException catch (e) {
      if (_isDisposed) return;
      _handleNetworkError(e);
    } catch (_) {
      if (_isDisposed) return;
      _errorMessage = 'Unable to load more notifications.';
    } finally {
      if (!_isDisposed) {
        _isLoadingMore = false;
        _safeNotify();
      }
    }
  }

  /// Marks a single owned notification as read on MongoDB and updates state.
  Future<bool> markAsRead(String notificationId) async {
    final idx = _notifications.indexWhere((n) => n.id == notificationId);
    if (idx >= 0 && _notifications[idx].isRead) return true;

    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      return false;
    }

    try {
      final updated = await _repository.markAsRead(
        accessToken: accessToken,
        notificationId: notificationId,
      );
      if (_isDisposed) return false;
      if (_unreadOnly) {
        _notifications = _notifications
            .where((n) => n.id != notificationId)
            .toList(growable: false);
      } else {
        _notifications = _notifications
            .map((n) => n.id == notificationId ? updated : n)
            .toList(growable: false);
      }
      if (_unreadCount > 0) _unreadCount--;
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _handleNetworkError(e);
      _safeNotify();
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Marks every unread notification owned by the user as read.
  Future<bool> markAllAsRead() async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      return false;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      await _repository.markAllAsRead(accessToken: accessToken);
      if (_isDisposed) return false;
      final now = DateTime.now().toUtc();
      if (_unreadOnly) {
        _notifications = const <NotificationModel>[];
      } else {
        _notifications = _notifications
            .map((n) => n.isRead ? n : n.copyWith(isRead: true, readAt: now))
            .toList(growable: false);
      }
      _unreadCount = 0;
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _handleNetworkError(e);
      _safeNotify();
      return false;
    } catch (_) {
      _errorMessage = 'Unable to mark notifications as read.';
      _safeNotify();
      return false;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  /// Deletes a single owned notification from MongoDB.
  Future<bool> deleteNotification(String notificationId) async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      return false;
    }

    final targetIndex = _notifications.indexWhere(
      (n) => n.id == notificationId,
    );
    final wasUnread = targetIndex >= 0 && !_notifications[targetIndex].isRead;

    try {
      await _repository.deleteNotification(
        accessToken: accessToken,
        notificationId: notificationId,
      );
      if (_isDisposed) return false;
      _notifications = _notifications
          .where((n) => n.id != notificationId)
          .toList(growable: false);
      if (wasUnread && _unreadCount > 0) _unreadCount--;
      if (_totalCount > 0) _totalCount--;
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _handleNetworkError(e);
      _safeNotify();
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Clears all notifications owned by the user in MongoDB.
  Future<int?> clearAll() async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      return null;
    }

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final cleared = await _repository.clearAll(accessToken: accessToken);
      if (_isDisposed) return null;
      _notifications = const <NotificationModel>[];
      _unreadCount = 0;
      _totalCount = 0;
      _hasMore = false;
      _currentPage = 1;
      _safeNotify();
      return cleared;
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      _handleNetworkError(e);
      _safeNotify();
      return null;
    } catch (_) {
      _errorMessage = 'Unable to clear notifications.';
      _safeNotify();
      return null;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  /// Saves updated notification preferences to MongoDB via
  /// `PATCH /api/v1/notifications/preferences`.
  Future<bool> savePreferences(NotificationPreferencesModel next) async {
    final accessToken = await _getToken();
    if (_isDisposed || accessToken == null || accessToken.trim().isEmpty) {
      return false;
    }

    final previous = _preferences;
    _preferences = next;
    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final saved = await _repository.savePreferences(
        accessToken: accessToken,
        preferences: next,
      );
      if (_isDisposed) return false;
      _preferences = saved;
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _preferences = previous;
      _handleNetworkError(e);
      _safeNotify();
      return false;
    } catch (_) {
      if (_isDisposed) return false;
      _preferences = previous;
      _errorMessage = 'Unable to save notification preferences.';
      _safeNotify();
      return false;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  Future<bool> resetPreferencesToDefaults() {
    return savePreferences(const NotificationPreferencesModel());
  }

  void clearForSignOut() {
    _requestToken++;
    _notifications = const <NotificationModel>[];
    _preferences = const NotificationPreferencesModel();
    _unreadCount = 0;
    _totalCount = 0;
    _currentPage = 1;
    _hasMore = false;
    _isLoading = false;
    _isLoadingMore = false;
    _isMutating = false;
    _hasLoadedOnce = false;
    _isUnauthenticated = true;
    _isSessionExpired = false;
    _errorMessage = null;
    _safeNotify();
  }

  void _handleNetworkError(NetworkException e) {
    if (e is UnauthorizedNetworkException || e.statusCode == 401) {
      _notifications = const <NotificationModel>[];
      _isUnauthenticated = true;
      _isSessionExpired = true;
      _errorMessage =
          'Your session expired. Sign in again to view notifications.';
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
