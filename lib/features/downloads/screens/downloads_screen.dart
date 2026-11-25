import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/storage_usage_card.dart';

/// Screen displaying active and completed track downloads.
class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Downloads')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: StorageUsageCard(usedBytes: 0),
      ),
    );
  }
}
