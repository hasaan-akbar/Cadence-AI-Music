import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Vertical frequency band fader for the Cadence AI Equalizer matching Stitch
/// `cadence_ai_equalizer_dsp_tuning` and `DESIGN.md`.
///
/// Supports real-time DSP updates via [onChanged] and debounced backend
/// persistence via [onChangeEnd], and disables interaction cleanly when
/// hardware equalization is unsupported or bypassed.
class EqualizerSlider extends StatelessWidget {
  const EqualizerSlider({
    super.key,
    required this.frequencyLabel,
    required this.gainDb,
    this.minDb = -12.0,
    this.maxDb = 12.0,
    this.enabled = true,
    this.accentColor,
    this.sliderKey,
    this.onChanged,
    this.onChangeEnd,
  });

  final String frequencyLabel;
  final double gainDb;
  final double minDb;
  final double maxDb;
  final bool enabled;
  final Color? accentColor;
  final Key? sliderKey;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  static const Color _surfaceHighest = Color(0xFF34343E);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  @override
  Widget build(BuildContext context) {
    final safeMin = minDb < maxDb ? minDb : -12.0;
    final safeMax = maxDb > safeMin ? maxDb : 12.0;
    final clamped = gainDb.clamp(safeMin, safeMax);

    final Color activeColor = !enabled
        ? _outline
        : (accentColor ??
              (clamped > 0.05
                  ? _primaryViolet
                  : (clamped < -0.05 ? _secondaryBlue : _textSecondary)));

    final formattedGain = clamped > 0.05
        ? '+${clamped.toStringAsFixed(1)}'
        : clamped.toStringAsFixed(1);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formattedGain,
          style: TextStyle(
            fontFamily: AppFonts.interactive,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: activeColor,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 152,
          width: 44,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 0 dB center reference hairline
              Container(width: 20, height: 1, color: const Color(0xFF494454)),
              RotatedBox(
                quarterTurns: -1,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 5,
                    activeTrackColor: activeColor,
                    inactiveTrackColor: _surfaceHighest,
                    disabledActiveTrackColor: _outline.withValues(alpha: 0.4),
                    disabledInactiveTrackColor: _surfaceHighest.withValues(
                      alpha: 0.6,
                    ),
                    thumbColor: enabled ? activeColor : _outline,
                    disabledThumbColor: _outline,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 8,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 15,
                    ),
                  ),
                  child: Slider(
                    key: sliderKey,
                    value: clamped,
                    min: safeMin,
                    max: safeMax,
                    divisions: ((safeMax - safeMin) * 2).round().clamp(1, 96),
                    label: '$formattedGain dB',
                    onChanged: enabled ? onChanged : null,
                    onChangeEnd: enabled ? onChangeEnd : null,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          frequencyLabel,
          style: const TextStyle(
            fontFamily: AppFonts.interactive,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _textSecondary,
          ),
        ),
      ],
    );
  }
}
