import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_text_field.dart';

/// Screen for creating a new playlist.
class CreatePlaylistScreen extends StatelessWidget {
  const CreatePlaylistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Playlist')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: AppTextField(labelText: 'Playlist Name'),
      ),
    );
  }
}
