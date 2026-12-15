import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import 'bpm_selector.dart';
import 'stem_control_card.dart';

/// Control panel for configuring Cadence AI Studio synthesis parameters:
/// tempo (BPM), musical key/scale, output duration, coherence, and stem mix
/// weights (SRS Screen 04 & Screen 45).
class SynthesisParameterPanel extends StatelessWidget {
  const SynthesisParameterPanel({
    super.key,
    this.bpm = 120,
    this.musicalKey = 'C Minor',
    this.supportedKeys = const <String>[
      'C Minor',
      'A Minor',
      'D Minor',
      'F# Minor',
      'G Major',
      'C Major',
    ],
    this.durationSeconds = 60,
    this.coherence = 75,
    this.vocalsVolume = 1.0,
    this.drumsVolume = 1.0,
    this.bassVolume = 1.0,
    this.otherVolume = 1.0,
    this.showStemWeights = false,
    this.onBpmChanged,
    this.onKeyChanged,
    this.onDurationChanged,
    this.onCoherenceChanged,
    this.onStemVolumeChanged,
  });

  final int bpm;
  final String musicalKey;
  final List<String> supportedKeys;
  final int durationSeconds;
  final int coherence;
  final double vocalsVolume;
  final double drumsVolume;
  final double bassVolume;
  final double otherVolume;
  final bool showStemWeights;
  final ValueChanged<int>? onBpmChanged;
  final ValueChanged<String>? onKeyChanged;
  final ValueChanged<int>? onDurationChanged;
  final ValueChanged<int>? onCoherenceChanged;
  final void Function(String stem, double value)? onStemVolumeChanged;

  static const List<int> _durationPresets = <int>[30, 60, 120, 180];

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor.withValues(alpha: 0.8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BpmSelector(bpm: bpm, onChanged: onBpmChanged),
          const SizedBox(height: 10),
          const Text(
            'Key & Scale',
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              color: _textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: supportedKeys
                .map((keyLabel) {
                  final selected = musicalKey == keyLabel;
                  return Material(
                    color: selected ? _primaryViolet : _surfaceLow,
                    borderRadius: BorderRadius.circular(999),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: Key('studio_key_$keyLabel'),
                      onTap: onKeyChanged != null
                          ? () => onKeyChanged!(keyLabel)
                          : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: selected ? _primaryViolet : _borderColor,
                          ),
                        ),
                        child: Text(
                          keyLabel,
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            color: selected ? _onPrimary : _textPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  );
                })
                .toList(growable: false),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text(
                'Target Duration',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Wrap(
                spacing: 6,
                children: _durationPresets
                    .map((sec) {
                      final selected = durationSeconds == sec;
                      final label = sec >= 60 ? '${sec ~/ 60}m' : '${sec}s';
                      return Material(
                        color: selected ? _secondaryBlue : _surfaceLow,
                        borderRadius: BorderRadius.circular(8),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('studio_duration_$sec'),
                          onTap: onDurationChanged != null
                              ? () => onDurationChanged!(sec)
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontFamily: AppFonts.interactive,
                                color: selected
                                    ? const Color(0xFF002E6A)
                                    : _textPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Prompt Adherence',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${coherence.clamp(0, 100)}%',
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _secondaryBlue,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: _secondaryBlue,
              inactiveTrackColor: _surfaceVariant,
              thumbColor: _secondaryBlue,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
            ),
            child: Slider(
              key: const Key('studio_coherence_slider'),
              value: coherence.clamp(0, 100).toDouble(),
              min: 0,
              max: 100,
              divisions: 20,
              onChanged: onCoherenceChanged != null
                  ? (v) => onCoherenceChanged!(v.round())
                  : null,
            ),
          ),
          if (showStemWeights) ...[
            const SizedBox(height: 8),
            const Text(
              'Stem Mix Weights',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                color: _textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            StemControlCard(
              stemName: 'Vocals',
              volume: vocalsVolume,
              icon: Icons.mic_rounded,
              accentColor: _primaryViolet,
              onVolumeChanged: onStemVolumeChanged != null
                  ? (v) => onStemVolumeChanged!('vocals', v)
                  : null,
            ),
            const SizedBox(height: 6),
            StemControlCard(
              stemName: 'Drums & Percussion',
              volume: drumsVolume,
              icon: Icons.album_rounded,
              accentColor: _secondaryBlue,
              onVolumeChanged: onStemVolumeChanged != null
                  ? (v) => onStemVolumeChanged!('drums', v)
                  : null,
            ),
            const SizedBox(height: 6),
            StemControlCard(
              stemName: 'Bass & Low-End',
              volume: bassVolume,
              icon: Icons.graphic_eq_rounded,
              accentColor: _tertiaryGreen,
              onVolumeChanged: onStemVolumeChanged != null
                  ? (v) => onStemVolumeChanged!('bass', v)
                  : null,
            ),
            const SizedBox(height: 6),
            StemControlCard(
              stemName: 'Synths & Instruments',
              volume: otherVolume,
              icon: Icons.piano_rounded,
              accentColor: _primaryViolet,
              onVolumeChanged: onStemVolumeChanged != null
                  ? (v) => onStemVolumeChanged!('other', v)
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}
