import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/listening_chart.dart';
import '../widgets/listening_stat_card.dart';

/// Screen presenting user listening habits, top genres, and time spent.
class ListeningInsightsScreen extends StatelessWidget {
  const ListeningInsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Listening Insights')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.md),
        children: const [
          ListeningStatCard(label: 'Minutes Listened', value: '0'),
          SizedBox(height: AppDimensions.md),
          ListeningChart(),
        ],
      ),
    );
  }
}
