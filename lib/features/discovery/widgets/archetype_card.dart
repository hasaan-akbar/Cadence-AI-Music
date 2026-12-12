import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';

/// Card describing a listener sound archetype profile with live tags, honest
/// catalog track metadata, selection state, and discovery actions
/// (SRS Screen 35, Stitch `cadence_ai_social_sonic_sync`).
class ArchetypeCard extends StatelessWidget {
  const ArchetypeCard({
    super.key,
    required this.title,
    required this.description,
    this.subtitle,
    this.eyebrow,
    this.tags = const <String>[],
    this.accent = 'primary',
    this.iconKey = 'waves',
    this.trackCount,
    this.averageBpm,
    this.matchReason,
    this.isSelected = false,
    this.isFocused = false,
    this.onTap,
    this.onToggleSelect,
    this.onPreview,
    this.onExplore,
  });

  final String title;
  final String description;
  final String? subtitle;
  final String? eyebrow;
  final List<String> tags;
  final String accent;
  final String iconKey;
  final int? trackCount;
  final int? averageBpm;
  final String? matchReason;
  final bool isSelected;
  final bool isFocused;
  final VoidCallback? onTap;
  final VoidCallback? onToggleSelect;
  final VoidCallback? onPreview;
  final VoidCallback? onExplore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final chipBg = isDark ? const Color(0xFF1B1B24) : AppColors.surfaceLight;
    final accentColor = _resolveAccent(accent);
    final borderColor = isSelected
        ? accentColor.withValues(alpha: 0.72)
        : (isFocused
              ? const Color(0xFFD0BCFF).withValues(alpha: 0.45)
              : (isDark ? const Color(0xFF28283F) : AppColors.borderLight));

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: onTap ?? onToggleSelect,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Container(
          padding: const EdgeInsets.all(AppDimensions.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            border: Border.all(
              color: borderColor,
              width: isSelected ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left Accent Avatar / Icon Badge
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected
                          ? accentColor
                          : (isDark
                                ? const Color(0xFF292933)
                                : AppColors.surfaceLight),
                    ),
                    child: Icon(
                      _resolveIcon(iconKey),
                      size: 22,
                      color: isSelected ? _onAccent(accent) : accentColor,
                    ),
                  ),
                  if (isSelected)
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF4AE176),
                          border: Border.all(color: cardBg, width: 2),
                        ),
                        child: const Icon(
                          Icons.check,
                          size: 10,
                          color: Color(0xFF003915),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),

              // Main Content Column
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (eyebrow != null && eyebrow!.isNotEmpty)
                                Text(
                                  eyebrow!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: accentColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (subtitle != null && subtitle!.isNotEmpty)
                                Text(
                                  subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (onToggleSelect != null)
                          IconButton(
                            tooltip: isSelected
                                ? 'Remove $title archetype'
                                : 'Select $title archetype',
                            onPressed: onToggleSelect,
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              isSelected
                                  ? Icons.check_circle_rounded
                                  : Icons.add_circle_outline_rounded,
                              size: 22,
                              color: isSelected
                                  ? accentColor
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),

                    // Metadata & Live Tags Strip
                    if (tags.isNotEmpty ||
                        averageBpm != null ||
                        trackCount != null) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (averageBpm != null)
                            _MetaPill(
                              label: '$averageBpm BPM',
                              bg: chipBg,
                              fg: const Color(0xFFD0BCFF),
                            ),
                          if (trackCount != null)
                            _MetaPill(
                              label:
                                  '$trackCount '
                                  '${trackCount == 1 ? 'track' : 'tracks'}',
                              bg: chipBg,
                              fg: const Color(0xFF4AE176),
                            ),
                          for (final tag in tags.take(3))
                            _MetaPill(
                              label: tag,
                              bg: chipBg,
                              fg: const Color(0xFFADC6FF),
                            ),
                        ],
                      ),
                    ],

                    if (matchReason != null && matchReason!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        matchReason!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isSelected
                              ? const Color(0xFF4AE176)
                              : theme.colorScheme.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],

                    // Action Buttons Row (Preview + Explore)
                    if (onPreview != null || onExplore != null) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (onPreview != null)
                            FilledButton.tonalIcon(
                              onPressed: onPreview,
                              style: FilledButton.styleFrom(
                                backgroundColor: accentColor.withValues(
                                  alpha: 0.18,
                                ),
                                foregroundColor: accentColor,
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusSm,
                                  ),
                                ),
                              ),
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 16,
                              ),
                              label: Text(
                                'Preview',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: accentColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          if (onExplore != null)
                            TextButton.icon(
                              onPressed: onExplore,
                              style: TextButton.styleFrom(
                                backgroundColor: chipBg,
                                foregroundColor: theme.colorScheme.onSurface,
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusSm,
                                  ),
                                ),
                              ),
                              icon: const Icon(
                                Icons.explore_outlined,
                                size: 15,
                              ),
                              label: Text(
                                'Explore Mix',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Color _resolveAccent(String accent) {
    switch (accent) {
      case 'tertiary':
        return const Color(0xFF4AE176);
      case 'secondary':
        return const Color(0xFFADC6FF);
      default:
        return const Color(0xFFD0BCFF);
    }
  }

  static Color _onAccent(String accent) {
    switch (accent) {
      case 'tertiary':
        return const Color(0xFF003915);
      case 'secondary':
        return const Color(0xFF002E6A);
      default:
        return const Color(0xFF3C0091);
    }
  }

  static IconData _resolveIcon(String key) {
    switch (key) {
      case 'psychology':
        return Icons.psychology_outlined;
      case 'spa':
        return Icons.spa_outlined;
      case 'music_note':
        return Icons.music_note_rounded;
      case 'bolt':
        return Icons.bolt_rounded;
      case 'auto_awesome':
        return Icons.auto_awesome;
      default:
        return Icons.waves_rounded;
    }
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label, required this.bg, required this.fg});

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: fg, fontSize: 10, fontWeight: FontWeight.w700),
      ),
    );
  }
}
