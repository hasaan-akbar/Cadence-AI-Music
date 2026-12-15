import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/subscription_plan_model.dart';
import '../providers/subscription_provider.dart';
import '../widgets/payment_method_tile.dart';

/// Cadence AI Checkout and Payment screen (SRS Screen 09, §11.1, FR-SUB-01,
/// FR-SUB-02, BR-011, BR-016; Stitch `cadence_ai_checkout_and_payment`).
///
/// Security & truthfulness guarantees:
/// - **Never collects, transmits, or stores raw card numbers, CVVs, or expiry
///   dates.** Card checkout uses provider-hosted tokenization only.
/// - **Never trusts client-submitted payment success.** Entitlements activate
///   strictly via signed server-side webhooks (`POST /api/v1/subscriptions/webhook`)
///   or the one-time server-validated 14-day Pro trial (`POST /api/v1/subscriptions/trial`).
/// - **Clearly surfaces payment gateway dependency** when `PAYMENT_PROVIDER` /
///   `PAYMENT_WEBHOOK_SECRET` are not configured on the backend rather than
///   faking a successful charge.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    super.key,
    this.initialPlanId = 'pro',
    this.initialBillingCycle = 'annual',
    this.subscriptionProvider,
    this.authProvider,
    this.playerProvider,
  });

  final String initialPlanId;
  final String initialBillingCycle;
  final SubscriptionProvider? subscriptionProvider;
  final AuthProvider? authProvider;
  final PlayerProvider? playerProvider;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  static const List<({String code, String label})> _countries =
      <({String code, String label})>[
        (code: 'US', label: 'United States (US)'),
        (code: 'PK', label: 'Pakistan (PK)'),
        (code: 'GB', label: 'United Kingdom (GB)'),
        (code: 'CA', label: 'Canada (CA)'),
        (code: 'DE', label: 'Germany (DE)'),
        (code: 'AU', label: 'Australia (AU)'),
      ];

  final _formKey = GlobalKey<FormState>();
  final _postalController = TextEditingController();

  SubscriptionProvider? _ownedProvider;
  SubscriptionProvider? _activeProvider;
  AuthProvider? _activeAuthProvider;
  PlayerProvider? _activePlayerProvider;

  late String _selectedPlanId;
  String _selectedPaymentMethod = 'google_play';
  String _selectedCountry = 'US';
  bool _loadedTransactions = false;

  @override
  void initState() {
    super.initState();
    _selectedPlanId = widget.initialPlanId == 'studio' ? 'studio' : 'pro';
  }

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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.initialBillingCycle == 'monthly' ||
            widget.initialBillingCycle == 'annual') {
          provider.setBillingCycle(widget.initialBillingCycle);
        }
        if (!provider.hasLoadedOnce && !provider.isLoading) {
          provider.loadMembership().then((_) {
            if (mounted && provider.isAuthenticated && !_loadedTransactions) {
              _loadedTransactions = true;
              provider.loadTransactions();
            }
          });
        } else if (provider.isAuthenticated && !_loadedTransactions) {
          _loadedTransactions = true;
          provider.loadTransactions();
        }
      });
    }
  }

  @override
  void dispose() {
    _postalController.dispose();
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

  SubscriptionPlanModel _resolveSelectedPlan(SubscriptionProvider provider) {
    for (final plan in provider.plans) {
      if (plan.id == _selectedPlanId) return plan;
    }
    return _selectedPlanId == 'studio'
        ? const SubscriptionPlanModel(
            id: 'studio',
            name: 'Cadence Studio',
            priceLabel: '\$23.99 / month',
            tagline: 'High-volume AI Studio synthesis and stem workflows.',
            monthlyPriceUsd: 29.99,
            annualMonthlyPriceUsd: 23.99,
            annualSavingsPercent: 20,
          )
        : const SubscriptionPlanModel(
            id: 'pro',
            name: 'Cadence Pro',
            priceLabel: '\$11.99 / month',
            tagline: 'Lossless & Hi-Res audio and unlimited AI stem isolation.',
            monthlyPriceUsd: 14.99,
            annualMonthlyPriceUsd: 11.99,
            annualSavingsPercent: 20,
            trialDays: 14,
          );
  }

  Future<void> _handlePrimaryAction(
    SubscriptionProvider provider,
    SubscriptionPlanModel plan,
    bool useFreeTrial,
  ) async {
    if (!provider.isAuthenticated) {
      await Navigator.of(context).pushNamed(RouteNames.signIn);
      return;
    }

    if (!(_formKey.currentState?.validate() ?? true)) {
      return;
    }

    if (useFreeTrial) {
      final ok = await provider.startProTrial();
      if (!mounted) return;
      if (ok) {
        _showFeedback('14-day Cadence Pro trial activated on your account.');
      } else if (provider.errorMessage != null) {
        _showFeedback(provider.errorMessage!);
      }
      return;
    }

    final idempotencyKey =
        'chk_${plan.id}_${provider.billingCycle}_${_selectedPaymentMethod}_${DateTime.now().millisecondsSinceEpoch}';
    final tx = await provider.requestCheckout(
      plan.id,
      paymentMethod: _selectedPaymentMethod,
      billingCountry: _selectedCountry,
      billingPostalCode: _postalController.text.trim(),
      idempotencyKey: idempotencyKey,
    );
    if (!mounted) return;
    if (tx != null) {
      _showFeedback(
        'Checkout intent ${tx.transactionId} created. Waiting for verified payment provider confirmation.',
      );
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
        final plan = _resolveSelectedPlan(provider);
        final useFreeTrial =
            plan.id == 'pro' && provider.isTrialEligible && plan.trialDays > 0;

        return Scaffold(
          backgroundColor: scaffoldBg,
          appBar: AppBar(
            backgroundColor: scaffoldBg,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text(
              'Checkout & Payment',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            actions: <Widget>[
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
                _buildBody(
                  context,
                  provider,
                  plan,
                  useFreeTrial,
                  hasMiniPlayer,
                ),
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
    SubscriptionPlanModel plan,
    bool useFreeTrial,
    bool hasMiniPlayer,
  ) {
    if (provider.isLoading && provider.plans.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!provider.isAuthenticated) {
      return _buildGuestGate(context, provider);
    }

    final bottomPadding = hasMiniPlayer ? 112.0 : 32.0;

    return Form(
      key: _formKey,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPadding),
        children: <Widget>[
          _buildSecurityBanner(context, provider),
          if (!provider.billing.paymentProviderConfigured) ...<Widget>[
            const SizedBox(height: 12),
            _buildGatewayDependencyBanner(context, useFreeTrial),
          ],
          if (provider.errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            _buildErrorBanner(context, provider.errorMessage!),
          ],
          const SizedBox(height: 16),
          _buildPlanAndCycleToggle(context, provider),
          const SizedBox(height: 14),
          _buildPlanSummaryCard(context, provider, plan, useFreeTrial),
          const SizedBox(height: 20),
          _buildPaymentMethodsSection(context, provider),
          const SizedBox(height: 20),
          _buildBillingAddressCard(context),
          const SizedBox(height: 16),
          _buildCommitmentNotice(context, provider, plan, useFreeTrial),
          const SizedBox(height: 18),
          _buildCheckoutCtaCard(context, provider, plan, useFreeTrial),
          const SizedBox(height: 22),
          _buildRecentTransactionsSection(context, provider),
        ],
      ),
    );
  }

  Widget _buildGuestGate(BuildContext context, SubscriptionProvider provider) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1F1F28) : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF2C2B3B)
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.lock_outline_rounded,
                size: 40,
                color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
              ),
              const SizedBox(height: 14),
              Text(
                'Sign In to Continue Checkout',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                provider.errorMessage ?? 'Subscription trials and verified billing transactions are bound to your Cadence AI account.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: isDark
                      ? const Color(0xFFCBC3D7)
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed(RouteNames.signIn),
                  child: const Text('Sign In'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSecurityBanner(
    BuildContext context,
    SubscriptionProvider provider,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final configured = provider.billing.paymentProviderConfigured;

    return Container(
      padding: const EdgeInsets.all(12),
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
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.verified_user_outlined,
              size: 18,
              color: isDark ? const Color(0xFF4AE176) : AppColors.success,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'SERVER-VERIFIED CHECKOUT',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark ? const Color(0xFF4AE176) : AppColors.success,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  configured
                      ? 'Verified via ${provider.billing.paymentProvider} • Zero raw card storage'
                      : 'Zero raw card storage • Webhook entitlement verification',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? const Color(0xFFCBC3D7)
                        : theme.colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.shield_outlined,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }

  Widget _buildGatewayDependencyBanner(
    BuildContext context,
    bool useFreeTrial,
  ) {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey<String>('payment_gateway_dependency_banner'),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: AppColors.warning,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Payment Gateway Dependency Required',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: AppColors.warning,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  useFreeTrial
                      ? 'No external payment gateway (PAYMENT_PROVIDER / PAYMENT_WEBHOOK_SECRET) is configured yet for paid charges, so paid billing is disabled. You can still activate the server-managed 14-day Pro trial with \$0.00 due today.'
                      : 'No external payment gateway (PAYMENT_PROVIDER / PAYMENT_WEBHOOK_SECRET) is configured on the server. Paid charges cannot be processed until a real provider is integrated.',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanAndCycleToggle(
    BuildContext context,
    SubscriptionProvider provider,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: <Widget>[
        Expanded(
          child: SegmentedButton<String>(
            segments: const <ButtonSegment<String>>[
              ButtonSegment<String>(value: 'pro', label: Text('Pro')),
              ButtonSegment<String>(value: 'studio', label: Text('Studio')),
            ],
            selected: <String>{_selectedPlanId},
            showSelectedIcon: false,
            onSelectionChanged: (Set<String> next) {
              setState(() {
                _selectedPlanId = next.first;
              });
            },
          ),
        ),
        const SizedBox(width: 10),
        ChoiceChip(
          key: const ValueKey<String>('checkout_cycle_toggle'),
          label: Text(provider.isAnnual ? 'Annual (-20%)' : 'Monthly'),
          selected: provider.isAnnual,
          showCheckmark: false,
          selectedColor: isDark
              ? const Color(0xFFA078FF).withValues(alpha: 0.25)
              : AppColors.primary.withValues(alpha: 0.16),
          onSelected: (_) {
            provider.setBillingCycle(provider.isAnnual ? 'monthly' : 'annual');
          },
        ),
      ],
    );
  }

  Widget _buildPlanSummaryCard(
    BuildContext context,
    SubscriptionProvider provider,
    SubscriptionPlanModel plan,
    bool useFreeTrial,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : theme.colorScheme.surface;
    final innerBg = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surfaceContainerLow;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;
    final accentGreen = isDark ? const Color(0xFF4AE176) : AppColors.success;

    final isAnnual = provider.isAnnual;
    final fullAnnual = plan.monthlyPriceUsd * 12;
    final billedAnnual = plan.annualMonthlyPriceUsd * 12;
    final savings = fullAnnual - billedAnnual;
    final recurringAmount = isAnnual ? billedAnnual : plan.monthlyPriceUsd;
    final dueToday = useFreeTrial ? 0.0 : recurringAmount;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2C2B3B)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  plan.id == 'studio'
                      ? Icons.tune_rounded
                      : Icons.graphic_eq_rounded,
                  color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'MEMBERSHIP PLAN',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isDark
                            ? const Color(0xFFD0BCFF)
                            : AppColors.primary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                    Text(
                      plan.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (useFreeTrial)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${plan.trialDays}-Day Free Trial',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accentGreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          if (plan.tagline.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              plan.tagline,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: innerBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: <Widget>[
                _PriceRow(
                  label: isAnnual
                      ? '${plan.name} (1 Year)'
                      : '${plan.name} (Monthly)',
                  value:
                      '\$${(isAnnual ? fullAnnual : plan.monthlyPriceUsd).toStringAsFixed(2)}',
                ),
                if (isAnnual && savings > 0) ...<Widget>[
                  const SizedBox(height: 8),
                  _PriceRow(
                    label: 'Annual Savings (${plan.annualSavingsPercent}%)',
                    value: '-\$${savings.toStringAsFixed(2)}',
                    highlightColor: accentGreen,
                  ),
                ],
                const SizedBox(height: 8),
                const _PriceRow(
                  label: 'Applicable Tax / VAT',
                  value: 'Calculated at provider',
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Total Due Today',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            useFreeTrial
                                ? 'Trial ends in ${plan.trialDays} days, then \$${recurringAmount.toStringAsFixed(2)}/${isAnnual ? 'yr' : 'mo'}'
                                : 'Billed ${isAnnual ? 'annually' : 'monthly'} after provider verification',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '\$${dueToday.toStringAsFixed(2)}',
                      key: const ValueKey<String>('checkout_total_due_today'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: useFreeTrial ? accentGreen : null,
                        fontWeight: FontWeight.w700,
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

  Widget _buildPaymentMethodsSection(
    BuildContext context,
    SubscriptionProvider provider,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final configured = provider.billing.paymentProviderConfigured;
    final statusNotice = configured
        ? null
        : 'Requires server PAYMENT_PROVIDER integration';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Payment Method',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              'HOSTED ONLY',
              style: theme.textTheme.labelSmall?.copyWith(
                color: isDark
                    ? const Color(0xFFCBC3D7)
                    : theme.colorScheme.onSurfaceVariant,
                letterSpacing: 0.7,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        PaymentMethodTile(
          key: const ValueKey<String>('payment_method_google_play'),
          title: 'Google Play / Google Pay',
          subtitle: 'Platform-verified subscription billing on Android',
          badge: 'Recommended',
          statusLabel: statusNotice,
          icon: Icons.contactless_rounded,
          isSelected: _selectedPaymentMethod == 'google_play',
          onTap: () => setState(() => _selectedPaymentMethod = 'google_play'),
        ),
        const SizedBox(height: 10),
        PaymentMethodTile(
          key: const ValueKey<String>('payment_method_apple_iap'),
          title: 'Apple In-App Purchase',
          subtitle: 'App Store verified subscription entitlement on iOS',
          statusLabel: statusNotice,
          icon: Icons.account_balance_wallet_outlined,
          isSelected: _selectedPaymentMethod == 'apple_iap',
          onTap: () => setState(() => _selectedPaymentMethod = 'apple_iap'),
        ),
        const SizedBox(height: 10),
        PaymentMethodTile(
          key: const ValueKey<String>('payment_method_card'),
          title: 'Credit / Debit Card (Hosted)',
          subtitle:
              'Processed exclusively via payment provider hosted checkout',
          statusLabel: statusNotice,
          icon: Icons.credit_card_rounded,
          isSelected: _selectedPaymentMethod == 'card',
          onTap: () => setState(() => _selectedPaymentMethod = 'card'),
          footer: _selectedPaymentMethod == 'card'
              ? Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF292933)
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 16,
                        color: isDark
                            ? const Color(0xFFD0BCFF)
                            : AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'For your security, Cadence AI never collects or stores raw card numbers, CVVs, or expiry dates. Card entry opens inside the verified payment gateway when configured.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _buildBillingAddressCard(BuildContext context) {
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Billing Region',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(
                Icons.public_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const ValueKey<String>('checkout_country_dropdown'),
            initialValue: _selectedCountry,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Country / Region',
              border: OutlineInputBorder(),
            ),
            items: _countries
                .map(
                  (c) => DropdownMenuItem<String>(
                    value: c.code,
                    child: Text(c.label),
                  ),
                )
                .toList(growable: false),
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _selectedCountry = value);
              }
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey<String>('checkout_postal_field'),
            controller: _postalController,
            decoration: const InputDecoration(
              labelText: 'Postal / ZIP Code (Optional)',
              hintText: 'e.g. 10001',
              border: OutlineInputBorder(),
            ),
            maxLength: 20,
            validator: (String? value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.isEmpty) return null;
              if (trimmed.length < 3) {
                return 'Enter a valid postal code or leave blank.';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCommitmentNotice(
    BuildContext context,
    SubscriptionProvider provider,
    SubscriptionPlanModel plan,
    bool useFreeTrial,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;
    final recurring = provider.isAnnual
        ? '\$${(plan.annualMonthlyPriceUsd * 12).toStringAsFixed(2)} annually'
        : '\$${plan.monthlyPriceUsd.toStringAsFixed(2)} monthly';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1B1B24)
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.info_outline_rounded, size: 16, color: muted),
              const SizedBox(width: 6),
              Text(
                'SUBSCRIPTION TERMS',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            useFreeTrial
                ? 'Starting the ${plan.trialDays}-day ${plan.name} trial activates server-verified premium entitlements immediately with \$0.00 due today. Paid renewals ($recurring) require a configured payment provider and can be canceled anytime.'
                : 'Paid subscriptions ($recurring) are activated only after server-side webhook verification from the configured payment provider. Client confirmation alone never grants paid access.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: muted,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckoutCtaCard(
    BuildContext context,
    SubscriptionProvider provider,
    SubscriptionPlanModel plan,
    bool useFreeTrial,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final configured = provider.billing.paymentProviderConfigured;

    final String buttonText;
    if (useFreeTrial) {
      buttonText = 'Start ${plan.trialDays}-Day Free Trial (\$0.00 Today)';
    } else if (!configured) {
      buttonText = 'Request Checkout (Gateway Required)';
    } else {
      final total = provider.isAnnual
          ? (plan.annualMonthlyPriceUsd * 12).toStringAsFixed(2)
          : plan.monthlyPriceUsd.toStringAsFixed(2);
      buttonText = 'Continue to Provider Checkout (\$$total)';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F1F28) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2C2B3B)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        children: <Widget>[
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              key: const ValueKey<String>('checkout_submit_btn'),
              onPressed: provider.isMutating
                  ? null
                  : () => _handlePrimaryAction(provider, plan, useFreeTrial),
              style: FilledButton.styleFrom(
                backgroundColor: isDark
                    ? const Color(0xFFD0BCFF)
                    : AppColors.primary,
                foregroundColor: isDark
                    ? const Color(0xFF3C0091)
                    : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: provider.isMutating
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(Icons.lock_outline_rounded, size: 18),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            buttonText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            configured
                ? 'Entitlements verified server-side via ${provider.billing.paymentProvider}'
                : 'Paid gateway not configured • Trial managed securely by Cadence AI backend',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDark
                  ? const Color(0xFFCBC3D7)
                  : theme.colorScheme.onSurfaceVariant,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentTransactionsSection(
    BuildContext context,
    SubscriptionProvider provider,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Billing Transactions',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (provider.isLoadingTransactions)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (provider.transactions.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1B1B24)
                  : theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'No billing transactions recorded for this account yet.',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          )
        else
          for (final tx in provider.transactions) ...<Widget>[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1F1F28)
                    : theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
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
                          '${tx.planName} (${tx.billingCycle})',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${tx.transactionId} • ${tx.status}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '\$${tx.amountUsd.toStringAsFixed(2)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
      ],
    );
  }

  Widget _buildErrorBanner(BuildContext context, String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: AppColors.error,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.label,
    required this.value,
    this.highlightColor,
  });

  final String label;
  final String value;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final defaultLabelColor = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: highlightColor ?? defaultLabelColor,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: theme.textTheme.bodySmall?.copyWith(
            color: highlightColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
