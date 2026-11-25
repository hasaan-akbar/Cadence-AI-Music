import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen listing all songs liked by the user.
class LikedSongsScreen extends StatelessWidget {
  const LikedSongsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Liked Songs')),
      body: const AppEmptyState(
        title: 'No Liked Songs Yet',
        icon: Icons.favorite_border,
      ),
    );
  }
}
