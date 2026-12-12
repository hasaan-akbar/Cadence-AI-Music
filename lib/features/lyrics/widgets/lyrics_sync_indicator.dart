import 'package:flutter/material.dart';

/// Compact badge indicating synchronized vs static lyrics display (SRS FR-LYR-10).
class LyricsSyncIndicator extends StatelessWidget {
  const LyricsSyncIndicator({super.key, this.isSynced = false});

  final bool isSynced;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1F1F28),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isSynced
              ? const Color(0xFFD0BCFF).withValues(alpha: 0.35)
              : const Color(0xFF494454),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSynced ? Icons.graphic_eq_rounded : Icons.article_outlined,
            size: 13,
            color: isSynced ? const Color(0xFFD0BCFF) : const Color(0xFFCBC3D7),
          ),
          const SizedBox(width: 5),
          Text(
            isSynced ? 'Synced Lyrics' : 'Static Lyrics',
            style: TextStyle(
              color: isSynced
                  ? const Color(0xFFE4E1EE)
                  : const Color(0xFFCBC3D7),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
