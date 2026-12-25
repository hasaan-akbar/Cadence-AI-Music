import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/discovery_radar_model.dart';

/// Hero card for the top-ranked Sonic Discovery Radar drop matching the Stitch
/// `cadence_ai_sonic_discovery_radar` card with honest catalog metadata.
class RadarHeroCard extends StatelessWidget {
  const RadarHeroCard({
    super.key,
    required this.featured,
    required this.calibrationLabel,
    required this.onQuickListen,
    required this.onToggleSave,
    required this.onOpenBreakdown,
  });

  final RadarFeaturedDrop featured;
  final String calibrationLabel;
  final VoidCallback onQuickListen;
  final VoidCallback onToggleSave;
  final VoidCallback onOpenBreakdown;

  static const List<double> _waveBars = <double>[
    0.35,
    0.68,
    1.0,
    0.50,
    0.82,
    0.54,
    0.26,
    0.66,
    0.94,
    0.42,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF292933) : AppColors.cardLight;
    final buttonSurface = isDark
        ? const Color(0xFF1F1F28)
        : AppColors.surfaceLight;
    final pillSurface = isDark
        ? const Color(0xFF0D0D16).withValues(alpha: 0.84)
        : theme.colorScheme.surface.withValues(alpha: 0.90);
    final borderColor = isDark
        ? const Color(0xFF28283F)
        : AppColors.borderLight;

    final rightBadgeText = featured.bpm != null
        ? '${featured.bpm} BPM • $calibrationLabel'
        : calibrationLabel;

    return Container(
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Artwork & Atmospheric Scrim Header
          SizedBox(
            height: 224,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (featured.artworkUrl != null &&
                    featured.artworkUrl!.isNotEmpty)
                  Image.network(
                    featured.artworkUrl!,
                    cacheWidth: 720,
                    cacheHeight: 540,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const _NocturnalRadarArtwork(),
                  )
                else
                  const _NocturnalRadarArtwork(),

                // Gradient scrim for high contrast
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: <Color>[
                        cardSurface,
                        cardSurface.withValues(alpha: 0.42),
                        Colors.transparent,
                      ],
                      stops: const <double>[0.0, 0.46, 1.0],
                    ),
                  ),
                ),

                // Top Floating Badges (Honest Match Label & Calibration)
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: pillSurface,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusFull,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.graphic_eq_rounded,
                                size: 15,
                                color: Color(0xFF4AE176),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  featured.matchLabel.toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFF4AE176),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: pillSurface,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusFull,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.nightlight_round,
                                size: 13,
                                color: Color(0xFFADC6FF),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  rightBadgeText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Decorative Static Acoustic Bars
                Positioned(
                  left: 16,
                  bottom: 12,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < _waveBars.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        Container(
                          width: 4,
                          height: 24 * _waveBars[i],
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: _barColor(i),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Card Body Copy & Action CTAs
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (featured.eyebrow.isNotEmpty)
                  Text(
                    featured.eyebrow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFFADC6FF),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  featured.headline.isNotEmpty
                      ? featured.headline
                      : featured.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontSize: 23,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  featured.artistName.isNotEmpty
                      ? '${featured.artistName} • ${featured.reason}'
                      : featured.reason,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (featured.summary.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    featured.summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                // Primary Quick Listen + Save + Radar Breakdown Row
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: onQuickListen,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD0BCFF),
                            foregroundColor: const Color(0xFF3C0091),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusMd,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 22),
                          label: Text(
                            'Quick Listen',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: const Color(0xFF3C0091),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Material(
                        color: buttonSurface,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                        child: IconButton(
                          tooltip: featured.isLiked
                              ? 'Remove from Liked Songs'
                              : 'Save to Liked Songs',
                          onPressed: onToggleSave,
                          icon: Icon(
                            featured.isLiked
                                ? Icons.favorite_rounded
                                : Icons.library_add_outlined,
                            size: 21,
                            color: featured.isLiked
                                ? const Color(0xFFD0BCFF)
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Material(
                        color: buttonSurface,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                        child: IconButton(
                          tooltip: 'Radar Breakdown',
                          onPressed: onOpenBreakdown,
                          icon: Icon(
                            Icons.hub_outlined,
                            size: 21,
                            color: theme.colorScheme.onSurface,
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
    );
  }

  static Color _barColor(int index) {
    switch (index % 4) {
      case 0:
        return const Color(0xFFD0BCFF).withValues(alpha: 0.85);
      case 1:
        return const Color(0xFFADC6FF).withValues(alpha: 0.85);
      case 2:
        return const Color(0xFF4AE176).withValues(alpha: 0.85);
      default:
        return const Color(0xFFA078FF).withValues(alpha: 0.85);
    }
  }
}

/// Atmospheric dark nocturnal radar artwork rendered natively when catalog
/// tracks do not provide an external cover image URL.
class _NocturnalRadarArtwork extends StatelessWidget {
  const _NocturnalRadarArtwork();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _NocturnalRadarArtworkPainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _NocturnalRadarArtworkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Color(0xFF0D0D18),
          Color(0xFF1F1638),
          Color(0xFF10243A),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    final center = Offset(size.width * 0.52, size.height * 0.44);
    final maxR = math.min(size.width, size.height) * 0.48;

    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          const Color(0xFF3B82F6).withValues(alpha: 0.28),
          const Color(0xFF8B5CF6).withValues(alpha: 0.14),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: maxR * 1.4));
    canvas.drawCircle(center, maxR * 1.4, glowPaint);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFADC6FF).withValues(alpha: 0.34);
    for (final factor in const <double>[0.32, 0.58, 0.84, 1.08]) {
      canvas.drawCircle(center, maxR * factor, ringPaint);
    }

    // Subtle radar sweep arc
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..color = const Color(0xFF4AE176).withValues(alpha: 0.45);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: maxR * 0.58),
      -math.pi * 0.7,
      math.pi * 0.55,
      false,
      arcPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: maxR * 0.84),
      math.pi * 0.15,
      math.pi * 0.45,
      false,
      arcPaint..color = const Color(0xFFD0BCFF).withValues(alpha: 0.42),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
