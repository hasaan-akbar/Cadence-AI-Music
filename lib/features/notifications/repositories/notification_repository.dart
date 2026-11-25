import '../models/notification_model.dart';
import '../services/notification_service.dart';

/// Repository managing user notification feeds.
class NotificationRepository {
  NotificationRepository({NotificationService? service})
    : _service = service ?? NotificationService();

  final NotificationService _service;

  Future<List<NotificationModel>> getNotifications(String userId) async {
    final raw = await _service.fetchUserNotifications(userId);
    return raw.map(NotificationModel.fromMap).toList();
  }
}
