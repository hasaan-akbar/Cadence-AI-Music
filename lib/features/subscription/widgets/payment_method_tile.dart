import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Stitch-styled selectable payment method card used on [CheckoutScreen]
/// (`cadence_ai_checkout_and_payment`, `DESIGN.md`, SRS Screen 09).
class PaymentMethodTile extends StatelessWidget {
  const PaymentMethodTile({
    super.key,
    required this.title,
    this.subtitle,
    this.badge,
    this.statusLabel,
    this.icon = Icons.payment_rounded,
    this.isSelected = false,
    this.footer,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? badge;
  final String? statusLabel;
  final IconData icon;
  final bool isSelected;
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : theme.colorScheme.surface;
    final activeColor = isDark ? const Color(0xFFD0BCFF) : AppColors.primary;
    final borderColor = isSelected
        ? activeColor.withValues(alpha: 0.75)
        : (isDark ? const Color(0xFF2C2B3B) : theme.colorScheme.outlineVariant);
    final iconBg = isSelected
        ? activeColor.withValues(alpha: isDark ? 0.18 : 0.14)
        : (isDark
              ? const Color(0xFF292933)
              : theme.colorScheme.surfaceContainerHighest);
    final secondaryColor = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor, width: isSelected ? 1.4 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 21, color: activeColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            if (badge != null &&
                                badge!.trim().isNotEmpty) ...<Widget>[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: activeColor.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  badge!,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: activeColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (subtitle != null &&
                            subtitle!.trim().isNotEmpty) ...<Widget>[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: secondaryColor,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        if (statusLabel != null &&
                            statusLabel!.trim().isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(
                            statusLabel!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.warning,
                              fontWeight: FontWeight.w600,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isSelected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 22,
                    color: isSelected
                        ? activeColor
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              if (footer != null) ...<Widget>[
                const SizedBox(height: 12),
                footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
