import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Atmospheric radial soundfield glow and slow-rotating concentric resonance
/// rings matching the Stitch Splash Screen reference.
class SplashAmbientBackground extends StatefulWidget {
  const SplashAmbientBackground({super.key});

  @override
  State<SplashAmbientBackground> createState() =>
      _SplashAmbientBackgroundState();
}

class _SplashAmbientBackgroundState extends State<SplashAmbientBackground>
    with TickerProviderStateMixin {
  late final AnimationController _rotationController;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseOpacity;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 120),
    )..repeat();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);
    // Modulates the peak radial glow alpha (0.16 dark / 0.14 light) between
    // 0.10..0.16 (dark) and 0.08..0.14 (light) on the GPU compositor without
    // rebuilding the RadialGradient decoration every frame.
    _pulseOpacity = Tween<double>(begin: 0.62, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _rotationController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final violetBase = isDark ? const Color(0xFFA078FF) : AppColors.primary;
    final blueBase = isDark ? const Color(0xFF0566D9) : AppColors.secondary;
    final peakVioletAlpha = isDark ? 0.16 : 0.14;

    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final maxHeight = constraints.maxHeight;
          if (!maxWidth.isFinite ||
              !maxHeight.isFinite ||
              maxWidth <= 0 ||
              maxHeight <= 0) {
            return const SizedBox.shrink();
          }

          final availableMin = math.min(maxWidth, maxHeight);
          final preferredRing = math.min(
            420.0,
            math.max(280.0, maxWidth * 1.06),
          );
          final ringSize = math.min(preferredRing, availableMin);
          if (!ringSize.isFinite || ringSize < 1.0) {
            return const SizedBox.shrink();
          }

          final outerGlowSize = math.min(360.0, availableMin);
          final innerGlowSize = math.min(220.0, availableMin);

          return Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                FadeTransition(
                  opacity: _pulseOpacity,
                  child: RepaintBoundary(
                    child: SizedBox.square(
                      dimension: outerGlowSize,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              violetBase.withValues(alpha: peakVioletAlpha),
                              violetBase.withValues(
                                alpha: peakVioletAlpha * 0.35,
                              ),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.55, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                RepaintBoundary(
                  child: SizedBox.square(
                    dimension: innerGlowSize,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            blueBase.withValues(alpha: isDark ? 0.16 : 0.10),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                RotationTransition(
                  turns: _rotationController,
                  child: RepaintBoundary(
                    child: SizedBox.square(
                      dimension: ringSize,
                      child: CustomPaint(
                        size: Size.square(ringSize),
                        painter: _ConcentricRingsPainter(isDark: isDark),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ConcentricRingsPainter extends CustomPainter {
  const _ConcentricRingsPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }

    final minSide = math.min(size.width, size.height);
    final scale = minSide / 400.0;
    if (!scale.isFinite || scale <= 0) {
      return;
    }

    final center = Offset(size.width / 2, size.height / 2);

    // Outer dashed ring (r=185, dash 2 6)
    _drawCircle(
      canvas,
      center: center,
      radius: 185 * scale,
      color: (isDark ? const Color(0xFF494454) : AppColors.borderLight)
          .withValues(alpha: 0.45),
      strokeWidth: 0.8,
      dashLength: 2 * scale,
      gapLength: 6 * scale,
    );

    // Mid-outer dashed ring (r=150, dash 8 8)
    _drawCircle(
      canvas,
      center: center,
      radius: 150 * scale,
      color: (isDark ? const Color(0xFF34343E) : AppColors.borderLight)
          .withValues(alpha: 0.48),
      strokeWidth: 0.8,
      dashLength: 8 * scale,
      gapLength: 8 * scale,
    );

    // Mid solid primary ring (r=115)
    _drawCircle(
      canvas,
      center: center,
      radius: 115 * scale,
      color: (isDark ? const Color(0xFFD0BCFF) : AppColors.primary).withValues(
        alpha: 0.16,
      ),
      strokeWidth: 1.0,
    );

    // Inner dashed secondary ring (r=80, dash 4 6)
    _drawCircle(
      canvas,
      center: center,
      radius: 80 * scale,
      color: (isDark ? const Color(0xFFADC6FF) : AppColors.secondary)
          .withValues(alpha: 0.24),
      strokeWidth: 0.8,
      dashLength: 4 * scale,
      gapLength: 6 * scale,
    );

    // Core solid primary-container ring (r=50)
    _drawCircle(
      canvas,
      center: center,
      radius: 50 * scale,
      color: const Color(0xFFA078FF).withValues(alpha: 0.16),
      strokeWidth: 0.8,
    );
  }

  void _drawCircle(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
    required double strokeWidth,
    double? dashLength,
    double? gapLength,
  }) {
    if (!radius.isFinite ||
        radius <= 0 ||
        !strokeWidth.isFinite ||
        strokeWidth <= 0) {
      return;
    }

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;

    if (dashLength == null || gapLength == null) {
      canvas.drawCircle(center, radius, paint);
      return;
    }

    if (!dashLength.isFinite ||
        !gapLength.isFinite ||
        dashLength <= 0 ||
        gapLength <= 0) {
      canvas.drawCircle(center, radius, paint);
      return;
    }

    final circumference = 2 * math.pi * radius;
    final step = dashLength + gapLength;
    if (!circumference.isFinite || !step.isFinite || step <= 0) {
      return;
    }

    final rawCount = circumference / step;
    if (!rawCount.isFinite || rawCount < 1.0) {
      canvas.drawCircle(center, radius, paint);
      return;
    }

    final count = rawCount.floor().clamp(1, 360);
    final sweep = (dashLength / radius).clamp(0.0, 2 * math.pi);
    final stepAngle = (2 * math.pi) / count;
    if (!sweep.isFinite || sweep <= 0 || !stepAngle.isFinite || stepAngle <= 0) {
      return;
    }

    final rect = Rect.fromCircle(center: center, radius: radius);
    final path = Path();
    for (var i = 0; i < count; i++) {
      path.addArc(rect, i * stepAngle, sweep);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ConcentricRingsPainter oldDelegate) {
    return oldDelegate.isDark != isDark;
  }
}
