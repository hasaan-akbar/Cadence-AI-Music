import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';

/// Animated pill-and-dot page indicator for the onboarding and welcome flows.
class OnboardingIndicator extends StatelessWidget {
  const OnboardingIndicator({
    super.key,
    required this.itemCount,
    required this.currentIndex,
    this.onSelected,
  });

  final int itemCount;
  final int currentIndex;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = isDark
        ? const Color(0xFFA078FF)
        : Theme.of(context).colorScheme.primary;
    final inactiveColor = isDark
        ? const Color(0xFF34343E)
        : AppColors.borderLight;

    return Semantics(
      label: 'Feature showcase slides',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List<Widget>.generate(itemCount, (index) {
          final isSelected = index == currentIndex;
          final dot = AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            margin: EdgeInsets.only(right: index == itemCount - 1 ? 0 : 6),
            width: isSelected ? 28 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: isSelected ? activeColor : inactiveColor,
              borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
            ),
          );

          if (onSelected == null) return dot;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelected!(index),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: dot,
            ),
          );
        }),
      ),
    );
  }
}
