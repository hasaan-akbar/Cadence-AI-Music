import 'package:flutter/material.dart';

/// Highlights a synchronized lyric segment.
class LyricsHighlight extends StatelessWidget {
  const LyricsHighlight({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.headlineMedium
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    );
  }
}
