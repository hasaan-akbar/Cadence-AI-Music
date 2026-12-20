import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/cadence_logo_widget.dart';
import '../widgets/onboarding_indicator.dart';
import '../widgets/welcome_hero_showcase.dart';

/// Welcome / Onboarding landing screen (SRS Screen 29, P0).
///
/// Reproduces the nocturnal Cadence AI welcome experience with interactive
/// layered hero artwork, swipeable feature slides, acoustic calibration badges,
/// and direct entry points to account creation and existing-account sign-in.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const List<_WelcomeSlide> _slides = <_WelcomeSlide>[
    _WelcomeSlide(
      headlinePrefix: 'Music that evolves with your ',
      headlineAccent: 'cognitive rhythm',
      description:
          'Experience real-time neural soundscapes, AI-prompted stem '
          'generation, and hyper-personalized discovery engineered for deep '
          'focus and pure resonance.',
      leftBadgeIcon: Icons.psychology_outlined,
      leftBadgeLabel: 'FOCUS MODE',
      leftBadgeValue: 'Theta 6.5 Hz',
      rightBadgeIcon: Icons.equalizer,
      rightBadgeLabel: 'STEM ENGINE',
      rightBadgeValue: 'Lossless 24-bit',
    ),
    _WelcomeSlide(
      headlinePrefix: 'Music that speaks ',
      headlineAccent: 'your language',
      description:
          'Follow synchronized lyrics in Roman Urdu, Hindi, and Punjabi with '
          'instant transliteration and AI-assisted lyric exploration.',
      leftBadgeIcon: Icons.translate,
      leftBadgeLabel: 'LYRICS ENGINE',
      leftBadgeValue: 'Multi-Script',
      rightBadgeIcon: Icons.auto_awesome,
      rightBadgeLabel: 'AI ASSISTANT',
      rightBadgeValue: 'Instant Mixes',
    ),
    _WelcomeSlide(
      headlinePrefix: 'Curated sound built for ',
      headlineAccent: 'every moment',
      description:
          'Build personal playlists, tune studio-grade EQ profiles, and carry '
          'your favorite tracks seamlessly across sessions.',
      leftBadgeIcon: Icons.queue_music,
      leftBadgeLabel: 'PLAYLISTS',
      leftBadgeValue: 'AI & Personal',
      rightBadgeIcon: Icons.spatial_audio_off_outlined,
      rightBadgeLabel: 'SPATIAL AUDIO',
      rightBadgeValue: '96kHz Ready',
    ),
  ];

  int _currentSlide = 0;

  void _selectSlide(int index) {
    final clamped = index.clamp(0, _slides.length - 1);
    if (clamped != _currentSlide) {
      setState(() => _currentSlide = clamped);
    }
  }

  void _stepSlide(int delta) {
    final next = (_currentSlide + delta).clamp(0, _slides.length - 1);
    if (next != _currentSlide) {
      setState(() => _currentSlide = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final slide = _slides[_currentSlide];

    return Scaffold(
      backgroundColor: canvasColor,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.md,
                  AppDimensions.xs,
                  AppDimensions.md,
                  AppDimensions.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TopBrandBar(
                      onSkip: () =>
                          Navigator.of(context).pushNamed(RouteNames.signIn),
                    ),
                    const SizedBox(height: AppDimensions.xs),
                    WelcomeHeroShowcase(
                      activeSlide: _currentSlide,
                      onSwipeSlide: _stepSlide,
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OnboardingIndicator(
                        itemCount: _slides.length,
                        currentIndex: _currentSlide,
                        onSelected: _selectSlide,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    AnimatedSwitcher(
                      duration: AppConstants.defaultAnimationDuration,
                      child: _SlideContent(
                        key: ValueKey<int>(_currentSlide),
                        slide: slide,
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(height: AppDimensions.md),
                    _ActionDock(
                      onGetStarted: () =>
                          Navigator.of(context)
                              .pushNamed(RouteNames.createAccount),
                      onSignIn: () =>
                          Navigator.of(context).pushNamed(RouteNames.signIn),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeSlide {
  const _WelcomeSlide({
    required this.headlinePrefix,
    required this.headlineAccent,
    required this.description,
    required this.leftBadgeIcon,
    required this.leftBadgeLabel,
    required this.leftBadgeValue,
    required this.rightBadgeIcon,
    required this.rightBadgeLabel,
    required this.rightBadgeValue,
  });

  final String headlinePrefix;
  final String headlineAccent;
  final String description;
  final IconData leftBadgeIcon;
  final String leftBadgeLabel;
  final String leftBadgeValue;
  final IconData rightBadgeIcon;
  final String rightBadgeLabel;
  final String rightBadgeValue;
}

class _TopBrandBar extends StatelessWidget {
  const _TopBrandBar({required this.onSkip});

  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final skipColor = isDark
        ? const Color(0xFF958EA0)
        : AppColors.textSecondaryLight;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CadenceLogoWidget(
              width: 52,
              height: 52,
              showFrame: true,
              showGlow: true,
              borderRadius: 14,
              padding: EdgeInsets.all(2),
            ),
            const SizedBox(width: AppDimensions.sm + 2),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'CADENCE',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.6,
                  ),
                ),
                Text(
                  'AI MUSIC STREAMING',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: skipColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.1,
                  ),
                ),
              ],
            ),
          ],
        ),
        TextButton(
          onPressed: onSkip,
          style: TextButton.styleFrom(
            foregroundColor: skipColor,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            minimumSize: const Size(48, 36),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
            ),
          ),
          child: Text(
            'Skip',
            style: theme.textTheme.labelMedium?.copyWith(color: skipColor),
          ),
        ),
      ],
    );
  }
}

class _SlideContent extends StatelessWidget {
  const _SlideContent({super.key, required this.slide});

  final _WelcomeSlide slide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = isDark ? const Color(0xFFD0BCFF) : AppColors.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: slide.headlinePrefix,
            children: [
              TextSpan(
                text: slide.headlineAccent,
                style: TextStyle(
                  color: accentColor,
                  fontStyle: FontStyle.italic,
                ),
              ),
              const TextSpan(text: '.'),
            ],
          ),
          style: theme.textTheme.headlineMedium?.copyWith(
            fontSize: 26,
            height: 1.28,
            letterSpacing: -0.25,
          ),
        ),
        const SizedBox(height: AppDimensions.sm),
        Text(
          slide.description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        const SizedBox(height: AppDimensions.md),
        Row(
          children: [
            Expanded(
              child: _AcousticFeatureCard(
                icon: slide.leftBadgeIcon,
                iconColor: const Color(0xFFD0BCFF),
                label: slide.leftBadgeLabel,
                value: slide.leftBadgeValue,
              ),
            ),
            const SizedBox(width: AppDimensions.sm),
            Expanded(
              child: _AcousticFeatureCard(
                icon: slide.rightBadgeIcon,
                iconColor: const Color(0xFFADC6FF),
                label: slide.rightBadgeLabel,
                value: slide.rightBadgeValue,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AcousticFeatureCard extends StatelessWidget {
  const _AcousticFeatureCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final labelColor = isDark
        ? const Color(0xFF958EA0)
        : AppColors.textSecondaryLight;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: (isDark ? AppColors.border : AppColors.borderLight).withValues(
            alpha: 0.45,
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: labelColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: theme.textTheme.titleSmall?.copyWith(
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
    );
  }
}

class _ActionDock extends StatelessWidget {
  const _ActionDock({required this.onGetStarted, required this.onSignIn});

  final VoidCallback onGetStarted;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final noteColor = isDark
        ? const Color(0xFF958EA0)
        : AppColors.textSecondaryLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 54,
          child: ElevatedButton(
            onPressed: onGetStarted,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFA078FF),
              foregroundColor: const Color(0xFF23005C),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
              textStyle: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Get Started'),
                SizedBox(width: 6),
                Icon(Icons.arrow_forward, size: 20),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppDimensions.sm + 2),
        SizedBox(
          height: 48,
          child: OutlinedButton(
            onPressed: onSignIn,
            style: OutlinedButton.styleFrom(
              backgroundColor: secondaryBg,
              foregroundColor: theme.colorScheme.onSurface,
              side: BorderSide(
                color: (isDark ? AppColors.border : AppColors.borderLight)
                    .withValues(alpha: 0.55),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              ),
              textStyle: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('I already have an account'),
          ),
        ),
        const SizedBox(height: AppDimensions.sm + 2),
        Text(
          'By continuing you acknowledge Cadence Adaptive Spatial Engine '
          'v${AppConstants.appVersion}',
          style: theme.textTheme.labelSmall?.copyWith(
            color: noteColor,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
