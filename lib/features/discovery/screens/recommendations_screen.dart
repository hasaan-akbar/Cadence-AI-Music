import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen listing personalized track and artist recommendations.
class RecommendationsScreen extends StatelessWidget {
  const RecommendationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recommendations')),
      body: const AppEmptyState(title: 'No recommendations available yet.'),
    );
  }
}
