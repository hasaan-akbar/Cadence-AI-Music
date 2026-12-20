import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../authentication/providers/auth_provider.dart';
import '../models/splash_state.dart';
import '../providers/splash_provider.dart';
import '../widgets/splash_ambient_background.dart';
import '../widgets/splash_logo.dart';

/// Initial startup screen for Cadence AI.
///
/// Displays the nocturnal brand composition and initialization telemetry while
/// coordinating startup checks, session validation via [AuthProvider], minimum
/// splash display time, and an SRS-mandated fail-safe timeout before routing
/// smoothly to Home (authenticated) or Welcome/Onboarding (unauthenticated).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.splashProvider});

  /// Optional externally supplied provider (useful for testing).
  final SplashProvider? splashProvider;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final SplashProvider _splashProvider;
  late final bool _ownsProvider;
  late final AnimationController _entranceController;
  late final Animation<double> _fadeAnimation;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    )..forward();
    _fadeAnimation = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOut,
    );

    if (widget.splashProvider != null) {
      _splashProvider = widget.splashProvider!;
      _ownsProvider = false;
    } else {
      _splashProvider = SplashProvider(
        authProvider: context.read<AuthProvider>(),
      );
      _ownsProvider = true;
    }

    _splashProvider.addListener(_onSplashStateChanged);
    _splashProvider.initialize();
  }

  void _onSplashStateChanged() {
    final targetRoute = _splashProvider.state.targetRoute;
    if (targetRoute == null || _navigated || !mounted) return;
    _navigated = true;
    Navigator.of(context).pushReplacementNamed(targetRoute);
  }

  @override
  void dispose() {
    _splashProvider.removeListener(_onSplashStateChanged);
    if (_ownsProvider) {
      _splashProvider.dispose();
    }
    _entranceController.dispose();
    super.dispose();
  }

  String get _platformStamp {
    if (kIsWeb) return 'WEB NATIVE';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'ANDROID NATIVE',
      TargetPlatform.iOS => 'IOS NATIVE',
      TargetPlatform.macOS => 'MACOS NATIVE',
      TargetPlatform.windows => 'WINDOWS NATIVE',
      TargetPlatform.linux => 'LINUX NATIVE',
      TargetPlatform.fuchsia => 'FUCHSIA NATIVE',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;

    return Scaffold(
      backgroundColor: canvasColor,
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(child: SplashAmbientBackground()),
            FadeTransition(
              opacity: _fadeAnimation,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.md,
                  vertical: AppDimensions.lg,
                ),
                child: AnimatedBuilder(
                  animation: _splashProvider,
                  builder: (context, _) {
                    final state = _splashProvider.state;
                    return Column(
                      children: [
                        _TopTelemetryBar(backendHealth: state.backendHealth),
                        const Expanded(
                          child: Center(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.symmetric(
                                vertical: AppDimensions.md,
                              ),
                              child: SplashLogo(),
                            ),
                          ),
                        ),
                        _InitializationFooter(
                          state: state,
                          platformStamp: _platformStamp,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopTelemetryBar extends StatefulWidget {
  const _TopTelemetryBar({required this.backendHealth});

  final BackendHealthSnapshot? backendHealth;

  @override
  State<_TopTelemetryBar> createState() => _TopTelemetryBarState();
}

class _TopTelemetryBarState extends State<_TopTelemetryBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dotPulse;
  late final Animation<double> _dotOpacity;

  @override
  void initState() {
    super.initState();
    _dotPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _dotOpacity = Tween<double>(begin: 0.45, end: 1.0).animate(_dotPulse);
  }

  @override
  void dispose() {
    _dotPulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final pillColor = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.0,
    );

    final statusDotColor = switch (widget.backendHealth?.isReachable) {
      false => AppColors.warning,
      _ => const Color(0xFF4AE176),
    };

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: pillColor,
            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FadeTransition(
                opacity: _dotOpacity,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: statusDotColor,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text('ACOUSTIC CORE', style: labelStyle),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: pillColor,
            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.graphic_eq, size: 14, color: Color(0xFFADC6FF)),
              const SizedBox(width: 6),
              Text(
                '96kHz / 32-bit',
                style: labelStyle?.copyWith(letterSpacing: 1.2),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InitializationFooter extends StatefulWidget {
  const _InitializationFooter({
    required this.state,
    required this.platformStamp,
  });

  final SplashState state;
  final String platformStamp;

  @override
  State<_InitializationFooter> createState() => _InitializationFooterState();
}

class _InitializationFooterState extends State<_InitializationFooter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dotController;
  late final Animation<double> _dotOpacity;

  @override
  void initState() {
    super.initState();
    _dotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _dotOpacity = Tween<double>(begin: 0.4, end: 1.0).animate(_dotController);
  }

  @override
  void dispose() {
    _dotController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final trackColor = isDark ? const Color(0xFF292933) : AppColors.borderLight;
    final metaColor = isDark
        ? const Color(0xFF958EA0)
        : AppColors.textSecondaryLight;

    final safeProgress = widget.state.progress.isFinite
        ? widget.state.progress.clamp(0.0, 1.0)
        : 0.0;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppDimensions.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: AppConstants.defaultAnimationDuration,
              child: Text(
                widget.state.statusMessage,
                key: ValueKey<String>(widget.state.statusMessage),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: AppDimensions.sm),
            Semantics(
              label: 'Initialization progress',
              value: '${(safeProgress * 100).round()}%',
              child: Container(
                width: double.infinity,
                height: 4,
                decoration: BoxDecoration(
                  color: trackColor,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                clipBehavior: Clip.antiAlias,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedFractionallySizedBox(
                    duration: const Duration(milliseconds: 550),
                    curve: Curves.easeOutCubic,
                    widthFactor: safeProgress,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusFull,
                        ),
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFF0566D9),
                            Color(0xFFA078FF),
                            Color(0xFFD0BCFF),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppDimensions.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FadeTransition(
                  opacity: _dotOpacity,
                  child: const _FrequencyDot(color: Color(0xFFA078FF)),
                ),
                const SizedBox(width: AppDimensions.sm),
                _FrequencyDot(
                  color: const Color(0xFFD0BCFF).withValues(alpha: 0.70),
                ),
                const SizedBox(width: AppDimensions.sm),
                _FrequencyDot(
                  color: const Color(0xFFADC6FF).withValues(alpha: 0.50),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'v${AppConstants.appVersion}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: metaColor,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    '•',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: metaColor,
                    ),
                  ),
                ),
                Text(
                  widget.platformStamp,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: metaColor,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FrequencyDot extends StatelessWidget {
  const _FrequencyDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}
