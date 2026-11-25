import '../../../core/services/firestore_service.dart';
import '../../../core/services/notification_service.dart';

/// Feature service coordinating user notifications in Firestore and FCM.
class NotificationService {
  NotificationService({
    FirestoreService? firestoreService,
    CoreNotificationService? coreNotificationService,
  }) : _firestoreService = firestoreService ?? FirestoreService(),
       _coreNotificationService =
           coreNotificationService ?? CoreNotificationService();

  final FirestoreService _firestoreService;
  final CoreNotificationService _coreNotificationService;

  FirestoreService get firestore => _firestoreService;
  CoreNotificationService get messaging => _coreNotificationService;

  Future<List<Map<String, dynamic>>> fetchUserNotifications(
    String userId,
  ) async {
    return const <Map<String, dynamic>>[];
  }
}
