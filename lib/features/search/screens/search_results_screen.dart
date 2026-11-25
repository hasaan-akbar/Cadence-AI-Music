import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen displaying full search results for a query.
class SearchResultsScreen extends StatelessWidget {
  const SearchResultsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search Results')),
      body: const AppEmptyState(title: 'No matching results found.'),
    );
  }
}
