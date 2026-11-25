import 'package:flutter/material.dart';

import '../widgets/lyrics_edit_toolbar.dart';

/// Screen for editing and synchronizing track lyrics.
class LyricsEditorScreen extends StatelessWidget {
  const LyricsEditorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lyrics Editor')),
      body: const Column(
        children: [
          LyricsEditToolbar(),
          Expanded(child: Center(child: Text('Lyrics Editor Workspace'))),
        ],
      ),
    );
  }
}
