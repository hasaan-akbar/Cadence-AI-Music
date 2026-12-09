import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';

/// Displays suggested search terms as interactive pills.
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
    if (suggestions.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Wrap(
      spacing: AppDimensions.sm,
      runSpacing: AppDimensions.sm,
      children: suggestions.map((term) {
        return Material(
          color: bg,
          borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
          child: InkWell(
            onTap: onSelected == null ? null : () => onSelected!(term),
            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.north_west_rounded,
                    size: 14,
                    color: Color(0xFFD0BCFF),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    term,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
