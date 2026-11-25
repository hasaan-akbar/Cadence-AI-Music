import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Interactive radar screen for discovering new tracks.
class DiscoveryRadarScreen extends StatelessWidget {
  const DiscoveryRadarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Discovery Radar')),
      body: const AppEmptyState(
        title: 'Discovery Radar',
        subtitle: 'Explore emerging tracks matched to your taste profile.',
        icon: Icons.radar,
      ),
    );
  }
}
