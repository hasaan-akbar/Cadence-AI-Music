import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen displaying user notifications and alerts.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: const AppEmptyState(
        title: 'No Notifications',
        subtitle: 'New releases and AI recommendations will appear here.',
        icon: Icons.notifications_none,
      ),
    );
  }
}
