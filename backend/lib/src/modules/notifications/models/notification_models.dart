/// Canonical user-private notification document persisted in MongoDB
/// `notifications` collection (SRS FR-NOT-01, §10, §12.4).
class NotificationRecord {
  const NotificationRecord({
    required this.notificationId,
    required this.userId,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.readAt,
    this.deepLink,
  });

  static const Set<String> supportedTypes = <String>{
    'releases',
    'ai_studio',
    'discovery',
    'system',
  };

  final String notificationId;
  final String userId;
  final String type;
  final String title;
  final String body;
  final DateTime createdAt;
  final DateTime? readAt;
  final String? deepLink;

  bool get isRead => readAt != null;

  factory NotificationRecord.fromDocument(Map<String, dynamic> doc) {
    final now = DateTime.now().toUtc();
    return NotificationRecord(
      notificationId:
          (doc['notificationId'] as String?) ??
          (doc['id'] as String?) ??
          (doc['_id']?.toString() ?? ''),
      userId: (doc['userId'] as String?) ?? (doc['uid'] as String?) ?? '',
      type: _normalizeType(doc['type']),
      title: (doc['title'] as String?) ?? '',
      body: (doc['body'] as String?) ?? '',
      createdAt: _parseDate(doc['createdAt']) ?? now,
      readAt: _parseDate(doc['readAt']),
      deepLink: (doc['deepLink'] as String?)?.trim().isEmpty ?? true
          ? null
          : (doc['deepLink'] as String).trim(),
    );
  }

  Map<String, Object?> toDocument() => <String, Object?>{
    'notificationId': notificationId,
    'userId': userId,
    'type': type,
    'title': title,
    'body': body,
    'createdAt': createdAt.toUtc(),
    'readAt': readAt?.toUtc(),
    'deepLink': deepLink,
  };

  Map<String, Object?> toApiJson() => <String, Object?>{
    'id': notificationId,
    'type': type,
    'title': title,
    'body': body,
    'isRead': isRead,
    'readAt': readAt?.toUtc().toIso8601String(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'deepLink': deepLink,
  };

  static String _normalizeType(Object? raw) {
    final normalized = raw?.toString().trim().toLowerCase() ?? '';
    return supportedTypes.contains(normalized) ? normalized : 'system';
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }
}

/// User notification delivery & category preferences persisted inside
/// `users.preferences.notifications` (SRS FR-NOT-01, Screen 26).
class NotificationPreferencesRecord {
  const NotificationPreferencesRecord({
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

  factory NotificationPreferencesRecord.fromDocument(
    Map<String, dynamic>? raw, {
    bool fallbackPushEnabled = true,
  }) {
    if (raw == null || raw.isEmpty) {
      return NotificationPreferencesRecord(pushEnabled: fallbackPushEnabled);
    }
    return NotificationPreferencesRecord(
      pushEnabled: (raw['pushEnabled'] as bool?) ?? fallbackPushEnabled,
      quietHoursEnabled: (raw['quietHoursEnabled'] as bool?) ?? false,
      quietHoursStart: (raw['quietHoursStart'] as String?) ?? '23:00',
      quietHoursEnd: (raw['quietHoursEnd'] as String?) ?? '07:00',
      followedArtistReleases: (raw['followedArtistReleases'] as bool?) ?? true,
      weeklyDiscovery: (raw['weeklyDiscovery'] as bool?) ?? true,
      aiStudioCompletions: (raw['aiStudioCompletions'] as bool?) ?? true,
      aiPlaylistReady: (raw['aiPlaylistReady'] as bool?) ?? true,
      storageWarnings: (raw['storageWarnings'] as bool?) ?? true,
      securityAlerts: (raw['securityAlerts'] as bool?) ?? true,
      inAppEnabled: (raw['inAppEnabled'] as bool?) ?? true,
      emailDigestEnabled: (raw['emailDigestEnabled'] as bool?) ?? false,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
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

/// Paginated notifications inbox response payload.
class PaginatedNotificationsResult {
  const PaginatedNotificationsResult({
    required this.items,
    required this.page,
    required this.limit,
    required this.totalCount,
    required this.unreadCount,
  });

  final List<NotificationRecord> items;
  final int page;
  final int limit;
  final int totalCount;
  final int unreadCount;

  bool get hasMore => (page * limit) < totalCount;
}
