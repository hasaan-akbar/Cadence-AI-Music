import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/utils/formatters.dart';

/// Card summarizing device storage used by offline downloads.
class StorageUsageCard extends StatelessWidget {
  const StorageUsageCard({super.key, required this.usedBytes});

  final int usedBytes;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Offline Storage Used'),
            Text(Formatters.formatBytes(usedBytes)),
          ],
        ),
      ),
    );
  }
}
