import 'package:flutter/material.dart';

/// Card allowing level adjustment for an isolated audio stem.
class StemControlCard extends StatelessWidget {
  const StemControlCard({
    super.key,
    required this.stemName,
    required this.volume,
    this.onVolumeChanged,
  });

  final String stemName;
  final double volume;
  final ValueChanged<double>? onVolumeChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(stemName),
        subtitle: Slider(
          value: volume.clamp(0.0, 1.0),
          onChanged: onVolumeChanged,
        ),
      ),
    );
  }
}
