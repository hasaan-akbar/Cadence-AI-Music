import 'package:flutter/material.dart';

/// Slider widget for selecting tempo in Beats Per Minute (BPM).
class BpmSelector extends StatelessWidget {
  const BpmSelector({super.key, required this.bpm, this.onChanged});

  final int bpm;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tempo: $bpm BPM'),
        Slider(
          value: bpm.clamp(60, 200).toDouble(),
          min: 60,
          max: 200,
          onChanged: onChanged != null ? (v) => onChanged!(v.round()) : null,
        ),
      ],
    );
  }
}
