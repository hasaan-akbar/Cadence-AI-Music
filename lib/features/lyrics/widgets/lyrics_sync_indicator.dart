import 'package:flutter/material.dart';

/// Compact badge indicating live synchronized, estimated synchronized, or
/// plain unsynchronized lyrics display (SRS FR-LYR-10, Stage 10.7).
class LyricsSyncIndicator extends StatelessWidget {
  const LyricsSyncIndicator({
    super.key,
    this.isSynced = false,
    this.isEstimated = false,
  });

  final bool isSynced;
  final bool isEstimated;

  @override
  Widget build(BuildContext context) {
    final String label;
    final IconData icon;
    final Color accentColor;

    if (isSynced && isEstimated) {
      label = 'Estimated sync';
      icon = Icons.schedule_rounded;
      accentColor = const Color(0xFFADC6FF);
    } else if (isSynced) {
      label = 'Synced';
      icon = Icons.graphic_eq_rounded;
      accentColor = const Color(0xFFD0BCFF);
    } else {
      label = 'Timing unavailable';
      icon = Icons.notes_rounded;
      accentColor = const Color(0xFF958EA0);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1F1F28),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isSynced
              ? accentColor.withValues(alpha: 0.40)
              : const Color(0xFF494454),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: accentColor),
          const SizedBox(width: 5),
          Text(
            label,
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
