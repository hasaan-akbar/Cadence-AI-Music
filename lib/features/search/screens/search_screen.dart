import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/search_bar.dart';
import '../widgets/search_filter_chips.dart';

/// Main search exploration screen.
class SearchScreen extends StatelessWidget {
  const SearchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CadenceSearchBar(),
            SizedBox(height: AppDimensions.sm),
            SearchFilterChips(selectedFilter: 'All'),
          ],
        ),
      ),
    );
  }
}
