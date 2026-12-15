import '../../../shared/exceptions/api_exception.dart';
import '../models/notification_models.dart';

/// Validated pagination and filter query parameters for `GET /api/v1/notifications`.
class ListNotificationsQueryDto {
  const ListNotificationsQueryDto({
    this.page = 1,
    this.limit = 20,
    this.unreadOnly = false,
    this.type,
  });

  final int page;
  final int limit;
  final bool unreadOnly;
  final String? type;

  factory ListNotificationsQueryDto.fromQuery(Map<String, String> query) {
    final page = int.tryParse(query['page'] ?? '') ?? 1;
    final limit = int.tryParse(query['limit'] ?? '') ?? 20;
    if (page < 1) {
      throw const BadRequestException('page must be at least 1.');
    }
    if (limit < 1 || limit > 50) {
      throw const BadRequestException('limit must be between 1 and 50.');
    }

    final rawUnread = query['unreadOnly']?.trim().toLowerCase();
    final unreadOnly = rawUnread == 'true' || rawUnread == '1';

    final rawType = query['type']?.trim().toLowerCase();
    String? type;
    if (rawType != null && rawType.isNotEmpty && rawType != 'all') {
      if (!NotificationRecord.supportedTypes.contains(rawType)) {
        throw BadRequestException(
          'Unsupported notification type "$rawType". Allowed: '
          '${NotificationRecord.supportedTypes.join(', ')}.',
        );
      }
      type = rawType;
    }

    return ListNotificationsQueryDto(
      page: page,
      limit: limit,
      unreadOnly: unreadOnly,
      type: type,
    );
  }
}

/// Validated payload for `PATCH /api/v1/notifications/preferences`.
class UpdateNotificationPreferencesDto {
  const UpdateNotificationPreferencesDto({
    this.pushEnabled,
    this.quietHoursEnabled,
    this.quietHoursStart,
    this.quietHoursEnd,
    this.followedArtistReleases,
    this.weeklyDiscovery,
    this.aiStudioCompletions,
    this.aiPlaylistReady,
    this.storageWarnings,
    this.securityAlerts,
    this.inAppEnabled,
    this.emailDigestEnabled,
  });

  static const Set<String> _allowedKeys = <String>{
    'pushEnabled',
    'quietHoursEnabled',
    'quietHoursStart',
    'quietHoursEnd',
    'followedArtistReleases',
    'weeklyDiscovery',
    'aiStudioCompletions',
    'aiPlaylistReady',
    'storageWarnings',
    'securityAlerts',
    'inAppEnabled',
    'emailDigestEnabled',
  };

  static final RegExp _timePattern = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  final bool? pushEnabled;
  final bool? quietHoursEnabled;
  final String? quietHoursStart;
  final String? quietHoursEnd;
  final bool? followedArtistReleases;
  final bool? weeklyDiscovery;
  final bool? aiStudioCompletions;
  final bool? aiPlaylistReady;
  final bool? storageWarnings;
  final bool? securityAlerts;
  final bool? inAppEnabled;
  final bool? emailDigestEnabled;

  bool get isEmpty =>
      pushEnabled == null &&
      quietHoursEnabled == null &&
      quietHoursStart == null &&
      quietHoursEnd == null &&
      followedArtistReleases == null &&
      weeklyDiscovery == null &&
      aiStudioCompletions == null &&
      aiPlaylistReady == null &&
      storageWarnings == null &&
      securityAlerts == null &&
      inAppEnabled == null &&
      emailDigestEnabled == null;

  factory UpdateNotificationPreferencesDto.fromJson(Map<String, Object?> json) {
    final unknown = json.keys
        .where((key) => !_allowedKeys.contains(key))
        .toList(growable: false);
    if (unknown.isNotEmpty) {
      throw BadRequestException(
        'Unsupported notification preference fields: ${unknown.join(', ')}.',
      );
    }

    bool? readBool(String field) {
      if (!json.containsKey(field)) return null;
      final raw = json[field];
      if (raw is! bool) {
        throw BadRequestException('$field must be a boolean.');
      }
      return raw;
    }

    String? readTime(String field) {
      if (!json.containsKey(field)) return null;
      final raw = json[field];
      if (raw is! String || !_timePattern.hasMatch(raw.trim())) {
        throw BadRequestException('$field must be in HH:mm 24-hour format.');
      }
      return raw.trim();
    }

    final dto = UpdateNotificationPreferencesDto(
      pushEnabled: readBool('pushEnabled'),
      quietHoursEnabled: readBool('quietHoursEnabled'),
      quietHoursStart: readTime('quietHoursStart'),
      quietHoursEnd: readTime('quietHoursEnd'),
      followedArtistReleases: readBool('followedArtistReleases'),
      weeklyDiscovery: readBool('weeklyDiscovery'),
      aiStudioCompletions: readBool('aiStudioCompletions'),
      aiPlaylistReady: readBool('aiPlaylistReady'),
      storageWarnings: readBool('storageWarnings'),
      securityAlerts: readBool('securityAlerts'),
      inAppEnabled: readBool('inAppEnabled'),
      emailDigestEnabled: readBool('emailDigestEnabled'),
    );

    if (dto.isEmpty) {
      throw const BadRequestException(
        'At least one notification preference must be provided.',
      );
    }

    return dto;
  }
}
