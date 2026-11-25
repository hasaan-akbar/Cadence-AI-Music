import 'package:flutter/material.dart';

import '../models/notification_model.dart';

/// List tile displaying a single notification item.
class NotificationTile extends StatelessWidget {
  const NotificationTile({super.key, required this.notification, this.onTap});

  final NotificationModel notification;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(
        notification.isRead
            ? Icons.notifications_none
            : Icons.notifications_active,
      ),
      title: Text(notification.title),
      subtitle: Text(notification.body),
    );
  }
}
