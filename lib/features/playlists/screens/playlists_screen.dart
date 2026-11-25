import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen displaying all user and saved playlists.
class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Playlists')),
      body: const AppEmptyState(
        title: 'No Playlists Created',
        subtitle: 'Create a custom playlist or generate one with Cadence AI.',
      ),
    );
  }
}
