import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/library_item_model.dart';

/// Descriptor for a Main Library category tab.
class LibraryTabOption {
  const LibraryTabOption({
    required this.id,
    required this.label,
    this.leadingIcon,
  });

  final String id;
  final String label;
  final IconData? leadingIcon;
}

/// Horizontal scrollable category filter pills matching the Stitch
/// `cadence_ai_main_library` tab bar (SRS Screen 23, FR-LIB-01).
class LibraryTabs extends StatelessWidget {
  const LibraryTabs({
    super.key,
    required this.selectedTab,
    required this.counts,
    required this.onSelectTab,
  });

  final String selectedTab;
  final LibraryCountsModel counts;
  final ValueChanged<String> onSelectTab;

  static const List<LibraryTabOption> options = <LibraryTabOption>[
    LibraryTabOption(id: 'all', label: 'All'),
    LibraryTabOption(id: 'playlists', label: 'Playlists'),
    LibraryTabOption(id: 'liked', label: 'Liked Tracks'),
    LibraryTabOption(id: 'downloads', label: 'Downloaded'),
    LibraryTabOption(
      id: 'ai_syntheses',
      label: 'AI Syntheses',
      leadingIcon: Icons.auto_awesome,
    ),
    LibraryTabOption(id: 'artists', label: 'Artists'),
    LibraryTabOption(id: 'albums', label: 'Albums'),
    LibraryTabOption(id: 'recent', label: 'Recent'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final inactiveBg = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.xs,
      ),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Builder(
              builder: (context) {
                final option = options[i];
                final isSelected = option.id == selectedTab;
                final suffix = (option.id == 'liked' && counts.likedTracks > 0)
                    ? ' (${counts.likedTracks})'
                    : '';

                return Material(
                  color: isSelected ? const Color(0xFFA078FF) : inactiveBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                  child: InkWell(
                    onTap: () => onSelectTab(option.id),
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (option.leadingIcon != null) ...[
                            Icon(
                              option.leadingIcon,
                              size: 14,
                              color: isSelected
                                  ? const Color(0xFF3C0091)
                                  : const Color(0xFFADC6FF),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            '${option.label}$suffix',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: isSelected
                                  ? const Color(0xFF3C0091)
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
