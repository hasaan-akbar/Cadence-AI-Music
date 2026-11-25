import 'package:flutter/material.dart';

/// Primary transport controls (previous, play/pause, next).
class PlayerControls extends StatelessWidget {
  const PlayerControls({
    super.key,
    this.isPlaying = false,
    this.onPrevious,
    this.onPlayPause,
    this.onNext,
  });

  final bool isPlaying;
  final VoidCallback? onPrevious;
  final VoidCallback? onPlayPause;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          onPressed: onPrevious,
          icon: const Icon(Icons.skip_previous),
        ),
        IconButton(
          onPressed: onPlayPause,
          iconSize: 48,
          icon: Icon(isPlaying ? Icons.pause_circle : Icons.play_circle),
        ),
        IconButton(onPressed: onNext, icon: const Icon(Icons.skip_next)),
      ],
    );
  }
}
