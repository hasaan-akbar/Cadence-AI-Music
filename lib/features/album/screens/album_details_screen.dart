import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen displaying album artwork, release metadata, and tracklist.
class AlbumDetailsScreen extends StatelessWidget {
  const AlbumDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Album Details')),
      body: const AppEmptyState(
        title: 'Album Tracklist',
        icon: Icons.album_outlined,
      ),
    );
  }
}
