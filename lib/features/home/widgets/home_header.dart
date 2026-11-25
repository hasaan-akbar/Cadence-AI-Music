import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';

/// Greeting and quick-action bar at the top of the home screen.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.greeting,
    this.onNotificationsTap,
  });

  final String greeting;
  final VoidCallback? onNotificationsTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppDimensions.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(greeting, style: Theme.of(context).textTheme.headlineMedium),
          IconButton(
            onPressed: onNotificationsTap,
            icon: const Icon(Icons.notifications_none),
          ),
        ],
      ),
    );
  }
}
