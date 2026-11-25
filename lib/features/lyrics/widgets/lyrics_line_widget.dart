import 'package:flutter/material.dart';

import '../models/lyrics_line_model.dart';

/// Renders an individual lyric line with active-state styling.
class LyricsLineWidget extends StatelessWidget {
  const LyricsLineWidget({
    super.key,
    required this.line,
    this.isActive = false,
    this.onTap,
  });

  final LyricsLineModel line;
  final bool isActive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      title: Text(
        line.text,
        style: isActive
            ? Theme.of(context).textTheme.titleLarge
            : Theme.of(context).textTheme.bodyMedium,
      ),
      subtitle: line.translation != null ? Text(line.translation!) : null,
    );
  }
}
