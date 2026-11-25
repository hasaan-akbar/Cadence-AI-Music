import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen displaying the tracks produced by the AI playlist generator.
class PlaylistGenerationResultScreen extends StatelessWidget {
  const PlaylistGenerationResultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Generated Playlist')),
      body: const AppEmptyState(
        title: 'Playlist Ready',
        subtitle: 'Generated tracks will appear here.',
      ),
    );
  }
}
