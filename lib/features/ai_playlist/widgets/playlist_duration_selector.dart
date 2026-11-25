import 'package:flutter/material.dart';

/// Slider for selecting the target duration of an AI-generated playlist.
class PlaylistDurationSelector extends StatelessWidget {
  const PlaylistDurationSelector({
    super.key,
    required this.minutes,
    this.onChanged,
  });

  final int minutes;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Target Duration: $minutes min'),
        Slider(
          value: minutes.clamp(10, 120).toDouble(),
          min: 10,
          max: 120,
          divisions: 11,
          onChanged: onChanged != null ? (v) => onChanged!(v.round()) : null,
        ),
      ],
    );
  }
}
