import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/subscription_model.dart';
import '../models/subscription_plan_model.dart';
import '../providers/subscription_provider.dart';
import '../widgets/subscription_plan_card.dart';

/// Cadence AI Pro Membership screen (SRS FR-SUB-01, FR-SUB-02, BR-016, §8.2,
/// Screen 33; Stitch `cadence_ai_pro_membership`).
///
/// Displays backend-fetched subscription tiers, monthly/annual pricing toggle,
/// comparison matrix, verified MongoDB entitlement status & monthly AI Studio
/// usage, one-time 14-day Pro trial activation, confirmed cancellation, and
/// live server-side entitlement verification.
class MembershipScreen extends StatefulWidget {
  const MembershipScreen({
    super.key,
    this.subscriptionProvider,
    this.authProvider,
    this.playerProvider,
  });

  final SubscriptionProvider? subscriptionProvider;
  final AuthProvider? authProvider;
  final PlayerProvider? playerProvider;

  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> {
  SubscriptionProvider? _ownedProvider;
  SubscriptionProvider? _activeProvider;
  AuthProvider? _activeAuthProvider;
  PlayerProvider? _activePlayerProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _activeAuthProvider =
        widget.authProvider ?? _maybeRead<AuthProvider>(context);
    _activePlayerProvider =
        widget.playerProvider ?? _maybeRead<PlayerProvider>(context);

    if (_activeProvider == null) {
      final inherited = _maybeRead<SubscriptionProvider>(context);
      if (widget.subscriptionProvider != null) {
        _activeProvider = widget.subscriptionProvider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = SubscriptionProvider(
          readAccessToken: _activeAuthProvider?.getAccessToken,
        );
        _activeProvider = _ownedProvider;
      }

      final provider = _activeProvider!;
      if (!provider.hasLoadedOnce && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadMembership();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _ownedProvider?.dispose();
    super.dispose();
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  void _showFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handlePlanSelection(
    SubscriptionProvider provider,
    SubscriptionPlanModel plan,
  ) async {
    if (!provider.isAuthenticated) {
      await Navigator.of(context).pushNamed(RouteNames.signIn);
      return;
    }

    if (plan.id == 'pro' && provider.isTrialEligible && plan.trialDays > 0) {
      final ok = await provider.startProTrial();
      if (!mounted) return;
      if (ok) {
        _showFeedback('Your 14-day Cadence Pro trial is now active.');
      } else if (provider.errorMessage != null) {
        _showFeedback(provider.errorMessage!);
      }
      return;
    }

    await Navigator.of(context).pushNamed(
      RouteNames.checkout,
      arguments: CheckoutRouteArgs(
        planId: plan.id,
        billingCycle: provider.billingCycle,
      ),
    );
  }

  Future<void> _handleCancelMembership(SubscriptionProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Cancel membership?'),
          content: const Text(
            'Your Cadence Pro trial or membership will be canceled and premium backend entitlements will revert to Cadence Free.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Keep Plan'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              child: const Text('Cancel Membership'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    final ok = await provider.cancelMembership(immediate: true);
    if (!mounted) return;
    if (ok) {
      _showFeedback('Membership canceled. Account reverted to Cadence Free.');
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  Future<void> _handleVerifyEntitlement(SubscriptionProvider provider) async {
    final result = await provider.verifyEntitlement('hires_audio');
    if (!mounted) return;
    if (result != null) {
      _showFeedback(result.reason);
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scaffoldBg = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable?>[
        provider,
        _activePlayerProvider,
      ]),
      builder: (BuildContext context, _) {
        final hasMiniPlayer = _activePlayerProvider?.state.currentTrack != null;

        return Scaffold(
          backgroundColor: scaffoldBg,
          appBar: AppBar(
            backgroundColor: scaffoldBg,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text(
              'Pro Membership',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            actions: <Widget>[
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: IconButton(
                  tooltip: 'Verify server entitlement',
                  onPressed: (!provider.isAuthenticated || provider.isMutating)
                      ? null
                      : () => _handleVerifyEntitlement(provider),
                  icon: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF292933)
                          : theme.colorScheme.surfaceContainerHighest,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      provider.isPremium
                          ? Icons.verified_user_rounded
                          : Icons.lock_outline_rounded,
                      size: 18,
                      color: provider.isPremium
                          ? (isDark
                                ? const Color(0xFF4AE176)
                                : AppColors.success)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: IconButton(
                  tooltip: provider.isAuthenticated ? 'Profile' : 'Sign In',
                  onPressed: () {
                    Navigator.of(context).pushNamed(
                      provider.isAuthenticated
                          ? RouteNames.profile
                          : RouteNames.signIn,
                    );
                  },
                  icon: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFFD0BCFF)
                          : AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.person_rounded,
                      size: 18,
                      color: isDark ? const Color(0xFF3C0091) : Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: Stack(
              children: <Widget>[
                _buildBody(context, provider, hasMiniPlayer),
                if (hasMiniPlayer)
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: MiniPlayer(),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    SubscriptionProvider provider,
    bool hasMiniPlayer,
  ) {
    if (provider.isLoading && provider.plans.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.errorMessage != null && provider.plans.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.cloud_off_rounded,
                size: 40,
                color: AppColors.error,
              ),
              const SizedBox(height: 12),
              Text(
                provider.errorMessage!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => provider.loadMembership(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final bottomPadding = hasMiniPlayer ? 112.0 : 36.0;

    return RefreshIndicator(
      onRefresh: () => provider.loadMembership(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPadding),
        children: <Widget>[
          _buildStatusStrip(context, provider),
          if (provider.errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            _buildNoticeBanner(context, provider.errorMessage!),
          ],
          const SizedBox(height: 20),
          _buildHeroHeader(context, provider),
          const SizedBox(height: 24),
          for (final plan in provider.plans) ...<Widget>[
            SubscriptionPlanCard(
              plan: plan,
              billingCycle: provider.billingCycle,
              isCurrentPlan:
                  provider.isAuthenticated && provider.currentPlanId == plan.id,
              isTrialEligible: provider.isTrialEligible,
              isBusy: provider.isMutating,
              ctaLabel: !provider.isAuthenticated && !plan.isFree
                  ? 'Sign In to Choose ${plan.name}'
                  : null,
              footerNote:
                  plan.id == 'pro' && plan.trialDays > 0 && !provider.isPremium
                  ? (provider.isAuthenticated && !provider.isTrialEligible
                        ? '14-day trial already redeemed on this account'
                        : 'Includes ${plan.trialDays}-day trial • Cancel anytime')
                  : null,
              onSelect: () => _handlePlanSelection(provider, plan),
            ),
            const SizedBox(height: 16),
          ],
          if (provider.comparisonMatrix.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            _buildSpecMatrix(context, provider.comparisonMatrix),
            const SizedBox(height: 20),
          ],
          if (provider.isAuthenticated &&
              provider.subscription != null) ...<Widget>[
            _buildEntitlementStatusCard(
              context,
              provider,
              provider.subscription!,
            ),
            const SizedBox(height: 20),
          ] else ...<Widget>[
            _buildGuestSignInBanner(context),
            const SizedBox(height: 20),
          ],
          _buildFooterGuarantees(context, provider),
        ],
      ),
    );
  }

  Widget _buildStatusStrip(
    BuildContext context,
    SubscriptionProvider provider,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sub = provider.subscription;

    final String statusText;
    final String rightBadge;
    final Color dotColor;

    if (!provider.isAuthenticated || sub == null) {
      statusText = 'GUEST PREVIEW • SIGN IN FOR ENTITLEMENT';
      rightBadge = 'Sign In';
      dotColor = AppColors.warning;
    } else if (sub.isTrialing) {
      statusText = '${sub.planName.toUpperCase()} • TRIAL ACTIVE';
      rightBadge = sub.renewsAt != null
          ? 'Ends ${_shortDate(sub.renewsAt!)}'
          : 'Trialing';
      dotColor = isDark ? const Color(0xFF4AE176) : AppColors.success;
    } else if (sub.isPremium) {
      statusText = '${sub.planName.toUpperCase()} • ACTIVE';
      rightBadge = sub.renewsAt != null
          ? 'Renews ${_shortDate(sub.renewsAt!)}'
          : 'Verified';
      dotColor = isDark ? const Color(0xFF4AE176) : AppColors.success;
    } else {
      statusText = 'CADENCE FREE • ACTIVE';
      rightBadge = sub.trialEligible ? 'Eligible for Trial' : 'Standard Tier';
      dotColor = isDark ? const Color(0xFF4AE176) : AppColors.success;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B1B24) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2C2B3B)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: isDark
                    ? const Color(0xFFCBC3D7)
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFFA078FF).withValues(alpha: 0.22)
                  : AppColors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              rightBadge,
              style: theme.textTheme.labelSmall?.copyWith(
                color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
                fontWeight: FontWeight.w700,
                fontSize: 10.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroHeader(BuildContext context, SubscriptionProvider provider) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryText = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Column(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF292933)
                : theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.spatial_audio_rounded,
                size: 16,
                color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Cadence Audio Engine',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: secondaryText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Elevate to Lossless Studio Audio',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Unlock server-authorized Hi-Res audio streaming, unlimited AI Studio stem isolation, and expanded offline downloads.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: secondaryText,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 20),
        _BillingCycleSwitcher(
          billingCycle: provider.billingCycle,
          onChanged: provider.setBillingCycle,
        ),
      ],
    );
  }

  Widget _buildSpecMatrix(
    BuildContext context,
    List<SubscriptionSpecRow> rows,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headerBg = isDark
        ? const Color(0xFF292933)
        : theme.colorScheme.surfaceContainerHighest;
    final rowEvenBg = isDark
        ? const Color(0xFF1F1F28)
        : theme.colorScheme.surface;
    final rowOddBg = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surfaceContainerLow;
    final borderColor = isDark
        ? const Color(0xFF2C2B3B)
        : theme.colorScheme.outlineVariant;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Plan Comparison',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              'Feature Matrix',
              style: theme.textTheme.labelSmall?.copyWith(color: muted),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: <Widget>[
              Container(
                color: headerBg,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      flex: 3,
                      child: Text(
                        'FEATURE',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'FREE',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'PRO',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isDark
                              ? const Color(0xFFD0BCFF)
                              : AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'STUDIO',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isDark
                              ? const Color(0xFFADC6FF)
                              : AppColors.secondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < rows.length; i++)
                Container(
                  color: i.isEven ? rowEvenBg : rowOddBg,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        flex: 3,
                        child: Text(
                          rows[i].feature,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          rows[i].free,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          rows[i].pro,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? const Color(0xFFD0BCFF)
                                : AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          rows[i].studio,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? const Color(0xFFADC6FF)
                                : AppColors.secondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEntitlementStatusCard(
    BuildContext context,
    SubscriptionProvider provider,
    SubscriptionModel sub,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF292933)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF34343E)
        : theme.colorScheme.outlineVariant;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;
    final stemQuotaLabel = sub.usage.monthlyStemLimit == null
        ? '${sub.usage.monthlyStemsUsed} used this month (Unlimited)'
        : '${sub.usage.monthlyStemsUsed} / ${sub.usage.monthlyStemLimit} used this month';
    final check = provider.lastEntitlementCheck;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.verified_user_outlined,
                size: 18,
                color: isDark ? const Color(0xFF4AE176) : AppColors.success,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'SERVER-VERIFIED ENTITLEMENT',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark ? const Color(0xFF4AE176) : AppColors.success,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${sub.planName} (${sub.status.toUpperCase()})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'AI Stem Quota: $stemQuotaLabel • Max Audio Quality: ${sub.usage.maxAudioQuality.toUpperCase()}',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          if (check != null) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: (check.allowed ? AppColors.success : AppColors.warning)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    check.allowed
                        ? Icons.check_circle_outline_rounded
                        : Icons.lock_outline_rounded,
                    size: 16,
                    color: check.allowed
                        ? (isDark ? const Color(0xFF4AE176) : AppColors.success)
                        : AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(check.reason, style: theme.textTheme.bodySmall),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: <Widget>[
              OutlinedButton(
                key: const ValueKey<String>('verify_entitlement_btn'),
                onPressed: provider.isMutating
                    ? null
                    : () => _handleVerifyEntitlement(provider),
                child: const Text('Verify Hi-Res Access'),
              ),
              if (sub.isPremium)
                TextButton(
                  key: const ValueKey<String>('cancel_membership_btn'),
                  onPressed: provider.isMutating
                      ? null
                      : () => _handleCancelMembership(provider),
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  child: const Text('Cancel Membership'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGuestSignInBanner(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F1F28) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2C2B3B)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Sign in to manage membership',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Entitlements and trial eligibility are verified per account on the Cadence AI server.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? const Color(0xFFCBC3D7)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            key: const ValueKey<String>('guest_membership_sign_in_btn'),
            onPressed: () => Navigator.of(context).pushNamed(RouteNames.signIn),
            child: const Text('Sign In'),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterGuarantees(
    BuildContext context,
    SubscriptionProvider provider,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Column(
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.verified_user_rounded,
                  size: 16,
                  color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Server-Verified Access',
                  style: theme.textTheme.labelMedium?.copyWith(color: muted),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.lock_reset_rounded,
                  size: 16,
                  color: isDark ? const Color(0xFF4AE176) : AppColors.success,
                ),
                const SizedBox(width: 6),
                Text(
                  'Cancel Anytime',
                  style: theme.textTheme.labelMedium?.copyWith(color: muted),
                ),
              ],
            ),
          ],
        ),
        if (provider.billing.statusMessage.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            provider.billing.statusMessage,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: muted,
              fontSize: 11.5,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildNoticeBanner(BuildContext context, String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: AppColors.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  static String _shortDate(DateTime date) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final local = date.toLocal();
    return '${months[local.month - 1]} ${local.day}';
  }
}

class _BillingCycleSwitcher extends StatelessWidget {
  const _BillingCycleSwitcher({
    required this.billingCycle,
    required this.onChanged,
  });

  final String billingCycle;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isAnnual = billingCycle == 'annual';
    final bg = isDark
        ? const Color(0xFF292933)
        : theme.colorScheme.surfaceContainerHighest;
    final activeBg = isDark ? const Color(0xFFD0BCFF) : AppColors.primary;
    final activeFg = isDark ? const Color(0xFF3C0091) : Colors.white;
    final inactiveFg = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      constraints: const BoxConstraints(maxWidth: 340),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Material(
              color: !isAnnual ? activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                key: const ValueKey<String>('billing_cycle_monthly'),
                borderRadius: BorderRadius.circular(999),
                onTap: () => onChanged('monthly'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'Monthly',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: !isAnnual ? activeFg : inactiveFg,
                      fontWeight: !isAnnual ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Material(
              color: isAnnual ? activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                key: const ValueKey<String>('billing_cycle_annual'),
                borderRadius: BorderRadius.circular(999),
                onTap: () => onChanged('annual'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 6,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          'Annual',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: isAnnual ? activeFg : inactiveFg,
                            fontWeight: isAnnual
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isAnnual
                              ? activeFg
                              : (isDark
                                    ? const Color(0xFF3C0091)
                                    : AppColors.primary),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'SAVE 20%',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isAnnual ? activeBg : Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 9,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
