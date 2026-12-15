import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Reusable Stitch-styled row item inside Cadence AI settings screens.
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leadingIcon,
    this.trailing,
    this.badgeText,
    this.badgeColor,
    this.showChevron = true,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final IconData? leadingIcon;
  final Widget? trailing;
  final String? badgeText;
  final Color? badgeColor;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final iconBg = isDark
        ? const Color(0xFF292933)
        : theme.colorScheme.surfaceContainerHighest;
    final iconColor = isDark ? const Color(0xFFD0BCFF) : AppColors.primary;
    final subtitleColor = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;
    final chevronColor = isDark
        ? const Color(0xFF958EA0)
        : theme.colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: <Widget>[
            if (leadingIcon != null) ...<Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(leadingIcon, size: 19, color: iconColor),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  if (subtitle != null &&
                      subtitle!.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: subtitleColor,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (badgeText != null && badgeText!.trim().isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF34343E)
                      : theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badgeText!.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color:
                        badgeColor ??
                        (isDark
                            ? const Color(0xFFADC6FF)
                            : theme.colorScheme.onSecondaryContainer),
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
            if (trailing != null) ...<Widget>[
              const SizedBox(width: 8),
              trailing!,
            ] else if (showChevron) ...<Widget>[
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 20, color: chevronColor),
            ],
          ],
        ),
      ),
    );
  }
}
