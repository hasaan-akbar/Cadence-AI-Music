import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Card allowing level adjustment for an audio stem weight in AI Studio.
class StemControlCard extends StatelessWidget {
  const StemControlCard({
    super.key,
    required this.stemName,
    required this.volume,
    this.icon = Icons.graphic_eq_rounded,
    this.accentColor = const Color(0xFFD0BCFF),
    this.onVolumeChanged,
  });

  final String stemName;
  final double volume;
  final IconData icon;
  final Color accentColor;
  final ValueChanged<double>? onVolumeChanged;

  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _textPrimary = Color(0xFFE4E1EE);

  @override
  Widget build(BuildContext context) {
    final clamped = volume.clamp(0.0, 1.0);
    final percent = (clamped * 100).round();

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  stemName,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    color: _textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '$percent%',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: accentColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              activeTrackColor: accentColor,
              inactiveTrackColor: _surfaceVariant,
              thumbColor: accentColor,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(value: clamped, onChanged: onVolumeChanged),
          ),
        ],
      ),
    );
  }
}
