import 'package:flutter/material.dart';

/// Selector for choosing audio streaming or download bitrate quality.
class AudioQualitySelector extends StatelessWidget {
  const AudioQualitySelector({
    super.key,
    required this.selectedQuality,
    this.onChanged,
  });

  final String selectedQuality;
  final ValueChanged<String?>? onChanged;

  static const List<String> qualities = ['Low', 'Normal', 'High', 'Lossless'];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: qualities
          .map(
            (q) => ListTile(
              title: Text(q),
              leading: Icon(
                q == selectedQuality
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              onTap: () => onChanged?.call(q),
            ),
          )
          .toList(),
    );
  }
}
