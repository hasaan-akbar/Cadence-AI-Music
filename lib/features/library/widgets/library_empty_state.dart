import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Empty state shown when the user's library has no saved content.
class LibraryEmptyState extends StatelessWidget {
  const LibraryEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppEmptyState(
      title: 'Your Library is Empty',
      subtitle: 'Save songs, albums, and playlists to access them quickly.',
    );
  }
}
