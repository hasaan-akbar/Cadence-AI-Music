import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen listing albums saved to the user's library.
class SavedAlbumsScreen extends StatelessWidget {
  const SavedAlbumsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saved Albums')),
      body: const AppEmptyState(
        title: 'No Saved Albums',
        icon: Icons.album_outlined,
      ),
    );
  }
}
