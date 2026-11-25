import 'package:flutter/material.dart';

import '../models/search_result_model.dart';

/// Displays an individual search result item.
class SearchResultTile extends StatelessWidget {
  const SearchResultTile({super.key, required this.result, this.onTap});

  final SearchResultModel result;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      title: Text(result.title),
      subtitle: Text('${result.type.toUpperCase()} • ${result.subtitle}'),
    );
  }
}
