import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/cadence_logo_widget.dart';

/// Header block for authentication screens. Left-aligned card by default;
/// [centered] shows an emblem icon above centered text.
class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon,
    this.centered = false,
    this.showLogo = false,
  });

  final String title;
  final String subtitle;
  final IconData? icon;
  final bool centered;
  final bool showLogo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final align = centered ? TextAlign.center : TextAlign.start;
    final texts = Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.headlineMedium, textAlign: align),
        const SizedBox(height: AppDimensions.xs),
        Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: align,
        ),
      ],
    );

    if (!centered) {
      return Card(
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.md),
            child: texts,
          ),
        ),
      );
    }

    return Column(
      children: [
        if (showLogo) ...[
          const CadenceLogoWidget(
            width: 72,
            height: 72,
            showFrame: true,
            showGlow: true,
            borderRadius: 18,
            padding: EdgeInsets.all(2),
          ),
          const SizedBox(height: AppDimensions.md),
        ] else if (icon != null) ...[
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary.withValues(alpha: 0.15),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.4),
              ),
            ),
            child: Icon(icon, size: 36, color: AppColors.primaryLight),
          ),
          const SizedBox(height: AppDimensions.md),
        ],
        texts,
      ],
    );
  }
}

/// Inline error/success message used by authentication screens.
class AuthMessageBanner extends StatelessWidget {
  const AuthMessageBanner({
    super.key,
    required this.message,
    this.title,
    this.isError = true,
  });

  final String message;
  final String? title;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError ? theme.colorScheme.error : AppColors.success;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppDimensions.md),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.mark_email_read_outlined,
              color: color,
              size: AppDimensions.iconMd,
            ),
            const SizedBox(width: AppDimensions.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(title!, style: theme.textTheme.titleSmall),
                  Text(message, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
