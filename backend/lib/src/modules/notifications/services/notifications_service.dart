import '../../../shared/exceptions/api_exception.dart';
import '../dto/notifications_dto.dart';
import '../models/notification_models.dart';
import '../repositories/notifications_repository.dart';

/// Business logic for authenticated user notification inbox & preferences
/// (SRS FR-NOT-01, Screen 26, §12.4).
class NotificationsService {
  const NotificationsService(this._repository);

  final NotificationsRepository _repository;

  Future<Map<String, Object?>> getNotificationsInbox({
    required String userId,
    required ListNotificationsQueryDto query,
  }) async {
    final pageResult = await _repository.listForUser(
      userId: userId,
      query: query,
    );
    final prefs = await _repository.getPreferences(userId);

    return <String, Object?>{
      'notifications': pageResult.items
          .map((item) => item.toApiJson())
          .toList(growable: false),
      'unreadCount': pageResult.unreadCount,
      'pagination': <String, Object?>{
        'page': pageResult.page,
        'limit': pageResult.limit,
        'totalCount': pageResult.totalCount,
        'hasMore': pageResult.hasMore,
      },
      'preferences': prefs.toJson(),
    };
  }

  Future<NotificationRecord> markAsRead({
    required String userId,
    required String notificationId,
  }) async {
    final normalized = notificationId.trim();
    if (normalized.isEmpty) {
      throw const BadRequestException('notificationId is required.');
    }
    final updated = await _repository.markAsRead(
      userId: userId,
      notificationId: normalized,
    );
    if (updated == null) {
      throw const NotFoundException('Notification not found.');
    }
    return updated;
  }

  Future<Map<String, Object?>> markAllAsRead(String userId) async {
    final count = await _repository.markAllAsRead(userId);
    return <String, Object?>{'updatedCount': count};
  }

  Future<Map<String, Object?>> deleteNotification({
    required String userId,
    required String notificationId,
  }) async {
    final normalized = notificationId.trim();
    if (normalized.isEmpty) {
      throw const BadRequestException('notificationId is required.');
    }
    final removed = await _repository.deleteOwnedNotification(
      userId: userId,
      notificationId: normalized,
    );
    if (!removed) {
      throw const NotFoundException('Notification not found.');
    }
    return <String, Object?>{'id': normalized, 'deleted': true};
  }

  Future<Map<String, Object?>> clearAll(String userId) async {
    final count = await _repository.clearAllForUser(userId);
    return <String, Object?>{'clearedCount': count};
  }

  Future<NotificationPreferencesRecord> getPreferences(String userId) {
    return _repository.getPreferences(userId);
  }

  Future<NotificationPreferencesRecord> updatePreferences({
    required String userId,
    required UpdateNotificationPreferencesDto update,
  }) {
    return _repository.updatePreferences(userId: userId, update: update);
  }
}
