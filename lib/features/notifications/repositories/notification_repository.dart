import '../models/notification_model.dart';
import '../services/notification_service.dart';

/// Repository coordinating paginated user notification feeds, read/delete
/// mutations, and notification preference persistence through
/// [NotificationService].
class NotificationRepository {
  NotificationRepository({NotificationService? service})
    : _service = service ?? NotificationService();

  final NotificationService _service;

  Future<NotificationsInboxPage> getNotifications({
    required String accessToken,
    int page = 1,
    int limit = 20,
    bool unreadOnly = false,
    String? type,
  }) async {
    final data = await _service.fetchNotifications(
      accessToken: accessToken,
      page: page,
      limit: limit,
      unreadOnly: unreadOnly,
      type: type,
    );

    final rawList = data['notifications'];
    final items = rawList is List
        ? rawList
              .whereType<Map>()
              .map(
                (item) =>
                    NotificationModel.fromMap(Map<String, dynamic>.from(item)),
              )
              .toList(growable: false)
        : const <NotificationModel>[];

    final rawPagination = data['pagination'];
    final pagination = rawPagination is Map
        ? Map<String, dynamic>.from(rawPagination)
        : const <String, dynamic>{};

    final rawPrefs = data['preferences'];
    final preferences = rawPrefs is Map
        ? NotificationPreferencesModel.fromMap(
            Map<String, dynamic>.from(rawPrefs),
          )
        : const NotificationPreferencesModel();

    return NotificationsInboxPage(
      notifications: items,
      unreadCount: _readInt(data['unreadCount']),
      page: _readInt(pagination['page'], fallback: page),
      limit: _readInt(pagination['limit'], fallback: limit),
      totalCount: _readInt(pagination['totalCount'], fallback: items.length),
      hasMore: (pagination['hasMore'] as bool?) ?? false,
      preferences: preferences,
    );
  }

  Future<NotificationModel> markAsRead({
    required String accessToken,
    required String notificationId,
  }) async {
    final data = await _service.markAsRead(
      accessToken: accessToken,
      notificationId: notificationId,
    );
    return NotificationModel.fromMap(data);
  }

  Future<int> markAllAsRead({required String accessToken}) async {
    final data = await _service.markAllAsRead(accessToken: accessToken);
    return _readInt(data['updatedCount']);
  }

  Future<void> deleteNotification({
    required String accessToken,
    required String notificationId,
  }) async {
    await _service.deleteNotification(
      accessToken: accessToken,
      notificationId: notificationId,
    );
  }

  Future<int> clearAll({required String accessToken}) async {
    final data = await _service.clearAll(accessToken: accessToken);
    return _readInt(data['clearedCount']);
  }

  Future<NotificationPreferencesModel> savePreferences({
    required String accessToken,
    required NotificationPreferencesModel preferences,
  }) async {
    final data = await _service.updatePreferences(
      accessToken: accessToken,
      updates: preferences.toMap(),
    );
    return NotificationPreferencesModel.fromMap(data);
  }

  static int _readInt(Object? raw, {int fallback = 0}) {
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    if (raw is String) return int.tryParse(raw) ?? fallback;
    return fallback;
  }
}
