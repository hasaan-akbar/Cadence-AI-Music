import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';

/// Filter pill representing a discovery category or mood on the Home screen.
class MusicCategoryCard extends StatelessWidget {
  const MusicCategoryCard({
    super.key,
    required this.title,
    this.isSelected = false,
    this.leadingIcon,
    this.onTap,
  });

  final String title;
  final bool isSelected;
  final IconData? leadingIcon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isSelected
        ? const Color(0xFFA078FF)
        : (isDark ? const Color(0xFF292933) : AppColors.cardLight);
    final fg = isSelected
        ? const Color(0xFF3C0091)
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leadingIcon != null) ...[
                Icon(
                  leadingIcon,
                  size: 15,
                  color: isSelected
                      ? const Color(0xFF3C0091)
                      : const Color(0xFFD0BCFF),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                title,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: fg,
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
