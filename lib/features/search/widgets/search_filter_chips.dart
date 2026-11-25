import 'package:flutter/material.dart';

/// Filter chip bar for narrowing search results by category.
class SearchFilterChips extends StatelessWidget {
  const SearchFilterChips({
    super.key,
    required this.selectedFilter,
    this.onFilterChanged,
  });

  final String selectedFilter;
  final ValueChanged<String>? onFilterChanged;

  static const List<String> filters = [
    'All',
    'Tracks',
    'Artists',
    'Albums',
    'Playlists',
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((filter) {
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(filter),
              selected: filter == selectedFilter,
              onSelected: (_) => onFilterChanged?.call(filter),
            ),
          );
        }).toList(),
      ),
    );
  }
}
