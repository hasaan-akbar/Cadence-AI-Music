import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Displays the current playback queue and upcoming tracks.
class PlayingQueueScreen extends StatelessWidget {
  const PlayingQueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Playing Queue')),
      body: const AppEmptyState(
        title: 'Queue is Empty',
        subtitle: 'Add songs to your queue to see them here.',
      ),
    );
  }
}
