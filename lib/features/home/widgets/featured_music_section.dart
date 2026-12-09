import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/home_feed_model.dart';

/// Hero editorial featured session showcase card matching the Stitch
/// `cadence_ai_home_music_discovery` design reference.
class FeaturedMusicSection extends StatelessWidget {
  const FeaturedMusicSection({
    super.key,
    this.featured,
    this.onListenNow,
    this.onToggleSave,
  });

  final HomeTrackItem? featured;
  final VoidCallback? onListenNow;
  final VoidCallback? onToggleSave;

  static const List<double> _waveformHeights = <double>[
    12,
    22,
    30,
    18,
    34,
    16,
    26,
    12,
    30,
    22,
    16,
    34,
    26,
    18,
    16,
    30,
    12,
    34,
    22,
    12,
  ];

  @override
  Widget build(BuildContext context) {
    final item = featured;
    if (item == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final badgeBg = isDark ? const Color(0xFF34343E) : AppColors.surfaceLight;
    final tagBg = isDark ? const Color(0xFF292933) : AppColors.surfaceLight;
    final waveBg = isDark
        ? const Color(0xFF0D0D16).withValues(alpha: 0.65)
        : AppColors.surfaceLight;

    final durationMins = (item.track.durationSeconds / 60).round();
    final metaSummary = <String>[
      if (durationMins > 0) '$durationMins MINS',
      if (item.tags.isNotEmpty) '${item.tags.length} TAGS',
    ].join(' • ');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          border: Border.all(
            color: (isDark ? AppColors.border : AppColors.borderLight)
                .withValues(alpha: 0.4),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              right: -40,
              top: -40,
              child: IgnorePointer(
                child: Container(
                  width: 170,
                  height: 170,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFD0BCFF).withValues(alpha: 0.16),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: -30,
              bottom: -50,
              child: IgnorePointer(
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFF0566D9).withValues(alpha: 0.18),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppDimensions.md + 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusFull,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.graphic_eq,
                                size: 14,
                                color: Color(0xFFD0BCFF),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  item.isAiSynthesized
                                      ? 'Generative Session'
                                      : 'Featured Session',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFFD0BCFF),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (metaSummary.isNotEmpty) ...[
                        const SizedBox(width: AppDimensions.sm),
                        Flexible(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              metaSummary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 10,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppDimensions.md),
                  Text(
                    item.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (item.subtitle != null && item.subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      item.subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppDimensions.md),
                  // Stylized Waveform Container
                  Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: waveBg,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusSm,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < _waveformHeights.length; i++)
                          Container(
                            width: 3.5,
                            height: _waveformHeights[i],
                            decoration: BoxDecoration(
                              color: i % 4 == 3
                                  ? const Color(0xFFADC6FF)
                                  : const Color(
                                      0xFFD0BCFF,
                                    ).withValues(alpha: i.isEven ? 0.9 : 0.55),
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusFull,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (item.bpm != null || item.genres.isNotEmpty) ...[
                    const SizedBox(height: AppDimensions.sm + 2),
                    Wrap(
                      spacing: AppDimensions.md,
                      runSpacing: 6,
                      children: [
                        if (item.bpm != null)
                          _MetaTelemetryChip(
                            icon: Icons.speed,
                            iconColor: const Color(0xFF4AE176),
                            label: '${item.bpm} BPM',
                          ),
                        if (item.genres.isNotEmpty)
                          _MetaTelemetryChip(
                            icon: Icons.waves,
                            iconColor: const Color(0xFFD0BCFF),
                            label: item.genres.first,
                          ),
                        _MetaTelemetryChip(
                          icon: Icons.spatial_audio_off,
                          iconColor: const Color(0xFFADC6FF),
                          label: item.artistName,
                        ),
                      ],
                    ),
                  ],
                  if (item.tags.isNotEmpty) ...[
                    const SizedBox(height: AppDimensions.sm + 2),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Active Stems:',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        for (final tag in item.tags.take(4))
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: tagBg,
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusFull,
                              ),
                            ),
                            child: Text(
                              tag,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurface,
                                fontSize: 10,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppDimensions.md + 2),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: onListenNow,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFA078FF),
                              foregroundColor: const Color(0xFF3C0091),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppDimensions.radiusMd,
                                ),
                              ),
                              textStyle: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            icon: const Icon(Icons.play_arrow, size: 22),
                            label: const Text('Listen Now'),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.sm + 4),
                      Tooltip(
                        message: item.isLiked
                            ? 'Saved to Library'
                            : 'Save to Library',
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Material(
                            color: tagBg,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusMd,
                            ),
                            child: InkWell(
                              onTap: onToggleSave,
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusMd,
                              ),
                              child: Icon(
                                item.isLiked
                                    ? Icons.bookmark
                                    : Icons.bookmark_add_outlined,
                                size: 20,
                                color: item.isLiked
                                    ? const Color(0xFFD0BCFF)
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaTelemetryChip extends StatelessWidget {
  const _MetaTelemetryChip({
    required this.icon,
    required this.iconColor,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: iconColor),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}
