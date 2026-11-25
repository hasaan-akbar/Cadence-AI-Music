import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen listing the user's recent search history.
class RecentSearchesScreen extends StatelessWidget {
  const RecentSearchesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recent Searches')),
      body: const AppEmptyState(title: 'No recent searches.'),
    );
  }
}
