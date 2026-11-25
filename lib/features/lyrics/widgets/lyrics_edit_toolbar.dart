import 'package:flutter/material.dart';

/// Toolbar with timestamp stamping and undo actions for lyric editing.
class LyricsEditToolbar extends StatelessWidget {
  const LyricsEditToolbar({super.key, this.onStampTimestamp, this.onSave});

  final VoidCallback? onStampTimestamp;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        IconButton(
          onPressed: onStampTimestamp,
          icon: const Icon(Icons.timer_outlined),
        ),
        IconButton(onPressed: onSave, icon: const Icon(Icons.check)),
      ],
    );
  }
}
