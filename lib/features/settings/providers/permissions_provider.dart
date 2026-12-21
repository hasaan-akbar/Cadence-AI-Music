import 'package:flutter/foundation.dart';

import '../../../core/services/permission_service.dart';

/// State manager for Cadence AI Runtime Permissions Governance (SRS FR-ONB-02,
/// BR-018, Screen 30).
///
/// Tracks real OS permission states via [PermissionService], never fabricates
/// granted states, and enforces serial permission requests so concurrent OS
/// dialogs cannot overlap.
class PermissionsProvider extends ChangeNotifier {
  PermissionsProvider({PermissionService? service})
    : _service = service ?? const PermissionService();

  final PermissionService _service;

  final Map<AppPermissionType, AppPermissionStatus> _statuses =
      <AppPermissionType, AppPermissionStatus>{
        for (final type in PermissionService.governedPermissions)
          type: AppPermissionStatus.notDetermined,
      };

  bool _hasLoadedOnce = false;
  bool _isLoading = false;
  AppPermissionType? _activeRequest;
  String? _errorMessage;
  String? _statusMessage;
  NotificationAvailabilityInfo _notificationAvailability =
      NotificationAvailabilityInfo.unavailable;
  bool _disposed = false;

  Map<AppPermissionType, AppPermissionStatus> get statuses =>
      Map<AppPermissionType, AppPermissionStatus>.unmodifiable(_statuses);

  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isLoading => _isLoading;
  AppPermissionType? get activeRequest => _activeRequest;
  bool get isRequesting => _activeRequest != null;
  String? get errorMessage => _errorMessage;
  String? get statusMessage => _statusMessage;
  NotificationAvailabilityInfo get notificationAvailability =>
      _notificationAvailability;
  bool get areMediaNotificationsAvailable =>
      _notificationAvailability.isAvailable;

  AppPermissionStatus statusFor(AppPermissionType permission) {
    return _statuses[permission] ?? AppPermissionStatus.unavailable;
  }

  int get totalCount => PermissionService.governedPermissions.length;

  int get grantedCount => PermissionService.governedPermissions
      .where((type) => statusFor(type).isGrantedLike)
      .length;

  int get deniedOrBlockedCount =>
      PermissionService.governedPermissions.where((type) {
        final status = statusFor(type);
        return status == AppPermissionStatus.denied ||
            status == AppPermissionStatus.permanentlyDenied ||
            status == AppPermissionStatus.restricted;
      }).length;

  int get optionalPendingCount => PermissionService.governedPermissions
      .where((type) => statusFor(type) == AppPermissionStatus.notDetermined)
      .length;

  bool get allGranted => grantedCount == totalCount;

  /// Queries the operating system for the live status of every governed
  /// permission. Safe to invoke on screen open and on `AppLifecycleState.resumed`.
  Future<void> refreshAll({bool silent = false}) async {
    if (_isLoading) return;
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      _notifySafely();
    }

    try {
      final refreshed = await _service.checkAllStatuses();
      for (final entry in refreshed.entries) {
        _statuses[entry.key] = entry.value;
      }
      _notificationAvailability = await _service
          .checkNotificationAvailability();
      _syncEffectiveNotificationStatus();
      _hasLoadedOnce = true;
      _errorMessage = null;
    } catch (error) {
      _errorMessage =
          'Could not inspect device permission statuses. Try refreshing again.';
    } finally {
      _isLoading = false;
      _notifySafely();
    }
  }

  /// Requests a single runtime permission from the OS after the UI has
  /// explained its purpose to the user (SRS FR-ONB-02).
  Future<AppPermissionStatus> requestPermission(
    AppPermissionType permission,
  ) async {
    if (_activeRequest != null) {
      return statusFor(permission);
    }

    _activeRequest = permission;
    _errorMessage = null;
    _statusMessage = null;
    _notifySafely();

    try {
      final nextStatus = await _service.requestPermissionStatus(permission);
      _statuses[permission] = nextStatus;
      _hasLoadedOnce = true;

      final meta = PermissionService.metadataFor(permission);
      switch (nextStatus) {
        case AppPermissionStatus.granted:
          _statusMessage = '${meta.title} granted.';
        case AppPermissionStatus.notRequired:
          _statusMessage = '${meta.title} does not require an OS prompt here.';
        case AppPermissionStatus.denied:
          _statusMessage =
              '${meta.title} was not granted. Core playback continues to work.';
        case AppPermissionStatus.permanentlyDenied:
          _statusMessage =
              '${meta.title} is blocked by OS settings. Open OS Settings to enable it.';
        case AppPermissionStatus.restricted:
          _statusMessage =
              '${meta.title} is restricted by device policy and cannot be enabled here.';
        case AppPermissionStatus.notDetermined:
          _statusMessage = '${meta.title} request was dismissed.';
        case AppPermissionStatus.unavailable:
          _statusMessage = 'Runtime permission prompts are managed on Android and iOS devices.';
      }

      return nextStatus;
    } catch (_) {
      _errorMessage =
          'Unable to complete the OS permission request. Please try again.';
      return statusFor(permission);
    } finally {
      _activeRequest = null;
      _notifySafely();
    }
  }

  /// Refreshes notification runtime permission, app-level notification toggle,
  /// and media notification channel status without triggering any OS prompt.
  Future<NotificationAvailabilityInfo> refreshNotificationAvailability() async {
    try {
      _notificationAvailability = await _service
          .checkNotificationAvailability();
      _syncEffectiveNotificationStatus();
      _notifySafely();
    } catch (_) {
      // Non-fatal: keep last known availability state.
    }
    return _notificationAvailability;
  }

  void _syncEffectiveNotificationStatus() {
    if (_notificationAvailability.status ==
            NotificationAvailabilityStatus.appNotificationsDisabled ||
        _notificationAvailability.status ==
            NotificationAvailabilityStatus.mediaChannelDisabled) {
      _statuses[AppPermissionType.notifications] =
          AppPermissionStatus.permanentlyDenied;
    } else if (_notificationAvailability.status ==
        NotificationAvailabilityStatus.available) {
      _statuses[AppPermissionType.notifications] = AppPermissionStatus.granted;
    }
  }

  /// Opens the operating system's App Settings page so the user can review,
  /// grant, or revoke permissions directly under OS privacy controls.
  ///
  /// When [beforeOpen] is supplied (e.g. flushing active playback session
  /// persistence), it runs best-effort before launching Android Settings so
  /// playback state survives OS-managed process termination.
  Future<bool> openSystemSettings({
    AppPermissionType? permission,
    String? channelId,
    Future<void> Function()? beforeOpen,
  }) async {
    _errorMessage = null;
    if (beforeOpen != null) {
      try {
        await beforeOpen();
      } catch (_) {
        // Session flush must never block opening OS settings.
      }
    }
    final targetChannelId =
        channelId ??
        (permission == AppPermissionType.notifications &&
                _notificationAvailability.status ==
                    NotificationAvailabilityStatus.mediaChannelDisabled
            ? _notificationAvailability.channelId
            : null);
    final opened = targetChannelId != null
        ? await _service.openNotificationChannelSettings(
            channelId: targetChannelId,
          )
        : await _service.openAppSettings(permission: permission);
    if (!opened) {
      _statusMessage =
          'Could not open OS App Settings automatically on this platform. '
          'Open your device settings manually to review permissions.';
    } else {
      _statusMessage =
          'Opened OS App Settings. Return here to refresh updated statuses.';
    }
    _notifySafely();
    return opened;
  }

  void clearMessages() {
    if (_errorMessage == null && _statusMessage == null) return;
    _errorMessage = null;
    _statusMessage = null;
    _notifySafely();
  }

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
