import 'package:flutter/material.dart';

import '../widgets/playlist_cover.dart';

/// Screen showing tracks and metadata for a single playlist.
class PlaylistDetailsScreen extends StatelessWidget {
  const PlaylistDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Playlist Details')),
      body: const Center(child: PlaylistCover()),
    );
  }
}
