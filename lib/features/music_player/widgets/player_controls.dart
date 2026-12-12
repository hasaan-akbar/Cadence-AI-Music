import 'package:flutter/material.dart';

import '../../../shared/enums/repeat_mode.dart';

/// Primary 5-button playback transport deck matching Stitch
/// `cadence_ai_now_playing_player` and `cadence_ai_full_player`
/// (Shuffle, Previous, 72px Hero Play/Pause, Next, Repeat).
class PlayerControls extends StatelessWidget {
  const PlayerControls({
    super.key,
    this.isPlaying = false,
    this.isLoading = false,
    this.isShuffleEnabled = false,
    this.repeatMode = PlayerRepeatMode.off,
    this.onShuffleTap,
    this.onPrevious,
    this.onPlayPause,
    this.onNext,
    this.onRepeatTap,
  });

  final bool isPlaying;
  final bool isLoading;
  final bool isShuffleEnabled;
  final PlayerRepeatMode repeatMode;
  final VoidCallback? onShuffleTap;
  final VoidCallback? onPrevious;
  final VoidCallback? onPlayPause;
  final VoidCallback? onNext;
  final VoidCallback? onRepeatTap;

  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryGlow = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    final repeatActive = repeatMode != PlayerRepeatMode.off;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _ModeIconButton(
          key: const Key('full_player_shuffle_button'),
          icon: Icons.shuffle_rounded,
          tooltip: isShuffleEnabled ? 'Shuffle On' : 'Shuffle Off',
          active: isShuffleEnabled,
          onPressed: onShuffleTap,
        ),
        IconButton(
          key: const Key('full_player_previous_button'),
          tooltip: 'Previous track',
          onPressed: onPrevious,
          iconSize: 34,
          color: _textPrimary,
          disabledColor: _textSecondary.withValues(alpha: 0.35),
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: _primaryGlow.withValues(alpha: 0.42),
                blurRadius: 24,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: _primaryViolet,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('full_player_play_pause_button'),
              onTap: onPlayPause,
              child: Center(
                child: isLoading
                    ? const SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.8,
                          color: _onPrimary,
                        ),
                      )
                    : Icon(
                        isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 38,
                        color: _onPrimary,
                      ),
              ),
            ),
          ),
        ),
        IconButton(
          key: const Key('full_player_next_button'),
          tooltip: 'Next track',
          onPressed: onNext,
          iconSize: 34,
          color: _textPrimary,
          disabledColor: _textSecondary.withValues(alpha: 0.35),
          icon: const Icon(Icons.skip_next_rounded),
        ),
        _ModeIconButton(
          key: const Key('full_player_repeat_button'),
          icon: repeatMode == PlayerRepeatMode.one
              ? Icons.repeat_one_rounded
              : Icons.repeat_rounded,
          tooltip: repeatMode.label,
          active: repeatActive,
          onPressed: onRepeatTap,
        ),
      ],
    );
  }
}

class _ModeIconButton extends StatelessWidget {
  const _ModeIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.active,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onPressed,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                icon,
                size: 24,
                color: active
                    ? const Color(0xFFD0BCFF)
                    : const Color(0xFFCBC3D7),
              ),
              if (active)
                Positioned(
                  bottom: 6,
                  child: Container(
                    width: 4.5,
                    height: 4.5,
                    decoration: const BoxDecoration(
                      color: Color(0xFFD0BCFF),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
