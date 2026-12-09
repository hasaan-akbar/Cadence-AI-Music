/// Service contract for user notification feeds.
///
/// Pending integration with the custom Dart backend and MongoDB.
class NotificationService {
  const NotificationService();

  Future<List<Map<String, dynamic>>> fetchUserNotifications(
    String userId,
  ) async {
    throw UnimplementedError(
      'NotificationService.fetchUserNotifications requires Dart backend and '
      'MongoDB integration.',
    );
  }
}
