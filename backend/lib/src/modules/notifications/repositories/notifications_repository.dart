import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../dto/notifications_dto.dart';
import '../models/notification_models.dart';

/// Repository contract for strictly owner-scoped MongoDB notification inbox
/// records and user notification preferences (SRS FR-NOT-01, §10, §12.4).
abstract interface class NotificationsRepository {
  Future<PaginatedNotificationsResult> listForUser({
    required String userId,
    required ListNotificationsQueryDto query,
  });

  Future<NotificationRecord?> markAsRead({
    required String userId,
    required String notificationId,
  });

  Future<int> markAllAsRead(String userId);

  Future<bool> deleteOwnedNotification({
    required String userId,
    required String notificationId,
  });

  Future<int> clearAllForUser(String userId);

  Future<NotificationPreferencesRecord> getPreferences(String userId);

  Future<NotificationPreferencesRecord> updatePreferences({
    required String userId,
    required UpdateNotificationPreferencesDto update,
  });
}

/// MongoDB implementation operating on `notifications` and `users`.
class MongoNotificationsRepository implements NotificationsRepository {
  const MongoNotificationsRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<PaginatedNotificationsResult> listForUser({
    required String userId,
    required ListNotificationsQueryDto query,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.notifications,
    );

    var filter = where.eq('userId', userId);
    if (query.unreadOnly) {
      filter = filter.eq('readAt', null);
    }
    if (query.type != null) {
      filter = filter.eq('type', query.type);
    }

    final totalCount = await collection.count(filter);
    final unreadCount = await collection.count(
      where.eq('userId', userId).eq('readAt', null),
    );

    final skip = (query.page - 1) * query.limit;
    final selector = filter
        .sortBy('createdAt', descending: true)
        .skip(skip)
        .limit(query.limit);
    final docs = await collection.find(selector).toList();

    return PaginatedNotificationsResult(
      items: docs.map(NotificationRecord.fromDocument).toList(growable: false),
      page: query.page,
      limit: query.limit,
      totalCount: totalCount,
      unreadCount: unreadCount,
    );
  }

  @override
  Future<NotificationRecord?> markAsRead({
    required String userId,
    required String notificationId,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.notifications,
    );
    final now = DateTime.now().toUtc();
    final existing = await collection.findOne(
      where.eq('notificationId', notificationId).eq('userId', userId),
    );
    if (existing == null) return null;

    if (existing['readAt'] == null) {
      await collection.updateOne(
        where.eq('notificationId', notificationId).eq('userId', userId),
        modify.set('readAt', now),
      );
      existing['readAt'] = now;
    }

    return NotificationRecord.fromDocument(existing);
  }

  @override
  Future<int> markAllAsRead(String userId) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.notifications,
    );
    final now = DateTime.now().toUtc();
    final result = await collection.updateMany(
      where.eq('userId', userId).eq('readAt', null),
      modify.set('readAt', now),
    );
    return result.nModified;
  }

  @override
  Future<bool> deleteOwnedNotification({
    required String userId,
    required String notificationId,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.notifications,
    );
    final result = await collection.deleteOne(
      where.eq('notificationId', notificationId).eq('userId', userId),
    );
    return result.nRemoved > 0;
  }

  @override
  Future<int> clearAllForUser(String userId) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.notifications,
    );
    final result = await collection.deleteMany(where.eq('userId', userId));
    return result.nRemoved;
  }

  @override
  Future<NotificationPreferencesRecord> getPreferences(String userId) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final doc = await users.findOne(where.eq('userId', userId));
    if (doc == null) return const NotificationPreferencesRecord();

    final rawPrefs = doc['preferences'];
    final prefs = rawPrefs is Map
        ? Map<String, dynamic>.from(rawPrefs)
        : const <String, dynamic>{};
    final fallbackPush = (prefs['pushNotificationsEnabled'] as bool?) ?? true;
    final rawNotif = prefs['notifications'];
    final notifMap = rawNotif is Map
        ? Map<String, dynamic>.from(rawNotif)
        : null;
    return NotificationPreferencesRecord.fromDocument(
      notifMap,
      fallbackPushEnabled: fallbackPush,
    );
  }

  @override
  Future<NotificationPreferencesRecord> updatePreferences({
    required String userId,
    required UpdateNotificationPreferencesDto update,
  }) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final now = DateTime.now().toUtc();
    var modifier = modify.set('updatedAt', now);

    if (update.pushEnabled != null) {
      modifier = modifier
          .set('preferences.notifications.pushEnabled', update.pushEnabled)
          .set('preferences.pushNotificationsEnabled', update.pushEnabled);
    }
    if (update.quietHoursEnabled != null) {
      modifier = modifier.set(
        'preferences.notifications.quietHoursEnabled',
        update.quietHoursEnabled,
      );
    }
    if (update.quietHoursStart != null) {
      modifier = modifier.set(
        'preferences.notifications.quietHoursStart',
        update.quietHoursStart,
      );
    }
    if (update.quietHoursEnd != null) {
      modifier = modifier.set(
        'preferences.notifications.quietHoursEnd',
        update.quietHoursEnd,
      );
    }
    if (update.followedArtistReleases != null) {
      modifier = modifier.set(
        'preferences.notifications.followedArtistReleases',
        update.followedArtistReleases,
      );
    }
    if (update.weeklyDiscovery != null) {
      modifier = modifier.set(
        'preferences.notifications.weeklyDiscovery',
        update.weeklyDiscovery,
      );
    }
    if (update.aiStudioCompletions != null) {
      modifier = modifier.set(
        'preferences.notifications.aiStudioCompletions',
        update.aiStudioCompletions,
      );
    }
    if (update.aiPlaylistReady != null) {
      modifier = modifier.set(
        'preferences.notifications.aiPlaylistReady',
        update.aiPlaylistReady,
      );
    }
    if (update.storageWarnings != null) {
      modifier = modifier.set(
        'preferences.notifications.storageWarnings',
        update.storageWarnings,
      );
    }
    if (update.securityAlerts != null) {
      modifier = modifier.set(
        'preferences.notifications.securityAlerts',
        update.securityAlerts,
      );
    }
    if (update.inAppEnabled != null) {
      modifier = modifier.set(
        'preferences.notifications.inAppEnabled',
        update.inAppEnabled,
      );
    }
    if (update.emailDigestEnabled != null) {
      modifier = modifier.set(
        'preferences.notifications.emailDigestEnabled',
        update.emailDigestEnabled,
      );
    }

    await users.updateOne(where.eq('userId', userId), modifier);
    return getPreferences(userId);
  }
}
