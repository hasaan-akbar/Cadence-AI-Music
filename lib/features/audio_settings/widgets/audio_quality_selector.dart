import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../models/audio_settings_model.dart';

/// 4-tier audio quality selector matching Stitch
/// `cadence_ai_audio_settings_lossless_engine` and SRS FR-AUDIO-01
/// (clearly labeling the default `High Fidelity` quality tier).
class AudioQualitySelector extends StatelessWidget {
  const AudioQualitySelector({
    super.key,
    required this.selectedQuality,
    this.onChanged,
    this.onTierSelected,
    this.enabled = true,
    this.keyPrefix = 'audio_quality',
  });

  final String selectedQuality;
  final ValueChanged<String?>? onChanged;
  final ValueChanged<AudioQualityTier>? onTierSelected;
  final bool enabled;
  final String keyPrefix;

  static const List<String> qualities = <String>[
    'standard',
    'high',
    'lossless',
    'hires',
  ];

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHighest = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _warningAmber = Color(0xFFFFD166);

  @override
  Widget build(BuildContext context) {
    final activeTier = AudioQualityTier.fromRaw(selectedQuality);

    return Column(
      children: [
        for (var i = 0; i < AudioQualityTier.values.length; i++) ...[
          _buildTierTile(AudioQualityTier.values[i], activeTier),
          if (i < AudioQualityTier.values.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildTierTile(AudioQualityTier tier, AudioQualityTier activeTier) {
    final selected = tier == activeTier;
    final isDefaultTier = tier == AudioQualityTier.high;

    return Material(
      color: selected ? _surfaceHighest : _surfaceContainer,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('${keyPrefix}_${tier.apiValue}'),
        onTap: enabled
            ? () {
                onTierSelected?.call(tier);
                onChanged?.call(tier.apiValue);
              }
            : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? _primaryViolet.withValues(alpha: 0.6)
                  : _borderColor,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 20,
                color: selected ? _primaryViolet : _textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            tier.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.primary,
                              fontSize: 14,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: _textPrimary,
                            ),
                          ),
                        ),
                        if (isDefaultTier) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _primaryViolet.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'DEFAULT',
                              style: TextStyle(
                                fontFamily: AppFonts.interactive,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: _primaryViolet,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tier.specSubtitle,
                      style: const TextStyle(
                        fontFamily: AppFonts.primary,
                        fontSize: 12,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: _primaryViolet,
                )
              else if (tier == AudioQualityTier.hires)
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 19,
                  color: _warningAmber,
                )
              else
                Text(
                  tier.shortTag,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: _textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
