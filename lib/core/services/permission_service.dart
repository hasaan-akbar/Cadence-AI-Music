import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Runtime permission categories governed by Cadence AI (SRS FR-ONB-02,
/// BR-018, Screen 30).
///
/// Only permissions backed by genuine Cadence AI capabilities are declared or
/// requested; Bluetooth/USB audio routing uses standard OS audio sessions and
/// Offline Vault downloads use app-private storage without broad permissions.
enum AppPermissionType { notifications, storage, microphone }

/// Normalized cross-platform runtime permission state returned by Android/iOS
/// OS permission APIs.
enum AppPermissionStatus {
  /// Permission has not been requested yet; OS prompt is available.
  notDetermined,

  /// Permission is currently granted by the operating system.
  granted,

  /// Permission was denied, and the OS allows explaining and prompting again.
  denied,

  /// Permission was permanently denied (or denied on iOS where re-prompting is
  /// disallowed); the user must update it in OS App Settings.
  permanentlyDenied,

  /// Restricted by device management or parental controls.
  restricted,

  /// No OS runtime permission is required on this platform for the feature.
  notRequired,

  /// Native runtime permission APIs are unavailable on this platform/runtime.
  unavailable;

  bool get isGrantedLike =>
      this == AppPermissionStatus.granted ||
      this == AppPermissionStatus.notRequired;

  bool get canRequestDirectly =>
      this == AppPermissionStatus.notDetermined ||
      this == AppPermissionStatus.denied;

  bool get requiresSettingsRedirect =>
      this == AppPermissionStatus.permanentlyDenied;

  String get badgeLabel {
    switch (this) {
      case AppPermissionStatus.granted:
        return 'Granted';
      case AppPermissionStatus.notRequired:
        return 'Not Required';
      case AppPermissionStatus.notDetermined:
        return 'Not Requested';
      case AppPermissionStatus.denied:
        return 'Denied';
      case AppPermissionStatus.permanentlyDenied:
        return 'Blocked in OS';
      case AppPermissionStatus.restricted:
        return 'Restricted';
      case AppPermissionStatus.unavailable:
        return 'Device Only';
    }
  }

  static AppPermissionStatus fromWire(String? raw) {
    switch ((raw ?? '').trim()) {
      case 'granted':
        return AppPermissionStatus.granted;
      case 'denied':
        return AppPermissionStatus.denied;
      case 'permanentlyDenied':
        return AppPermissionStatus.permanentlyDenied;
      case 'restricted':
        return AppPermissionStatus.restricted;
      case 'notRequired':
        return AppPermissionStatus.notRequired;
      case 'notDetermined':
        return AppPermissionStatus.notDetermined;
      case 'unavailable':
      default:
        return AppPermissionStatus.unavailable;
    }
  }
}

/// Descriptive governance metadata used to explain permission purpose BEFORE
/// triggering an OS prompt (SRS FR-ONB-02) and to show helpful recovery
/// guidance when denied.
class PermissionMetadata {
  const PermissionMetadata({
    required this.type,
    required this.title,
    required this.categoryLabel,
    required this.osIdentifier,
    required this.purposeSummary,
    required this.prePromptExplanation,
    required this.deniedGuidance,
    required this.featureScopeNote,
  });

  final AppPermissionType type;
  final String title;
  final String categoryLabel;
  final String osIdentifier;
  final String purposeSummary;
  final String prePromptExplanation;
  final String deniedGuidance;
  final String featureScopeNote;
}

/// Detailed notification availability state distinguishing runtime permission
/// denial, application-level notification disable, and disabled media channel.
enum NotificationAvailabilityStatus {
  available,
  permissionDenied,
  appNotificationsDisabled,
  mediaChannelDisabled,
  unavailable;

  static NotificationAvailabilityStatus fromWire(String? raw) {
    switch ((raw ?? '').trim()) {
      case 'available':
        return NotificationAvailabilityStatus.available;
      case 'permissionDenied':
        return NotificationAvailabilityStatus.permissionDenied;
      case 'appNotificationsDisabled':
        return NotificationAvailabilityStatus.appNotificationsDisabled;
      case 'mediaChannelDisabled':
        return NotificationAvailabilityStatus.mediaChannelDisabled;
      case 'unavailable':
      default:
        return NotificationAvailabilityStatus.unavailable;
    }
  }
}

/// Snapshot of Android notification permission, app-level notification toggle,
/// and media playback notification channel state.
class NotificationAvailabilityInfo {
  const NotificationAvailabilityInfo({
    required this.status,
    required this.runtimePermissionStatus,
    required this.appNotificationsEnabled,
    required this.mediaChannelEnabled,
    this.channelId = defaultMediaChannelId,
  });

  static const String defaultMediaChannelId =
      'com.cadenceai.music.channel.audio';

  static const NotificationAvailabilityInfo unavailable =
      NotificationAvailabilityInfo(
        status: NotificationAvailabilityStatus.unavailable,
        runtimePermissionStatus: AppPermissionStatus.unavailable,
        appNotificationsEnabled: false,
        mediaChannelEnabled: false,
      );

  final NotificationAvailabilityStatus status;
  final AppPermissionStatus runtimePermissionStatus;
  final bool appNotificationsEnabled;
  final bool mediaChannelEnabled;
  final String channelId;

  bool get isAvailable => status == NotificationAvailabilityStatus.available;

  bool get requiresSettingsRedirect =>
      status == NotificationAvailabilityStatus.appNotificationsDisabled ||
      status == NotificationAvailabilityStatus.mediaChannelDisabled ||
      runtimePermissionStatus == AppPermissionStatus.permanentlyDenied;

  String get guidanceMessage {
    switch (status) {
      case NotificationAvailabilityStatus.available:
        return 'Media playback controls and alerts are active in your notification shade.';
      case NotificationAvailabilityStatus.permissionDenied:
        return 'Notification permission is off. Allow notifications to display playback controls on your notification shade and lock screen.';
      case NotificationAvailabilityStatus.appNotificationsDisabled:
        return 'Notifications are turned off for Cadence AI in Android Settings. Enable app notifications to show playback controls.';
      case NotificationAvailabilityStatus.mediaChannelDisabled:
        return 'The Cadence AI Playback notification channel is disabled in Android Settings. Re-enable it to show media controls.';
      case NotificationAvailabilityStatus.unavailable:
        return 'Notification settings are managed directly on Android and iOS devices.';
    }
  }

  factory NotificationAvailabilityInfo.fromWireMap(Map<Object?, Object?> map) {
    return NotificationAvailabilityInfo(
      status: NotificationAvailabilityStatus.fromWire(
        map['status']?.toString(),
      ),
      runtimePermissionStatus: AppPermissionStatus.fromWire(
        map['runtimePermission']?.toString(),
      ),
      appNotificationsEnabled: map['appNotificationsEnabled'] == true,
      mediaChannelEnabled: map['mediaChannelEnabled'] == true,
      channelId:
          map['channelId']?.toString().trim().isNotEmpty == true
              ? map['channelId'].toString().trim()
              : defaultMediaChannelId,
    );
  }
}

/// Abstraction over the native Android/iOS permission bridge so tests can
/// verify permission state transitions deterministically without bypassing OS
/// controls.
abstract class PermissionPlatformGateway {
  const PermissionPlatformGateway();

  Future<AppPermissionStatus> checkStatus(AppPermissionType permission);

  Future<AppPermissionStatus> requestPermission(AppPermissionType permission);

  Future<bool> openAppSettings({AppPermissionType? permission});

  /// Opens the Android notification channel settings screen for [channelId],
  /// falling back to app notification settings when unsupported.
  Future<bool> openNotificationChannelSettings({required String channelId}) {
    return openAppSettings(permission: AppPermissionType.notifications);
  }

  /// Inspects runtime permission, app-level notification toggle, and media
  /// notification channel availability. Subclasses may override to query native
  /// Android `NotificationManager` state directly.
  Future<NotificationAvailabilityInfo> checkNotificationAvailability({
    String channelId = NotificationAvailabilityInfo.defaultMediaChannelId,
  }) async {
    final status = await checkStatus(AppPermissionType.notifications);
    switch (status) {
      case AppPermissionStatus.granted:
      case AppPermissionStatus.notRequired:
        return NotificationAvailabilityInfo(
          status: NotificationAvailabilityStatus.available,
          runtimePermissionStatus: status,
          appNotificationsEnabled: true,
          mediaChannelEnabled: true,
          channelId: channelId,
        );
      case AppPermissionStatus.denied:
      case AppPermissionStatus.notDetermined:
      case AppPermissionStatus.permanentlyDenied:
      case AppPermissionStatus.restricted:
        return NotificationAvailabilityInfo(
          status: NotificationAvailabilityStatus.permissionDenied,
          runtimePermissionStatus: status,
          appNotificationsEnabled: false,
          mediaChannelEnabled: false,
          channelId: channelId,
        );
      case AppPermissionStatus.unavailable:
        return NotificationAvailabilityInfo.unavailable;
    }
  }
}

/// Default native gateway backed by `MethodChannel('com.cadence_ai/permissions')`
/// implemented in Android `MainActivity.kt` and iOS `AppDelegate.swift`.
class MethodChannelPermissionGateway extends PermissionPlatformGateway {
  const MethodChannelPermissionGateway({MethodChannel? channel})
    : _channel = channel ?? defaultChannel;

  static const MethodChannel defaultChannel = MethodChannel(
    'com.cadence_ai/permissions',
  );

  final MethodChannel _channel;

  @override
  Future<AppPermissionStatus> checkStatus(AppPermissionType permission) async {
    try {
      final result = await _channel.invokeMethod<String>(
        'checkStatus',
        <String, Object?>{'permission': permission.name},
      );
      return AppPermissionStatus.fromWire(result);
    } on MissingPluginException {
      return AppPermissionStatus.unavailable;
    } on PlatformException {
      return AppPermissionStatus.unavailable;
    }
  }

  @override
  Future<AppPermissionStatus> requestPermission(
    AppPermissionType permission,
  ) async {
    try {
      final result = await _channel.invokeMethod<String>(
        'requestPermission',
        <String, Object?>{'permission': permission.name},
      );
      return AppPermissionStatus.fromWire(result);
    } on MissingPluginException {
      return AppPermissionStatus.unavailable;
    } on PlatformException {
      return AppPermissionStatus.unavailable;
    }
  }

  @override
  Future<bool> openAppSettings({AppPermissionType? permission}) async {
    try {
      final opened = await _channel.invokeMethod<bool>(
        'openAppSettings',
        <String, Object?>{
          if (permission != null) 'permission': permission.name,
        },
      );
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> openNotificationChannelSettings({
    required String channelId,
  }) async {
    try {
      final opened = await _channel.invokeMethod<bool>(
        'openAppSettings',
        <String, Object?>{
          'permission': AppPermissionType.notifications.name,
          if (channelId.isNotEmpty) 'channelId': channelId,
        },
      );
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<NotificationAvailabilityInfo> checkNotificationAvailability({
    String channelId = NotificationAvailabilityInfo.defaultMediaChannelId,
  }) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'checkNotificationAvailability',
        <String, Object?>{'channelId': channelId},
      );
      if (raw == null) {
        return await super.checkNotificationAvailability(channelId: channelId);
      }
      return NotificationAvailabilityInfo.fromWireMap(raw);
    } on MissingPluginException {
      return NotificationAvailabilityInfo.unavailable;
    } on PlatformException {
      return NotificationAvailabilityInfo.unavailable;
    }
  }
}

/// Coordinates runtime permission status inspection, OS permission requests,
/// and system settings handoff for Cadence AI.
class PermissionService {
  const PermissionService({PermissionPlatformGateway? gateway})
    : _gateway = gateway ?? const MethodChannelPermissionGateway();

  final PermissionPlatformGateway _gateway;

  /// Canonical display order for the Permissions Governance screen.
  static const List<AppPermissionType> governedPermissions =
      <AppPermissionType>[
        AppPermissionType.notifications,
        AppPermissionType.microphone,
        AppPermissionType.storage,
      ];

  Future<AppPermissionStatus> checkStatus(AppPermissionType permission) {
    return _gateway.checkStatus(permission);
  }

  Future<Map<AppPermissionType, AppPermissionStatus>> checkAllStatuses() async {
    final results = <AppPermissionType, AppPermissionStatus>{};
    for (final permission in governedPermissions) {
      results[permission] = await checkStatus(permission);
    }
    return results;
  }

  Future<AppPermissionStatus> requestPermissionStatus(
    AppPermissionType permission,
  ) {
    return _gateway.requestPermission(permission);
  }

  Future<bool> isPermissionGranted(AppPermissionType permission) async {
    final status = await checkStatus(permission);
    return status.isGrantedLike;
  }

  Future<bool> requestPermission(AppPermissionType permission) async {
    final status = await requestPermissionStatus(permission);
    return status.isGrantedLike;
  }

  Future<bool> openAppSettings({AppPermissionType? permission}) {
    return _gateway.openAppSettings(permission: permission);
  }

  Future<bool> openNotificationChannelSettings({required String channelId}) {
    return _gateway.openNotificationChannelSettings(channelId: channelId);
  }

  Future<NotificationAvailabilityInfo> checkNotificationAvailability({
    String channelId = NotificationAvailabilityInfo.defaultMediaChannelId,
  }) {
    return _gateway.checkNotificationAvailability(channelId: channelId);
  }

  /// Returns SRS-aligned, truthful permission metadata tailored to the current
  /// OS platform.
  static PermissionMetadata metadataFor(
    AppPermissionType type, {
    TargetPlatform? platform,
  }) {
    final activePlatform = platform ?? defaultTargetPlatform;
    final isIos = activePlatform == TargetPlatform.iOS;

    switch (type) {
      case AppPermissionType.notifications:
        return PermissionMetadata(
          type: AppPermissionType.notifications,
          title: 'Notifications & Alerts',
          categoryLabel: 'Optional • Alerts',
          osIdentifier: isIos
              ? 'UNUserNotificationCenter'
              : 'android.permission.POST_NOTIFICATIONS',
          purposeSummary:
              'Delivers new release alerts, AI Studio task completion notices, '
              'and account security updates.',
          prePromptExplanation:
              'Cadence AI uses notification permission only for release alerts, '
              'AI Studio render updates, and account security notices you '
              'control in Notification Settings. Streaming, playlists, and '
              'offline playback continue to work normally if you decline.',
          deniedGuidance:
              'Notifications are currently turned off. You can still view all '
              'alerts inside your Cadence AI Notifications inbox, or enable '
              'system alerts anytime in OS App Settings.',
          featureScopeNote: 'Release alerts, AI Studio updates & security',
        );
      case AppPermissionType.microphone:
        return PermissionMetadata(
          type: AppPermissionType.microphone,
          title: 'Microphone Input',
          categoryLabel: 'Optional • Point-of-Use',
          osIdentifier: isIos
              ? 'AVAudioSession.recordPermission'
              : 'android.permission.RECORD_AUDIO',
          purposeSummary:
              'Allows user-initiated voice prompt dictation or explicit audio '
              'capture inside AI Assistant and AI Studio.',
          prePromptExplanation:
              'Cadence AI accesses your microphone only when you explicitly '
              'tap a voice or capture control. Audio is never recorded '
              'passively in the background, and granting microphone access is '
              'not blanket consent for unrelated audio processing (SRS §12.2). '
              'All text prompts and music streaming work without it.',
          deniedGuidance:
              'Microphone access is disabled. You can continue using typed '
              'prompts in AI Assistant and AI Studio, or re-enable microphone '
              'access in OS App Settings whenever you choose.',
          featureScopeNote: 'Explicit user trigger only • Never background',
        );
      case AppPermissionType.storage:
        return PermissionMetadata(
          type: AppPermissionType.storage,
          title: 'Local Audio Media Access',
          categoryLabel: 'Optional • Local Media',
          osIdentifier: isIos
              ? 'App-Private Container (No OS Prompt)'
              : 'android.permission.READ_MEDIA_AUDIO',
          purposeSummary:
              'Permits reading user-selected local audio files on Android when '
              'you choose to access device audio outside the app.',
          prePromptExplanation:
              'Cadence AI stores Offline Vault downloads inside app-private '
              'storage, which does not require external storage permission. '
              'Local audio media permission is only needed on Android if you '
              'opt in to browsing audio files stored on your device. You can '
              'skip this without affecting streaming or Offline Vault downloads.',
          deniedGuidance:
              'Local device audio access is off. Your Offline Vault downloads '
              'continue working in app-private storage. Enable audio media '
              'access in OS App Settings only if you want to browse local '
              'device audio files.',
          featureScopeNote: 'Offline Vault works in app-private storage',
        );
    }
  }
}
