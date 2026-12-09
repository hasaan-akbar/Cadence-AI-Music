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

    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final ringSize = math.min(
            420.0,
            math.max(280.0, constraints.maxWidth * 1.06),
          );

          return Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, _) {
                    final opacity =
                        (isDark ? 0.10 : 0.08) +
                        (_pulseController.value * 0.06);
                    return Container(
                      width: 360,
                      height: 360,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            violetBase.withValues(alpha: opacity),
                            violetBase.withValues(alpha: opacity * 0.35),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.55, 1.0],
                        ),
                      ),
                    );
                  },
                ),
                Container(
                  width: 220,
                  height: 220,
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
                RotationTransition(
                  turns: _rotationController,
                  child: CustomPaint(
                    size: Size.square(ringSize),
                    painter: _ConcentricRingsPainter(isDark: isDark),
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
    final center = Offset(size.width / 2, size.height / 2);
    final scale = size.width / 400.0;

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
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;

    if (dashLength == null || gapLength == null) {
      canvas.drawCircle(center, radius, paint);
      return;
    }

    final circumference = 2 * math.pi * radius;
    final step = dashLength + gapLength;
    final count = (circumference / step).floor();
    final sweep = (dashLength / radius);
    final stepAngle = (2 * math.pi) / count;
    final rect = Rect.fromCircle(center: center, radius: radius);

    for (var i = 0; i < count; i++) {
      canvas.drawArc(rect, i * stepAngle, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConcentricRingsPainter oldDelegate) {
    return oldDelegate.isDark != isDark;
  }
}
