import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/utils/formatters.dart';

/// Banner header for the artist profile screen.
class ArtistHeader extends StatelessWidget {
  const ArtistHeader({
    super.key,
    required this.name,
    this.monthlyListeners = 0,
  });

  final String name;
  final int monthlyListeners;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppDimensions.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: Theme.of(context).textTheme.displayLarge),
          Text(
            '${Formatters.compactNumber(monthlyListeners)} monthly listeners',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
