import 'package:flutter/material.dart';

/// Action row for shuffle, repeat, lyrics, and queue shortcuts.
class PlaybackOptions extends StatelessWidget {
  const PlaybackOptions({
    super.key,
    this.onShuffleTap,
    this.onRepeatTap,
    this.onLyricsTap,
    this.onQueueTap,
  });

  final VoidCallback? onShuffleTap;
  final VoidCallback? onRepeatTap;
  final VoidCallback? onLyricsTap;
  final VoidCallback? onQueueTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(onPressed: onShuffleTap, icon: const Icon(Icons.shuffle)),
        IconButton(onPressed: onRepeatTap, icon: const Icon(Icons.repeat)),
        IconButton(
          onPressed: onLyricsTap,
          icon: const Icon(Icons.lyrics_outlined),
        ),
        IconButton(onPressed: onQueueTap, icon: const Icon(Icons.queue_music)),
      ],
    );
  }
}
