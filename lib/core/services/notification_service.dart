import 'package:firebase_messaging/firebase_messaging.dart';

/// Coordinates Firebase Cloud Messaging (FCM) registration and message streams.
class CoreNotificationService {
  const CoreNotificationService({this.messaging});

  final FirebaseMessaging? messaging;

  FirebaseMessaging get instance => messaging ?? FirebaseMessaging.instance;

  Future<NotificationSettings> requestPermission() {
    return instance.requestPermission();
  }

  Future<void> setAutoInitEnabled(bool enabled) {
    return instance.setAutoInitEnabled(enabled);
  }

  Stream<RemoteMessage> get onForegroundMessage => FirebaseMessaging.onMessage;
}
