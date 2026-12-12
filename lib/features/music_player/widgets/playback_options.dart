import 'package:flutter/material.dart';

/// 4-column audio context quick action bar matching Stitch
/// `cadence_ai_now_playing_player` and `cadence_ai_full_player`
/// (Lyrics, EQ Studio, Queue with live badge, Share).
class PlaybackOptions extends StatelessWidget {
  const PlaybackOptions({
    super.key,
    this.queueCount = 0,
    this.onShuffleTap,
    this.onRepeatTap,
    this.onLyricsTap,
    this.onEqualizerTap,
    this.onQueueTap,
    this.onShareTap,
  });

  final int queueCount;
  final VoidCallback? onShuffleTap;
  final VoidCallback? onRepeatTap;
  final VoidCallback? onLyricsTap;
  final VoidCallback? onEqualizerTap;
  final VoidCallback? onQueueTap;
  final VoidCallback? onShareTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ActionCard(
            key: const Key('full_player_action_lyrics'),
            icon: Icons.lyrics_outlined,
            iconColor: const Color(0xFFD0BCFF),
            label: 'Lyrics',
            onTap: onLyricsTap,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ActionCard(
            key: const Key('full_player_action_eq'),
            icon: Icons.tune_rounded,
            iconColor: const Color(0xFFADC6FF),
            label: 'EQ Studio',
            onTap: onEqualizerTap,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ActionCard(
            key: const Key('full_player_action_queue'),
            icon: Icons.queue_music_rounded,
            iconColor: const Color(0xFFCBC3D7),
            label: 'Queue',
            badgeCount: queueCount > 0 ? queueCount : null,
            onTap: onQueueTap,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ActionCard(
            key: const Key('full_player_action_share'),
            icon: Icons.share_outlined,
            iconColor: const Color(0xFFCBC3D7),
            label: 'Share',
            onTap: onShareTap,
          ),
        ),
      ],
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    this.badgeCount,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final int? badgeCount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1F1F28),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, size: 21, color: iconColor),
                  if (badgeCount != null)
                    Positioned(
                      top: -5,
                      right: -13,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFA078FF),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badgeCount! > 99 ? '99+' : '$badgeCount',
                          style: const TextStyle(
                            color: Color(0xFF340080),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFE4E1EE),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
