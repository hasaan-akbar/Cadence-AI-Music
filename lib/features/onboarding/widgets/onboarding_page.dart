import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';

/// Reusable single slide within the Cadence AI onboarding carousel.
///
/// Supports both the baseline icon-and-copy presentation and rich custom
/// visual/interactive slots (hero showcase, genre chips, language selectors).
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({
    super.key,
    required this.title,
    required this.description,
    this.icon = Icons.music_note_outlined,
    this.eyebrow,
    this.titleAccent,
    this.visual,
    this.content,
  });

  final String title;
  final String description;
  final IconData icon;
  final String? eyebrow;
  final String? titleAccent;
  final Widget? visual;
  final Widget? content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = isDark ? const Color(0xFFD0BCFF) : AppColors.primary;
    final iconSurface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (visual != null)
            visual!
          else
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: iconSurface,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
                  border: Border.all(
                    color: (isDark ? AppColors.border : AppColors.borderLight)
                        .withValues(alpha: 0.6),
                  ),
                ),
                child: Icon(icon, size: 28, color: accentColor),
              ),
            ),
          const SizedBox(height: AppDimensions.md),
          if (eyebrow != null) ...[
            Text(
              eyebrow!.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: accentColor,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: AppDimensions.xs),
          ],
          if (titleAccent != null)
            Text.rich(
              TextSpan(
                text: title,
                children: [
                  TextSpan(
                    text: titleAccent,
                    style: TextStyle(
                      color: accentColor,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontSize: 26,
                height: 1.28,
                letterSpacing: -0.25,
              ),
            )
          else
            Text(
              title,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontSize: 26,
                height: 1.28,
              ),
            ),
          const SizedBox(height: AppDimensions.sm),
          Text(
            description,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          if (content != null) ...[
            const SizedBox(height: AppDimensions.md),
            content!,
          ],
        ],
      ),
    );
  }
}
