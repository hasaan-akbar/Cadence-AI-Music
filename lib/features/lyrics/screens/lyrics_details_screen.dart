import 'package:flutter/material.dart';

import '../widgets/lyrics_sync_indicator.dart';

/// Screen displaying lyric credits, versions, and language metadata.
class LyricsDetailsScreen extends StatelessWidget {
  const LyricsDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lyrics Details')),
      body: const Center(child: LyricsSyncIndicator()),
    );
  }
}
