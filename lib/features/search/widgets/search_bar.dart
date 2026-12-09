import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';

/// Nocturnal search input bar with live clear button, voice prompt trigger,
/// and dedicated Audio Filters (`tune`) button matching the Stitch
/// `cadence_ai_search_explore_1` and `cadence_ai_search_explore_2` designs.
class CadenceSearchBar extends StatelessWidget {
  const CadenceSearchBar({
    super.key,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.onVoiceTap,
    this.onFilterTap,
    this.hasText = false,
    this.activeFilterCount = 0,
  });

  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final VoidCallback? onVoiceTap;
  final VoidCallback? onFilterTap;
  final bool hasText;
  final int activeFilterCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final containerBg = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final micBg = isDark ? const Color(0xFF1F1F28) : AppColors.surfaceLight;
    final borderColor = (isDark ? AppColors.border : AppColors.borderLight)
        .withValues(alpha: 0.45);
    final hasActiveFilters = activeFilterCount > 0;

    final searchField = Container(
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 14, right: 4),
            child: Icon(
              Icons.search,
              size: 22,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
              decoration: InputDecoration(
                hintText: 'Search songs, artists, AI prompts, or vibes...',
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF958EA0),
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 14,
                ),
              ),
            ),
          ),
          if (hasText && onClear != null)
            IconButton(
              tooltip: 'Clear search',
              onPressed: onClear,
              icon: Icon(
                Icons.close,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Tooltip(
              message: 'Voice search',
              child: Material(
                color: micBg,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onVoiceTap,
                  child: const SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(
                      Icons.mic_none_rounded,
                      size: 20,
                      color: Color(0xFFD0BCFF),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (onFilterTap == null) {
      return searchField;
    }

    return Row(
      children: [
        Expanded(child: searchField),
        const SizedBox(width: AppDimensions.sm),
        Tooltip(
          message: 'Search filters',
          child: Material(
            color: hasActiveFilters
                ? const Color(0xFFA078FF).withValues(alpha: 0.22)
                : containerBg,
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            child: InkWell(
              onTap: onFilterTap,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  border: Border.all(
                    color: hasActiveFilters
                        ? const Color(0xFFA078FF).withValues(alpha: 0.65)
                        : borderColor,
                  ),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 21,
                      color: hasActiveFilters
                          ? const Color(0xFFD0BCFF)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    if (hasActiveFilters)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          width: 16,
                          height: 16,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFFA078FF),
                          ),
                          child: Text(
                            '$activeFilterCount',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFF13121C),
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
