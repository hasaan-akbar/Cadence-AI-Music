import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Slider widget for selecting AI Studio target tempo in Beats Per Minute (BPM).
class BpmSelector extends StatelessWidget {
  const BpmSelector({super.key, required this.bpm, this.onChanged});

  final int bpm;
  final ValueChanged<int>? onChanged;

  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    final clamped = bpm.clamp(60, 200);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Target Tempo',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                color: _textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              '$clamped BPM',
              key: const Key('studio_bpm_value'),
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                color: _primaryViolet,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: _primaryViolet,
            inactiveTrackColor: _surfaceVariant,
            thumbColor: _textPrimary,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
          ),
          child: Slider(
            key: const Key('studio_bpm_slider'),
            value: clamped.toDouble(),
            min: 60,
            max: 200,
            divisions: 28,
            onChanged: onChanged != null ? (v) => onChanged!(v.round()) : null,
          ),
        ),
      ],
    );
  }
}
