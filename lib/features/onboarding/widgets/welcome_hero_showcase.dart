import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';

/// Interactive 3-card layered album art showcase with subtle vinyl disc sliver,
/// touch-drag parallax inertia, and floating live acoustic telemetry badge.
class WelcomeHeroShowcase extends StatefulWidget {
  const WelcomeHeroShowcase({
    super.key,
    required this.activeSlide,
    this.onSwipeSlide,
  });

  final int activeSlide;
  final ValueChanged<int>? onSwipeSlide;

  @override
  State<WelcomeHeroShowcase> createState() => _WelcomeHeroShowcaseState();
}

class _WelcomeHeroShowcaseState extends State<WelcomeHeroShowcase>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController;
  double _dragOffset = 0.0;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  void _handleDragUpdate(DragUpdateDetails details, double width) {
    final normalized = (details.delta.dx / math.max(width, 1.0)) * 2.2;
    setState(() {
      _dragOffset = (_dragOffset + normalized).clamp(-0.6, 0.6);
    });
  }

  void _handleDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (widget.onSwipeSlide != null) {
      if (_dragOffset < -0.22 || velocity < -300) {
        widget.onSwipeSlide!(1);
      } else if (_dragOffset > 0.22 || velocity > 300) {
        widget.onSwipeSlide!(-1);
      }
    }
    setState(() => _dragOffset = 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final slideNudge = (widget.activeSlide - 0) * 0.04;
    final tilt = _dragOffset + slideNudge;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) => _handleDragUpdate(d, width),
      onHorizontalDragEnd: _handleDragEnd,
      onHorizontalDragCancel: () => setState(() => _dragOffset = 0.0),
      child: SizedBox(
        height: 274,
        width: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Ambient Violet Glow Core
            Transform.translate(
              offset: const Offset(0, -16),
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFFA078FF)
                          .withValues(alpha: isDark ? 0.18 : 0.12),
                      const Color(0xFF0566D9)
                          .withValues(alpha: isDark ? 0.08 : 0.05),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),
            // Back Left Card: Ethereal Drift
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              transformAlignment: Alignment.center,
              transform: Matrix4.identity()
                ..translateByDouble(-68.0 + (tilt * 22.0), -20.0, 0.0, 1.0)
                ..rotateZ((-12.0 + (tilt * 10.0)) * math.pi / 180.0),
              child: const _ShowcaseArtCard(
                size: 156,
                tag: 'AMBIENT STEM',
                tagColor: Color(0xFFD0BCFF),
                title: 'Ethereal Drift',
                artwork: _ArtworkStyle.nebula,
                opacity: 0.72,
              ),
            ),
            // Back Right Card: Hyperfocus Pulse
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              transformAlignment: Alignment.center,
              transform: Matrix4.identity()
                ..translateByDouble(68.0 + (tilt * 22.0), -10.0, 0.0, 1.0)
                ..rotateZ((12.0 + (tilt * 10.0)) * math.pi / 180.0),
              child: const _ShowcaseArtCard(
                size: 168,
                tag: 'BINAURAL 134 BPM',
                tagColor: Color(0xFF4AE176),
                title: 'Hyperfocus Pulse',
                artwork: _ArtworkStyle.crystal,
                opacity: 0.80,
              ),
            ),
            // Prominent Center Stage Card: Midnight Resonance
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              transformAlignment: Alignment.center,
              transform: Matrix4.identity()
                ..translateByDouble(tilt * 10.0, -14.0, 0.0, 1.0)
                ..rotateZ((-2.0 + (tilt * 7.0)) * math.pi / 180.0),
              child: const _CenterVinylShowcaseCard(),
            ),
            // Floating Live Acoustic Telemetry Badge
            Positioned(
              bottom: 2,
              child: AnimatedBuilder(
                animation: _waveController,
                builder: (context, _) {
                  return _NeuralSyncBadge(phase: _waveController.value);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ArtworkStyle { nebula, crystal }

class _ShowcaseArtCard extends StatelessWidget {
  const _ShowcaseArtCard({
    required this.size,
    required this.tag,
    required this.tagColor,
    required this.title,
    required this.artwork,
    required this.opacity,
  });

  final double size;
  final String tag;
  final Color tagColor;
  final String title;
  final _ArtworkStyle artwork;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Opacity(
      opacity: opacity,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          color: const Color(0xFF1F1F28),
          border: Border.all(
            color: const Color(0xFF494454).withValues(alpha: 0.45),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x88000000),
              blurRadius: 24,
              offset: Offset(0, 12),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(painter: _AmbientCoverPainter(style: artwork)),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Color(0xE60D0D16),
                    Color(0x330D0D16),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tag,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: tagColor,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: const Color(0xFFE4E1EE),
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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

class _CenterVinylShowcaseCard extends StatelessWidget {
  const _CenterVinylShowcaseCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 192,
      height: 192,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        color: const Color(0xFF171722),
        border: Border.all(
          color: const Color(0xFF494454).withValues(alpha: 0.55),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0xB3000000),
            blurRadius: 32,
            offset: Offset(0, 16),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const RepaintBoundary(
            child: CustomPaint(painter: _MidnightVinylPainter()),
          ),
          // Subtle vinyl record sliver peeking in from right edge
          Positioned(
            right: -24,
            top: 46,
            child: Container(
              width: 108,
              height: 108,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0D0D16).withValues(alpha: 0.92),
                border: Border.all(
                  color: const Color(0xFF34343E).withValues(alpha: 0.5),
                ),
                boxShadow: const [
                  BoxShadow(color: Color(0x99000000), blurRadius: 16),
                ],
              ),
              child: Center(
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF1F1F28),
                  ),
                  child: Center(
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFD0BCFF),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Bottom vignette scrim
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                stops: [0.0, 0.45, 0.8],
                colors: [
                  Color(0xF50D0D16),
                  Color(0x700D0D16),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          // Card track metadata
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'NOW CALIBRATING',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Midnight Resonance',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: const Color(0xFFE4E1EE),
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Kaelen Vance • 432Hz',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFF958EA0),
                    fontSize: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NeuralSyncBadge extends StatelessWidget {
  const _NeuralSyncBadge({required this.phase});

  final double phase;

  static const List<double> _baseHeights = <double>[
    6,
    10,
    12,
    4,
    14,
    8,
    4,
    12,
    8,
    5,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final badgeBg = isDark
        ? const Color(0xEB292933)
        : AppColors.surfaceLight.withValues(alpha: 0.95);
    final borderColor = isDark
        ? const Color(0xFF494454).withValues(alpha: 0.5)
        : AppColors.borderLight;
    final pulse = 0.55 + (0.45 * math.sin(phase * 2 * math.pi).abs());

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF4AE176).withValues(alpha: pulse),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF4AE176).withValues(alpha: 0.45),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            height: 14,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: List<Widget>.generate(_baseHeights.length, (i) {
                final wave = math.sin((phase * 2 * math.pi) + (i * 0.85));
                final h = (_baseHeights[i] + (wave * 3.0)).clamp(3.0, 14.0);
                return Padding(
                  padding: EdgeInsets.only(
                    right: i == _baseHeights.length - 1 ? 0 : 2.5,
                  ),
                  child: Container(
                    width: 2,
                    height: h,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD0BCFF),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'Neural Sync',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            '98.4% Match',
            style: theme.textTheme.labelMedium?.copyWith(
              color: const Color(0xFF4AE176),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MidnightVinylPainter extends CustomPainter {
  const _MidnightVinylPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    final rect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF232234), Color(0xFF14141F), Color(0xFF0D0D16)],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    // Subtle concentric vinyl soundwave grooves glowing in bioluminescent violet
    final center = Offset(size.width * 0.45, size.height * 0.44);
    final glowPaint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              const Color(0xFFA078FF).withValues(alpha: 0.34),
              const Color(0xFF3B82F6).withValues(alpha: 0.14),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(center: center, radius: size.width * 0.42),
          );
    canvas.drawCircle(center, size.width * 0.42, glowPaint);

    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    for (var i = 1; i <= 9; i++) {
      final radius = (size.width * 0.08) + (i * size.width * 0.038);
      groovePaint.color = i.isEven
          ? const Color(0xFFD0BCFF).withValues(alpha: 0.20)
          : const Color(0xFFADC6FF).withValues(alpha: 0.12);
      canvas.drawCircle(center, radius, groovePaint);
    }

    // Center analog dial core
    canvas.drawCircle(
      center,
      size.width * 0.13,
      Paint()..color = const Color(0xFF1A1A28),
    );
    canvas.drawCircle(
      center,
      size.width * 0.13,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFA078FF).withValues(alpha: 0.6),
    );
    canvas.drawCircle(
      center,
      size.width * 0.032,
      Paint()..color = const Color(0xFFD0BCFF),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AmbientCoverPainter extends CustomPainter {
  const _AmbientCoverPainter({required this.style});

  final _ArtworkStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    final rect = Offset.zero & size;
    if (style == _ArtworkStyle.nebula) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF281E46), Color(0xFF171526), Color(0xFF0E0E18)],
          ).createShader(rect),
      );
      final center = Offset(size.width * 0.55, size.height * 0.42);
      canvas.drawCircle(
        center,
        size.width * 0.45,
        Paint()
          ..shader =
              RadialGradient(
                colors: [
                  const Color(0xFFA078FF).withValues(alpha: 0.32),
                  Colors.transparent,
                ],
              ).createShader(
                Rect.fromCircle(center: center, radius: size.width * 0.45),
              ),
      );
      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFD0BCFF).withValues(alpha: 0.22);
      for (var i = 1; i <= 4; i++) {
        canvas.drawCircle(center, size.width * 0.12 * i, arcPaint);
      }
    } else {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF153447), Color(0xFF1A1A2C), Color(0xFF0E0E18)],
          ).createShader(rect),
      );
      final beamPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFF4AE176).withValues(alpha: 0.25);
      canvas.drawLine(
        Offset(0, size.height * 0.65),
        Offset(size.width, size.height * 0.22),
        beamPaint,
      );
      canvas.drawLine(
        Offset(size.width * 0.15, size.height * 0.78),
        Offset(size.width, size.height * 0.42),
        beamPaint..color = const Color(0xFFADC6FF).withValues(alpha: 0.22),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AmbientCoverPainter oldDelegate) {
    return oldDelegate.style != style;
  }
}
