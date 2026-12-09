import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';

/// Filter chip bar for narrowing search results by entity type.
class SearchFilterChips extends StatelessWidget {
  const SearchFilterChips({
    super.key,
    required this.selectedFilter,
    this.onFilterChanged,
  });

  final String selectedFilter;
  final ValueChanged<String>? onFilterChanged;

  static const List<String> filters = <String>[
    'All',
    'Tracks',
    'Artists',
    'Albums',
    'Playlists',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < filters.length; i++) ...[
            if (i > 0) const SizedBox(width: AppDimensions.sm),
            _FilterPill(
              label: filters[i],
              isSelected: filters[i] == selectedFilter,
              isDark: isDark,
              onTap: onFilterChanged == null
                  ? null
                  : () => onFilterChanged!(filters[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final bool isDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = isSelected
        ? const Color(0xFFA078FF)
        : (isDark ? const Color(0xFF292933) : AppColors.cardLight);
    final fg = isSelected
        ? const Color(0xFF3C0091)
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
