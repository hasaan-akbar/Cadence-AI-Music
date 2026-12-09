import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../shared/enums/music_language.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../settings/providers/settings_provider.dart';
import '../providers/onboarding_provider.dart';
import '../widgets/onboarding_indicator.dart';
import '../widgets/onboarding_page.dart';
import '../widgets/welcome_hero_showcase.dart';

/// Multi-step onboarding experience (SRS FR-ONB-01 & FR-ONB-02).
///
/// Guides first-time and returning users through Cadence AI's acoustic engine,
/// initial music interests/sound archetypes, and language preferences before
/// persisting preferences (when authenticated) and routing to Home or Auth.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.onboardingProvider});

  /// Optional externally supplied provider (useful for tests or custom wiring).
  final OnboardingProvider? onboardingProvider;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const List<String> _soundArchetypes = <String>[
    'Lo-Fi',
    'Synthwave',
    'Binaural Focus',
    'Acoustic Soul',
    'Pop',
    'Hip-Hop',
    'Electronic',
    'Classical',
    'Urdu & Ghazal',
    'Bollywood',
    'Punjabi',
    'Sufi',
  ];

  late final PageController _pageController;
  late final OnboardingProvider _provider;
  late final bool _ownsProvider;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    if (widget.onboardingProvider != null) {
      _provider = widget.onboardingProvider!;
      _ownsProvider = false;
    } else {
      _provider = OnboardingProvider(
        authProvider: _tryRead<AuthProvider>(context),
        settingsProvider: _tryRead<SettingsProvider>(context),
      );
      _ownsProvider = true;
    }
  }

  T? _tryRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    if (_ownsProvider) {
      _provider.dispose();
    }
    super.dispose();
  }

  Future<void> _goToPage(int index) async {
    final target = index.clamp(0, OnboardingProvider.totalPages - 1);
    _provider.setPage(target);
    if (_pageController.hasClients) {
      await _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _handleNextOrComplete() async {
    if (!_provider.isLastPage) {
      await _goToPage(_provider.currentPage + 1);
      return;
    }
    final destination = await _provider.completeOnboarding();
    if (!mounted || destination == null) return;
    _navigateTo(destination);
  }

  Future<void> _handleSkip() async {
    final destination = await _provider.skipOnboarding();
    if (!mounted || destination == null) return;
    _navigateTo(destination);
  }

  void _navigateTo(String route) {
    if (route == RouteNames.home) {
      Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false);
      return;
    }
    Navigator.of(context).pushReplacementNamed(route);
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
        child: AnimatedBuilder(
          animation: _provider,
          builder: (context, _) {
            final state = _provider.state;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppDimensions.md,
                    AppDimensions.xs,
                    AppDimensions.md,
                    AppDimensions.xs,
                  ),
                  child: _OnboardingTopBar(
                    currentStep: state.currentPage + 1,
                    totalSteps: OnboardingProvider.totalPages,
                    isSubmitting: state.isSubmitting,
                    onSkip: _handleSkip,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.md,
                  ),
                  child: _StepProgressBar(progress: _provider.progress),
                ),
                const SizedBox(height: AppDimensions.xs),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: _provider.setPage,
                    children: [
                      _buildShowcasePage(context),
                      _buildGenreSelectionPage(context, state.selectedGenres),
                      _buildLanguageAndPrivacyPage(
                        context,
                        state.preferredLanguage,
                      ),
                    ],
                  ),
                ),
                if (state.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimensions.md,
                      0,
                      AppDimensions.md,
                      AppDimensions.sm,
                    ),
                    child: _OnboardingErrorBanner(
                      message: state.errorMessage!,
                      onDismiss: _provider.clearError,
                    ),
                  ),
                _OnboardingFooterDock(
                  currentPage: state.currentPage,
                  totalPages: OnboardingProvider.totalPages,
                  isFirstPage: _provider.isFirstPage,
                  isLastPage: _provider.isLastPage,
                  isAuthenticated: _provider.isAuthenticated,
                  isSubmitting: state.isSubmitting,
                  onSelectPage: _goToPage,
                  onBack: () => _goToPage(state.currentPage - 1),
                  onPrimaryAction: _handleNextOrComplete,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildShowcasePage(BuildContext context) {
    return OnboardingPage(
      title: 'Music that evolves with your ',
      titleAccent: 'cognitive rhythm',
      description:
          'Experience real-time neural soundscapes, AI-prompted stem '
          'generation, and hyper-personalized discovery engineered for deep '
          'focus and pure resonance.',
      visual: WelcomeHeroShowcase(
        activeSlide: 0,
        onSwipeSlide: (delta) {
          if (delta > 0) {
            _goToPage(1);
          }
        },
      ),
      content: const Row(
        children: [
          Expanded(
            child: _HighlightBadge(
              icon: Icons.psychology_outlined,
              iconColor: Color(0xFFD0BCFF),
              label: 'FOCUS MODE',
              value: 'Theta 6.5 Hz',
            ),
          ),
          SizedBox(width: AppDimensions.sm),
          Expanded(
            child: _HighlightBadge(
              icon: Icons.equalizer,
              iconColor: Color(0xFFADC6FF),
              label: 'STEM ENGINE',
              value: 'Lossless 24-bit',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGenreSelectionPage(
    BuildContext context,
    Set<String> selectedGenres,
  ) {
    final theme = Theme.of(context);
    final count = selectedGenres.length;

    return OnboardingPage(
      icon: Icons.auto_awesome,
      eyebrow: 'Step 2 • Sound Archetypes',
      title: 'Shape your ',
      titleAccent: 'sonic identity',
      description:
          'Select the genres and acoustic moods you enjoy most so Cadence can '
          'tailor discovery feeds and AI playlists from day one.',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pick your favorites (optional)',
                  style: theme.textTheme.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppDimensions.sm),
              Text(
                count == 0 ? 'None selected' : '$count selected',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: count > 0
                      ? const Color(0xFFD0BCFF)
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.md),
          Wrap(
            spacing: AppDimensions.sm,
            runSpacing: AppDimensions.sm,
            children: [
              for (final genre in _soundArchetypes)
                FilterChip(
                  label: Text(genre),
                  selected: selectedGenres.contains(genre),
                  onSelected: (_) => _provider.toggleGenre(genre),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageAndPrivacyPage(
    BuildContext context,
    MusicLanguage selectedLanguage,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    return OnboardingPage(
      icon: Icons.translate,
      eyebrow: 'Step 3 • Language & Privacy',
      title: 'Lyrics that speak ',
      titleAccent: 'your language',
      description:
          'Choose your primary listening and lyric transliteration language. '
          'You can change this anytime in Settings.',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppDimensions.sm,
            runSpacing: AppDimensions.sm,
            children: [
              for (final language in MusicLanguage.values)
                ChoiceChip(
                  label: Text(language.displayName),
                  selected: selectedLanguage == language,
                  onSelected: (_) => _provider.setPreferredLanguage(language),
                ),
            ],
          ),
          const SizedBox(height: AppDimensions.lg),
          Container(
            padding: const EdgeInsets.all(AppDimensions.md),
            decoration: BoxDecoration(
              color: cardSurface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              border: Border.all(
                color: (isDark ? AppColors.border : AppColors.borderLight)
                    .withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.shield_outlined,
                  size: 20,
                  color: Color(0xFF4AE176),
                ),
                const SizedBox(width: AppDimensions.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Permissions on your terms',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Cadence only requests microphone, storage, or '
                        'notification permissions when you use a feature that '
                        'requires them.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingTopBar extends StatelessWidget {
  const _OnboardingTopBar({
    required this.currentStep,
    required this.totalSteps,
    required this.isSubmitting,
    required this.onSkip,
  });

  final int currentStep;
  final int totalSteps;
  final bool isSubmitting;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final badgeSurface = isDark ? const Color(0xFF292933) : AppColors.cardLight;
    final mutedColor = isDark
        ? const Color(0xFF958EA0)
        : AppColors.textSecondaryLight;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: badgeSurface,
                borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
              ),
              child: const Icon(
                Icons.graphic_eq,
                size: 20,
                color: Color(0xFFD0BCFF),
              ),
            ),
            const SizedBox(width: AppDimensions.sm),
            Text(
              'CADENCE',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6,
              ),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$currentStep / $totalSteps',
              style: theme.textTheme.labelMedium?.copyWith(color: mutedColor),
            ),
            const SizedBox(width: AppDimensions.xs),
            TextButton(
              onPressed: isSubmitting ? null : onSkip,
              style: TextButton.styleFrom(
                foregroundColor: mutedColor,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                minimumSize: const Size(48, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
              ),
              child: Text(
                'Skip',
                style: theme.textTheme.labelMedium?.copyWith(color: mutedColor),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StepProgressBar extends StatelessWidget {
  const _StepProgressBar({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor = isDark ? const Color(0xFF292933) : AppColors.borderLight;

    return Semantics(
      label: 'Onboarding progress',
      value: '${(progress * 100).round()}%',
      child: Container(
        height: 3,
        width: double.infinity,
        decoration: BoxDecoration(
          color: trackColor,
          borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
        ),
        clipBehavior: Clip.antiAlias,
        child: Align(
          alignment: Alignment.centerLeft,
          child: AnimatedFractionallySizedBox(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            widthFactor: progress.clamp(0.0, 1.0),
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF0566D9),
                    Color(0xFFA078FF),
                    Color(0xFFD0BCFF),
                  ],
                ),
              ),
              child: SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

class _HighlightBadge extends StatelessWidget {
  const _HighlightBadge({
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

class _OnboardingErrorBanner extends StatelessWidget {
  const _OnboardingErrorBanner({
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 18, color: AppColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(Icons.close, size: 16),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            tooltip: 'Dismiss',
          ),
        ],
      ),
    );
  }
}

class _OnboardingFooterDock extends StatelessWidget {
  const _OnboardingFooterDock({
    required this.currentPage,
    required this.totalPages,
    required this.isFirstPage,
    required this.isLastPage,
    required this.isAuthenticated,
    required this.isSubmitting,
    required this.onSelectPage,
    required this.onBack,
    required this.onPrimaryAction,
  });

  final int currentPage;
  final int totalPages;
  final bool isFirstPage;
  final bool isLastPage;
  final bool isAuthenticated;
  final bool isSubmitting;
  final ValueChanged<int> onSelectPage;
  final VoidCallback onBack;
  final VoidCallback onPrimaryAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final noteColor = isDark
        ? const Color(0xFF958EA0)
        : AppColors.textSecondaryLight;

    final primaryLabel = isLastPage
        ? (isAuthenticated ? 'Complete Setup' : 'Get Started')
        : 'Next';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.xs,
        AppDimensions.md,
        AppDimensions.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: OnboardingIndicator(
              itemCount: totalPages,
              currentIndex: currentPage,
              onSelected: isSubmitting ? null : onSelectPage,
            ),
          ),
          const SizedBox(height: AppDimensions.md),
          Row(
            children: [
              if (!isFirstPage) ...[
                SizedBox(
                  height: 52,
                  child: OutlinedButton(
                    onPressed: isSubmitting ? null : onBack,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: secondaryBg,
                      foregroundColor: theme.colorScheme.onSurface,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      side: BorderSide(
                        color:
                            (isDark ? AppColors.border : AppColors.borderLight)
                                .withValues(alpha: 0.55),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                      ),
                    ),
                    child: const Text('Back'),
                  ),
                ),
                const SizedBox(width: AppDimensions.sm),
              ],
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: isSubmitting ? null : onPrimaryAction,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFA078FF),
                      foregroundColor: const Color(0xFF23005C),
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
                    child: isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Color(0xFF23005C),
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  primaryLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.arrow_forward, size: 20),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.sm),
          Text(
            'Cadence Adaptive Spatial Engine v${AppConstants.appVersion}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: noteColor,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
