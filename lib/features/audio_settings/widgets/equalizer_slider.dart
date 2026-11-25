import 'package:flutter/material.dart';

/// Vertical frequency band slider for the audio equalizer.
class EqualizerSlider extends StatelessWidget {
  const EqualizerSlider({
    super.key,
    required this.frequencyLabel,
    required this.gainDb,
    this.onChanged,
  });

  final String frequencyLabel;
  final double gainDb;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${gainDb.toStringAsFixed(1)} dB'),
        RotatedBox(
          quarterTurns: -1,
          child: Slider(
            value: gainDb.clamp(-12.0, 12.0),
            min: -12.0,
            max: 12.0,
            onChanged: onChanged,
          ),
        ),
        Text(frequencyLabel),
      ],
    );
  }
}
