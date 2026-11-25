import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/playlist_generation_options.dart';

/// Screen where users configure and trigger AI playlist generation.
class AiPlaylistGeneratorScreen extends StatelessWidget {
  const AiPlaylistGeneratorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI Playlist Generator')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: PlaylistGenerationOptions(),
      ),
    );
  }
}
