import 'package:flutter/material.dart';

import '../widgets/search_filter_chips.dart';

/// Screen for configuring advanced search filters.
class SearchFilterScreen extends StatelessWidget {
  const SearchFilterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search Filters')),
      body: const Padding(
        padding: EdgeInsets.all(16),
        child: SearchFilterChips(selectedFilter: 'All'),
      ),
    );
  }
}
