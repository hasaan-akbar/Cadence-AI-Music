import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';

/// Page dot indicator for the onboarding flow.
class OnboardingIndicator extends StatelessWidget {
  const OnboardingIndicator({
    super.key,
    required this.itemCount,
    required this.currentIndex,
  });

  final int itemCount;
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(itemCount, (index) {
        final isSelected = index == currentIndex;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: AppDimensions.xs),
          width: isSelected ? 20 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: isSelected ? primary : primary.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
          ),
        );
      }),
    );
  }
}
