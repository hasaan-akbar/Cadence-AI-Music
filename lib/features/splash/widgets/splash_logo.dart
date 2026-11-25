import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_dimensions.dart';

/// Branded logo widget displayed on the splash screen.
class SplashLogo extends StatelessWidget {
  const SplashLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.graphic_eq,
          size: AppDimensions.xxl,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: AppDimensions.md),
        Text(
          AppConstants.appName,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: AppDimensions.xs),
        Text(
          AppConstants.appTagline,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
