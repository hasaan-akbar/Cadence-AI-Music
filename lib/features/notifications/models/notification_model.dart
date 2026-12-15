/// Represents an authenticated user's notification item returned by
/// `GET /api/v1/notifications` (SRS FR-NOT-01, Screen 26, §10).
class NotificationModel {
  const NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.type = 'system',
    this.isRead = false,
    this.readAt,
    this.deepLink,
  });

  final String id;
  final String type;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;
  final DateTime? readAt;
  final String? deepLink;

  NotificationModel copyWith({bool? isRead, DateTime? readAt}) {
    return NotificationModel(
      id: id,
      type: type,
      title: title,
      body: body,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      deepLink: deepLink,
    );
  }

  factory NotificationModel.fromMap(Map<String, dynamic> map) {
    final readAt = map['readAt'] is String
        ? DateTime.tryParse(map['readAt'] as String)?.toUtc()
        : null;
    return NotificationModel(
      id: (map['id'] as String?) ?? (map['notificationId'] as String?) ?? '',
      type: (map['type'] as String?) ?? 'system',
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      isRead: (map['isRead'] as bool?) ?? (readAt != null),
      readAt: readAt,
      deepLink: map['deepLink'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'type': type,
      'title': title,
      'body': body,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'isRead': isRead,
      'readAt': readAt?.toUtc().toIso8601String(),
      'deepLink': deepLink,
    };
  }
}

/// User notification preferences persisted in MongoDB via
/// `GET` / `PATCH /api/v1/notifications/preferences`.
class NotificationPreferencesModel {
  const NotificationPreferencesModel({
    this.pushEnabled = true,
    this.quietHoursEnabled = false,
    this.quietHoursStart = '23:00',
    this.quietHoursEnd = '07:00',
    this.followedArtistReleases = true,
    this.weeklyDiscovery = true,
    this.aiStudioCompletions = true,
    this.aiPlaylistReady = true,
    this.storageWarnings = true,
    this.securityAlerts = true,
    this.inAppEnabled = true,
    this.emailDigestEnabled = false,
  });

  final bool pushEnabled;
  final bool quietHoursEnabled;
  final String quietHoursStart;
  final String quietHoursEnd;
  final bool followedArtistReleases;
  final bool weeklyDiscovery;
  final bool aiStudioCompletions;
  final bool aiPlaylistReady;
  final bool storageWarnings;
  final bool securityAlerts;
  final bool inAppEnabled;
  final bool emailDigestEnabled;

  NotificationPreferencesModel copyWith({
    bool? pushEnabled,
    bool? quietHoursEnabled,
    String? quietHoursStart,
    String? quietHoursEnd,
    bool? followedArtistReleases,
    bool? weeklyDiscovery,
    bool? aiStudioCompletions,
    bool? aiPlaylistReady,
    bool? storageWarnings,
    bool? securityAlerts,
    bool? inAppEnabled,
    bool? emailDigestEnabled,
  }) {
    return NotificationPreferencesModel(
      pushEnabled: pushEnabled ?? this.pushEnabled,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStart: quietHoursStart ?? this.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? this.quietHoursEnd,
      followedArtistReleases:
          followedArtistReleases ?? this.followedArtistReleases,
      weeklyDiscovery: weeklyDiscovery ?? this.weeklyDiscovery,
      aiStudioCompletions: aiStudioCompletions ?? this.aiStudioCompletions,
      aiPlaylistReady: aiPlaylistReady ?? this.aiPlaylistReady,
      storageWarnings: storageWarnings ?? this.storageWarnings,
      securityAlerts: securityAlerts ?? this.securityAlerts,
      inAppEnabled: inAppEnabled ?? this.inAppEnabled,
      emailDigestEnabled: emailDigestEnabled ?? this.emailDigestEnabled,
    );
  }

  factory NotificationPreferencesModel.fromMap(Map<String, dynamic> map) {
    return NotificationPreferencesModel(
      pushEnabled: (map['pushEnabled'] as bool?) ?? true,
      quietHoursEnabled: (map['quietHoursEnabled'] as bool?) ?? false,
      quietHoursStart: (map['quietHoursStart'] as String?) ?? '23:00',
      quietHoursEnd: (map['quietHoursEnd'] as String?) ?? '07:00',
      followedArtistReleases: (map['followedArtistReleases'] as bool?) ?? true,
      weeklyDiscovery: (map['weeklyDiscovery'] as bool?) ?? true,
      aiStudioCompletions: (map['aiStudioCompletions'] as bool?) ?? true,
      aiPlaylistReady: (map['aiPlaylistReady'] as bool?) ?? true,
      storageWarnings: (map['storageWarnings'] as bool?) ?? true,
      securityAlerts: (map['securityAlerts'] as bool?) ?? true,
      inAppEnabled: (map['inAppEnabled'] as bool?) ?? true,
      emailDigestEnabled: (map['emailDigestEnabled'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'pushEnabled': pushEnabled,
    'quietHoursEnabled': quietHoursEnabled,
    'quietHoursStart': quietHoursStart,
    'quietHoursEnd': quietHoursEnd,
    'followedArtistReleases': followedArtistReleases,
    'weeklyDiscovery': weeklyDiscovery,
    'aiStudioCompletions': aiStudioCompletions,
    'aiPlaylistReady': aiPlaylistReady,
    'storageWarnings': storageWarnings,
    'securityAlerts': securityAlerts,
    'inAppEnabled': inAppEnabled,
    'emailDigestEnabled': emailDigestEnabled,
  };
}

/// Paginated inbox payload returned by [NotificationRepository].
class NotificationsInboxPage {
  const NotificationsInboxPage({
    required this.notifications,
    required this.unreadCount,
    required this.page,
    required this.limit,
    required this.totalCount,
    required this.hasMore,
    required this.preferences,
  });

  final List<NotificationModel> notifications;
  final int unreadCount;
  final int page;
  final int limit;
  final int totalCount;
  final bool hasMore;
  final NotificationPreferencesModel preferences;
}
