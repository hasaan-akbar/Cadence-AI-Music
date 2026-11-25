import 'package:flutter/material.dart';

import '../widgets/library_empty_state.dart';

/// Overview screen for the user's saved music collection.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your Library')),
      body: const LibraryEmptyState(),
    );
  }
}
