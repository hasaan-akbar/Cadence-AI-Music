import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/cadence_logo_widget.dart';

/// Branded hero identity composition shown on the Cadence AI splash screen:
/// tactile monogram sound-ring emblem with orbiting acoustic dot, editorial
/// title, acoustic sparkle tagline, and animated spatial-tuned equalizer pill.
class SplashLogo extends StatefulWidget {
  const SplashLogo({super.key});

  @override
  State<SplashLogo> createState() => _SplashLogoState();
}

class _SplashLogoState extends State<SplashLogo> with TickerProviderStateMixin {
  late final AnimationController _orbitController;
  late final AnimationController _equalizerController;

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
    _equalizerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _orbitController.dispose();
    _equalizerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bezelSurface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final pillSurface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final outlineColor = isDark
        ? const Color(0xFF958EA0)
        : AppColors.textSecondaryLight;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 128,
          height: 128,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Static bezel and blurred glow isolated from the orbiting dot layer
              RepaintBoundary(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Soft violet glow backing
                    Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFA078FF)
                                .withValues(alpha: isDark ? 0.22 : 0.16),
                            blurRadius: 36,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                    ),
                    // Outer dynamic resonance bezel
                    Container(
                      width: 112,
                      height: 112,
                      padding: const EdgeInsets.all(AppDimensions.sm),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: bezelSurface,
                        border: Border.all(
                          color: (isDark
                                  ? AppColors.border
                                  : AppColors.borderLight)
                              .withValues(alpha: 0.7),
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 24,
                            offset: Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            const ColoredBox(
                              color: Color(0xFF0D0D16),
                              child: SizedBox.expand(),
                            ),
                            const CadenceLogoWidget(
                              width: 96,
                              height: 96,
                              fit: BoxFit.contain,
                              circular: true,
                              padding: EdgeInsets.all(2),
                            ),
                            // Subtle violet-to-blue diagonal sheen
                            IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomLeft,
                                    end: Alignment.topRight,
                                    colors: [
                                      const Color(0xFFA078FF)
                                          .withValues(alpha: 0.10),
                                      Colors.transparent,
                                      const Color(0xFF0566D9)
                                          .withValues(alpha: 0.12),
                                    ],
                                  ),
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Orbiting glowing acoustic dot
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _orbitController,
                  builder: (context, child) {
                    final angle =
                        (_orbitController.value * 2 * math.pi) -
                        (3 * math.pi / 4);
                    const orbitRadius = 57.0;
                    return Transform.translate(
                      offset: Offset(
                        math.cos(angle) * orbitRadius,
                        math.sin(angle) * orbitRadius,
                      ),
                      child: child,
                    );
                  },
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFD8E2FF),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0xFFADC6FF),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppDimensions.lg),
        Text(
          AppConstants.appName,
          style: theme.textTheme.displayLarge?.copyWith(letterSpacing: -0.5),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppDimensions.xs),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.auto_awesome,
                size: 16,
                color: Color(0xFFADC6FF),
              ),
              const SizedBox(width: AppDimensions.xs + 2),
              Flexible(
                child: Text(
                  AppConstants.appTagline,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.2,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppDimensions.lg),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: Container(
                height: 24,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: pillSurface,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: AnimatedBuilder(
                  animation: _equalizerController,
                  builder: (context, _) {
                    return _AcousticEqualizerBars(
                      phase: _equalizerController.value,
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: AppDimensions.sm),
            Text(
              'SPATIAL TUNED',
              style: theme.textTheme.labelSmall?.copyWith(
                color: outlineColor,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AcousticEqualizerBars extends StatelessWidget {
  const _AcousticEqualizerBars({required this.phase});

  final double phase;

  static const List<double> _baseHeights = <double>[11, 15, 7, 13, 9];
  static const List<Color> _barColors = <Color>[
    Color(0xFFD0BCFF),
    Color(0xFFA078FF),
    Color(0xFFADC6FF),
    Color(0xFFE9DDFF),
    Color(0xFFA078FF),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List<Widget>.generate(_baseHeights.length, (index) {
        final wave = math.sin((phase * 2 * math.pi) + (index * 1.1));
        final height = (_baseHeights[index] + (wave * 3.0)).clamp(5.0, 16.0);
        return Padding(
          padding: EdgeInsets.only(
            right: index == _baseHeights.length - 1 ? 0 : 4,
          ),
          child: Container(
            width: 3.5,
            height: height,
            decoration: BoxDecoration(
              color: _barColors[index],
              borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
            ),
          ),
        );
      }),
    );
  }
}
