import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Target duration & track-count preset selector matching Stitch
/// `cadence_ai_ai_playlist_generator` (`30 Mins`, `1 Hour`, `2 Hours`) with a
/// fine-tune duration slider (`10–180 min`).
class PlaylistDurationSelector extends StatelessWidget {
  const PlaylistDurationSelector({
    super.key,
    required this.minutes,
    this.targetTrackCount,
    this.onPresetSelected,
    this.onChanged,
    this.enabled = true,
  });

  final int minutes;
  final int? targetTrackCount;
  final void Function(int minutes, int trackCount)? onPresetSelected;
  final ValueChanged<int>? onChanged;
  final bool enabled;

  static const List<({String label, int minutes, int tracks})> presets =
      <({String label, int minutes, int tracks})>[
        (label: '30 Mins', minutes: 30, tracks: 8),
        (label: '1 Hour', minutes: 60, tracks: 16),
        (label: '2 Hours', minutes: 120, tracks: 32),
      ];

  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _outline = Color(0xFF958EA0);

  @override
  Widget build(BuildContext context) {
    final resolvedTracks =
        targetTrackCount ?? (minutes / 3.75).round().clamp(3, 40);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Target Architecture',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
            ),
            Text(
              '$minutes min • ~$resolvedTracks tracks',
              style: const TextStyle(
                fontFamily: AppFonts.interactive,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _secondaryBlue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: _surfaceLowest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _borderColor),
          ),
          child: Row(
            children: presets
                .map((preset) {
                  final isSelected = minutes == preset.minutes;
                  return Expanded(
                    child: Material(
                      color: isSelected
                          ? _primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: Key('ai_playlist_duration_${preset.minutes}'),
                        onTap: enabled
                            ? () {
                                if (onPresetSelected != null) {
                                  onPresetSelected!(
                                    preset.minutes,
                                    preset.tracks,
                                  );
                                } else {
                                  onChanged?.call(preset.minutes);
                                }
                              }
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Column(
                            children: [
                              Text(
                                preset.label,
                                style: TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  fontSize: 11.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: isSelected ? _onPrimary : _textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${preset.tracks} tracks',
                                style: TextStyle(
                                  fontFamily: AppFonts.interactive,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: isSelected
                                      ? _onPrimary.withValues(alpha: 0.82)
                                      : _outline,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                })
                .toList(growable: false),
          ),
        ),
        const SizedBox(height: 4),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3.5,
            activeTrackColor: _primaryViolet,
            inactiveTrackColor: _surfaceLowest,
            thumbColor: _textPrimary,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
          ),
          child: Slider(
            key: const Key('ai_playlist_duration_slider'),
            value: minutes.clamp(10, 180).toDouble(),
            min: 10,
            max: 180,
            divisions: 17,
            label: '$minutes min',
            onChanged: enabled && onChanged != null
                ? (v) => onChanged!(v.round())
                : null,
          ),
        ),
      ],
    );
  }
}
