import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import 'music_category_card.dart';

/// Top brand bar, resonance greeting, status pill, and scrollable category
/// filter chips matching the Stitch `cadence_ai_home_music_discovery` header.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.greeting,
    this.categories = const <String>[],
    this.selectedCategory = 'All',
    this.onCategorySelected,
    this.onNotificationsTap,
    this.onProfileTap,
    this.hasUnreadNotifications = false,
  });

  final String greeting;
  final List<String> categories;
  final String selectedCategory;
  final ValueChanged<String>? onCategorySelected;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onProfileTap;
  final bool hasUnreadNotifications;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final barSurface = isDark
        ? const Color(0xFF0D0D16)
        : theme.colorScheme.surface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Brand Bar
        Container(
          color: barSurface.withValues(alpha: 0.92),
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.md,
            vertical: AppDimensions.sm + 2,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[Color(0xFFA078FF), Color(0xFF3C0091)],
                  ),
                ),
                child: const Icon(
                  Icons.graphic_eq,
                  size: 18,
                  color: Color(0xFFE9DDFF),
                ),
              ),
              const SizedBox(width: AppDimensions.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Cadence',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 19,
                        height: 1.05,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Home Discovery',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 10,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: onNotificationsTap,
                    icon: const Icon(Icons.notifications_none, size: 22),
                  ),
                  if (hasUnreadNotifications)
                    Positioned(
                      right: 11,
                      top: 11,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFA078FF),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 2),
              InkWell(
                onTap: onProfileTap,
                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? const Color(0xFF292933)
                        : AppColors.cardLight,
                    border: Border.all(
                      color: const Color(0xFFD0BCFF).withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Icon(
                    Icons.person_outline,
                    size: 19,
                    color: Color(0xFFD0BCFF),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Ambient Greeting & Status Pill
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            AppDimensions.md,
            AppDimensions.md,
            AppDimensions.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ACOUSTIC SYNAPSE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFFD0BCFF),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      greeting,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: 28,
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppDimensions.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF4AE176),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Neural Engine Live',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Scrollable Category Filter Chips
        if (categories.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.md,
              vertical: AppDimensions.xs,
            ),
            child: Row(
              children: [
                for (var i = 0; i < categories.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppDimensions.sm),
                  MusicCategoryCard(
                    title: categories[i],
                    isSelected:
                        categories[i].toLowerCase() ==
                        selectedCategory.toLowerCase(),
                    leadingIcon:
                        (categories[i] == 'AI Curated' ||
                            categories[i] == 'AI Synthesized')
                        ? Icons.auto_awesome
                        : null,
                    onTap: onCategorySelected == null
                        ? null
                        : () => onCategorySelected!(categories[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
