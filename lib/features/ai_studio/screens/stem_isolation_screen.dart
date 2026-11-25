import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/stem_control_card.dart';

/// Screen for isolating and mixing vocals, drums, bass, and accompaniment.
class StemIsolationScreen extends StatelessWidget {
  const StemIsolationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Stem Isolation')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.md),
        children: const [
          StemControlCard(stemName: 'Vocals', volume: 1.0),
          StemControlCard(stemName: 'Drums', volume: 1.0),
          StemControlCard(stemName: 'Bass', volume: 1.0),
          StemControlCard(stemName: 'Other', volume: 1.0),
        ],
      ),
    );
  }
}
