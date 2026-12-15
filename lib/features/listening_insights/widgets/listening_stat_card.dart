import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_text_styles.dart';

/// Dark bento metric tile displaying a single real listening statistic, matching
/// Stitch `cadence_ai_listening_insights` and `DESIGN.md`.
class ListeningStatCard extends StatelessWidget {
  const ListeningStatCard({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.caption,
    this.progress,
    this.accentColor = const Color(0xFFD0BCFF),
  });

  final String label;
  final String value;
  final String? unit;
  final String? caption;
  final double? progress;
  final Color accentColor;

  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.labelSmall.copyWith(
              color: _textSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.headlineSmall.copyWith(
                    fontFamily: AppFonts.display,
                    color: accentColor,
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (unit != null && unit!.trim().isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  unit!,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: accentColor.withValues(alpha: 0.8),
                    fontSize: 10,
                  ),
                ),
              ],
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress!.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: _surfaceLowest,
                valueColor: AlwaysStoppedAnimation<Color>(accentColor),
              ),
            ),
          ] else if (caption != null && caption!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodySmall.copyWith(
                color: _textSecondary,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
