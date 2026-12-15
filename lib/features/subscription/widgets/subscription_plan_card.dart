import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../models/subscription_plan_model.dart';

/// Stitch-styled card presenting a Cadence AI membership tier, dynamic
/// monthly/annual pricing, backend feature list, and action button
/// (`cadence_ai_pro_membership`, `DESIGN.md`, SRS Screen 33).
class SubscriptionPlanCard extends StatelessWidget {
  const SubscriptionPlanCard({
    super.key,
    required this.plan,
    this.billingCycle = 'annual',
    this.isCurrentPlan = false,
    this.isTrialEligible = false,
    this.isBusy = false,
    this.ctaLabel,
    this.footerNote,
    this.onSelect,
  });

  final SubscriptionPlanModel plan;
  final String billingCycle;
  final bool isCurrentPlan;
  final bool isTrialEligible;
  final bool isBusy;
  final String? ctaLabel;
  final String? footerNote;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (plan.isFree) {
      return _buildCompactFreeCard(context, theme, isDark);
    }

    final isFeatured = plan.isFeatured;
    final cardColor = isFeatured
        ? (isDark ? const Color(0xFF292933) : theme.colorScheme.surface)
        : (isDark ? const Color(0xFF1F1F28) : theme.colorScheme.surface);
    final borderColor = isCurrentPlan
        ? (isDark ? const Color(0xFF4AE176) : AppColors.success)
        : isFeatured
        ? (isDark
              ? const Color(0xFFD0BCFF).withValues(alpha: 0.45)
              : AppColors.primary.withValues(alpha: 0.5))
        : (isDark ? const Color(0xFF34343E) : theme.colorScheme.outlineVariant);
    final secondaryText = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;
    final checkColor = isFeatured
        ? (isDark ? const Color(0xFF4AE176) : AppColors.success)
        : (isDark ? const Color(0xFFADC6FF) : AppColors.secondary);

    final badgeBg = isFeatured
        ? (isDark ? const Color(0xFFD0BCFF) : AppColors.primary)
        : (isDark ? const Color(0xFF0566D9) : AppColors.secondary);
    final badgeFg = isFeatured
        ? (isDark ? const Color(0xFF3C0091) : Colors.white)
        : Colors.white;

    final resolvedCta =
        ctaLabel ??
        (isCurrentPlan
            ? 'Current Plan'
            : (isFeatured && isTrialEligible && plan.trialDays > 0)
            ? 'Start ${plan.trialDays}-Day Free Trial'
            : 'Upgrade to ${plan.name}');

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: isFeatured ? 1.4 : 1),
        boxShadow: isDark
            ? <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: <Widget>[
          if (isFeatured && isDark)
            Positioned(
              top: -48,
              right: -48,
              child: IgnorePointer(
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFD0BCFF).withValues(alpha: 0.12),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    if (plan.badge.isNotEmpty)
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (isFeatured) ...<Widget>[
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 13,
                                  color: badgeFg,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Text(
                                  plan.badge.toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: badgeFg,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.7,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (isCurrentPlan) ...<Widget>[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'ACTIVE',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isDark
                                ? const Color(0xFF4AE176)
                                : AppColors.success,
                            fontWeight: FontWeight.w700,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    Icon(
                      isFeatured
                          ? Icons.graphic_eq_rounded
                          : Icons.tune_rounded,
                      size: 22,
                      color: isFeatured
                          ? (isDark
                                ? const Color(0xFFD0BCFF)
                                : AppColors.primary)
                          : (isDark
                                ? const Color(0xFFADC6FF)
                                : AppColors.secondary),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  plan.name,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (plan.tagline.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    plan.tagline,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondaryText,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Text(
                      plan.monthlyPriceUsd > 0
                          ? plan.formattedPrice(billingCycle)
                          : plan.priceLabel,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (plan.monthlyPriceUsd > 0) ...<Widget>[
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          plan.billingCaption(billingCycle),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: secondaryText,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (plan.features.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 16),
                  for (final feature in plan.features)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.check_circle_rounded,
                              size: 17,
                              color: checkColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              feature,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 13.5,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: isFeatured ? 52 : 48,
                  child: FilledButton(
                    key: ValueKey<String>('plan_cta_${plan.id}'),
                    onPressed: (isBusy || isCurrentPlan) ? null : onSelect,
                    style: FilledButton.styleFrom(
                      backgroundColor: isFeatured
                          ? (isDark
                                ? const Color(0xFFD0BCFF)
                                : AppColors.primary)
                          : (isDark
                                ? const Color(0xFF34343E)
                                : theme.colorScheme.secondaryContainer),
                      foregroundColor: isFeatured
                          ? (isDark ? const Color(0xFF3C0091) : Colors.white)
                          : (isDark
                                ? const Color(0xFFE4E1EE)
                                : theme.colorScheme.onSecondaryContainer),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: isBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  resolvedCta,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (!isCurrentPlan) ...<Widget>[
                                const SizedBox(width: 6),
                                Icon(
                                  isFeatured
                                      ? Icons.arrow_forward_rounded
                                      : Icons.bolt_rounded,
                                  size: 18,
                                ),
                              ],
                            ],
                          ),
                  ),
                ),
                if (footerNote != null &&
                    footerNote!.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      footerNote!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: secondaryText,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactFreeCard(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    final cardColor = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surfaceContainerLow;
    final borderColor = isDark
        ? const Color(0xFF2C2B3B)
        : theme.colorScheme.outlineVariant;
    final secondaryText = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  plan.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isCurrentPlan)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF34343E)
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Current Plan',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: secondaryText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          if (plan.tagline.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              plan.tagline,
              style: theme.textTheme.bodySmall?.copyWith(color: secondaryText),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Text(
                      '\$0.00',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '/ month',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF34343E)
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isCurrentPlan ? 'Active' : 'Included',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: secondaryText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
