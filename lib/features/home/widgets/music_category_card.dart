import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';

/// Compact card representing a genre or mood category.
class MusicCategoryCard extends StatelessWidget {
  const MusicCategoryCard({super.key, required this.title, this.onTap});

  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.md),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      ),
    );
  }
}
