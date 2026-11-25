import 'package:flutter/material.dart';

/// Slider widget for adjusting playback volume.
class VolumeControl extends StatelessWidget {
  const VolumeControl({super.key, required this.volume, this.onChanged});

  final double volume;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.volume_down),
        Expanded(
          child: Slider(value: volume.clamp(0.0, 1.0), onChanged: onChanged),
        ),
        const Icon(Icons.volume_up),
      ],
    );
  }
}
