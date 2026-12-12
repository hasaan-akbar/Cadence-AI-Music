import 'package:flutter/material.dart';

/// Volume slider and mute toggle wired directly to the audio engine
/// (SRS FR-PLAY-08).
class VolumeControl extends StatelessWidget {
  const VolumeControl({
    super.key,
    required this.volume,
    this.isMuted = false,
    this.onChanged,
    this.onToggleMute,
  });

  final double volume;
  final bool isMuted;
  final ValueChanged<double>? onChanged;
  final VoidCallback? onToggleMute;

  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    final effective = isMuted ? 0.0 : volume.clamp(0.0, 1.0);
    final IconData icon;
    if (effective == 0.0) {
      icon = Icons.volume_off_rounded;
    } else if (effective < 0.5) {
      icon = Icons.volume_down_rounded;
    } else {
      icon = Icons.volume_up_rounded;
    }

    return Row(
      children: [
        IconButton(
          key: const Key('full_player_mute_button'),
          tooltip: isMuted || effective == 0.0 ? 'Unmute' : 'Mute',
          visualDensity: VisualDensity.compact,
          onPressed: onToggleMute,
          icon: Icon(
            icon,
            size: 20,
            color: effective == 0.0 ? const Color(0xFFFFB4AB) : _textSecondary,
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              activeTrackColor: _primaryViolet,
              inactiveTrackColor: const Color(0xFF34343E),
              thumbColor: _primaryViolet,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              key: const Key('full_player_volume_slider'),
              value: effective,
              min: 0.0,
              max: 1.0,
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 38,
          child: Text(
            '${(effective * 100).round()}%',
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: _textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
