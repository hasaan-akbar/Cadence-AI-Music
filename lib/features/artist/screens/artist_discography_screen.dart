import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen listing all albums and singles by an artist.
class ArtistDiscographyScreen extends StatelessWidget {
  const ArtistDiscographyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Discography')),
      body: const AppEmptyState(title: 'No releases found.'),
    );
  }
}
