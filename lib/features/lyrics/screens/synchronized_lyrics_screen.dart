import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen displaying time-synchronized scrolling lyrics.
class SynchronizedLyricsScreen extends StatelessWidget {
  const SynchronizedLyricsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lyrics')),
      body: const AppEmptyState(
        title: 'No Lyrics Loaded',
        subtitle:
            'Play a track with available lyrics to view synchronized lines.',
      ),
    );
  }
}
