import 'package:flutter/material.dart';

/// Displays suggested search terms.
class SearchSuggestions extends StatelessWidget {
  const SearchSuggestions({
    super.key,
    this.suggestions = const <String>[],
    this.onSelected,
  });

  final List<String> suggestions;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: suggestions
          .map(
            (term) => ActionChip(
              label: Text(term),
              onPressed: () => onSelected?.call(term),
            ),
          )
          .toList(),
    );
  }
}
