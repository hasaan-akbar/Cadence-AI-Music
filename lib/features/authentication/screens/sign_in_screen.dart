import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/utils/logger.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/cadence_logo_widget.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_text_field.dart';

/// Email/password sign-in screen (SRS FR-AUTH-02) matching the Stitch
/// `cadence_ai_sign_in` design reference.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _rememberMe = true;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (kDebugMode) {
      AppLogger.info('[LOGIN] Button pressed', tag: 'LoginFlow');
    }
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      if (kDebugMode) {
        AppLogger.warning('[LOGIN] Form validation failed', tag: 'LoginFlow');
      }
      return;
    }
    if (kDebugMode) {
      AppLogger.info('[LOGIN] Form validation passed', tag: 'LoginFlow');
    }
    final auth = context.read<AuthProvider>();
    setState(() => _error = null);

    final success = await auth.signIn(
      _emailController.text,
      _passwordController.text,
      rememberMe: _rememberMe,
    );
    if (!mounted) return;

    if (kDebugMode) {
      AppLogger.info(
        '[LOGIN] Sign-in completed (success=$success, errorCode=${auth.failure?.code ?? 'none'})',
        tag: 'LoginFlow',
      );
    }

    if (success) {
      final destination = auth.requiresOnboarding
          ? RouteNames.onboarding
          : RouteNames.home;
      Navigator.of(context).pushNamedAndRemoveUntil(destination, (_) => false);
    } else {
      setState(
        () => _error =
            auth.failure?.message ?? 'Unable to sign in. Please try again.',
      );
    }
  }

  void _showComingSoonNotice(String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$label is not configured yet. Please sign in with email and password.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.select((AuthProvider a) => a.isLoading);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;

    return Scaffold(
      backgroundColor: canvasColor,
      appBar: AppBar(
        backgroundColor: canvasColor,
        centerTitle: true,
        leading: Navigator.of(context).canPop()
            ? IconButton(
                tooltip: 'Go back',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_ios_new, size: 20),
              )
            : null,
        title: const Text('Sign In'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppDimensions.md),
            child: Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFD0BCFF),
              ),
              child: const Icon(
                Icons.person,
                size: 18,
                color: Color(0xFF3C0091),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            AppDimensions.xs,
            AppDimensions.md,
            AppDimensions.xl,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SignInWelcomeCard(),
                const SizedBox(height: AppDimensions.lg),
                AuthTextField(
                  label: 'Email',
                  trailingLabel: 'Synced',
                  hint: 'curator@cadence.audio',
                  icon: Icons.alternate_email,
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  validator: Validators.validateEmail,
                ),
                const SizedBox(height: AppDimensions.md),
                AuthTextField(
                  label: 'Password',
                  hint: 'Enter your password',
                  icon: Icons.lock_outline,
                  controller: _passwordController,
                  obscureText: true,
                  validator: (value) =>
                      Validators.validateRequired(value, fieldName: 'Password'),
                ),
                const SizedBox(height: AppDimensions.xs),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusSm,
                        ),
                        onTap: isLoading
                            ? null
                            : () => setState(() => _rememberMe = !_rememberMe),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: Checkbox(
                                value: _rememberMe,
                                activeColor: const Color(0xFFA078FF),
                                checkColor: const Color(0xFF23005C),
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                onChanged: isLoading
                                    ? null
                                    : (v) => setState(
                                        () => _rememberMe = v ?? true,
                                      ),
                              ),
                            ),
                            const SizedBox(width: AppDimensions.sm),
                            Flexible(
                              child: Text(
                                'Stay patched in',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: isLoading
                          ? null
                          : () =>
                                Navigator.of(context)
                                    .pushNamed(RouteNames.forgotPassword),
                      child: const Text('Forgot password?'),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppDimensions.sm),
                  AuthMessageBanner(message: _error!),
                ],
                const SizedBox(height: AppDimensions.md),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          onPressed: isLoading ? null : _submit,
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
                          child: isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Color(0xFF23005C),
                                  ),
                                )
                              : const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text('Sign In'),
                                    SizedBox(width: 8),
                                    Icon(Icons.graphic_eq, size: 18),
                                  ],
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.sm),
                    SizedBox(
                      width: 52,
                      height: 52,
                      child: Tooltip(
                        message: 'Biometric authentication',
                        child: Material(
                          color: isDark
                              ? const Color(0xFF1F1F28)
                              : AppColors.cardLight,
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusMd,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusMd,
                            ),
                            onTap: isLoading
                                ? null
                                : () => _showComingSoonNotice(
                                    'Biometric authentication',
                                  ),
                            child: const Icon(
                              Icons.fingerprint,
                              size: 24,
                              color: Color(0xFFD0BCFF),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.lg),
                const _ActiveWorkspacePreviewCard(),
                const SizedBox(height: AppDimensions.lg),
                const _SocialDivider(),
                const SizedBox(height: AppDimensions.md),
                Row(
                  children: [
                    Expanded(
                      child: _SocialStreamButton(
                        label: 'Spotify',
                        icon: Icons.album_outlined,
                        iconColor: const Color(0xFF4AE176),
                        onPressed: isLoading
                            ? null
                            : () => _showComingSoonNotice('Spotify sign-in'),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.sm),
                    Expanded(
                      child: _SocialStreamButton(
                        label: 'Apple',
                        icon: Icons.apple,
                        iconColor: theme.colorScheme.onSurface,
                        onPressed: isLoading
                            ? null
                            : () => _showComingSoonNotice('Apple sign-in'),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.sm),
                    Expanded(
                      child: _SocialStreamButton(
                        label: 'Google',
                        icon: Icons.g_mobiledata_rounded,
                        iconColor: theme.colorScheme.onSurface,
                        onPressed: isLoading
                            ? null
                            : () => _showComingSoonNotice('Google sign-in'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.lg),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      "Don't have an account?",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: isLoading
                          ? null
                          : () => Navigator.of(context)
                                .pushReplacementNamed(RouteNames.createAccount),
                      child: const Text('Create Account'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SignInWelcomeCard extends StatelessWidget {
  const _SignInWelcomeCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    return Container(
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: (isDark ? AppColors.border : AppColors.borderLight).withValues(
            alpha: 0.45,
          ),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -24,
            top: -24,
            child: IgnorePointer(
              child: Container(
                width: 128,
                height: 128,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFFA078FF).withValues(alpha: 0.16),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppDimensions.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const CadenceLogoWidget(
                      width: 64,
                      height: 64,
                      showFrame: true,
                      showGlow: true,
                      borderRadius: 16,
                      padding: EdgeInsets.all(2),
                    ),
                    const SizedBox(width: AppDimensions.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFF4AE176),
                                ),
                              ),
                              const SizedBox(width: AppDimensions.sm),
                              Flexible(
                                child: Text(
                                  'ACOUSTIC ENGINE ONLINE',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFF4AE176),
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppDimensions.xs + 2),
                          Text(
                            'Welcome back',
                            style: theme.textTheme.headlineMedium,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.sm),
                Text(
                  'Sign in to resume your neural listening sessions and saved '
                  'syntheses.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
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

class _ActiveWorkspacePreviewCard extends StatelessWidget {
  const _ActiveWorkspacePreviewCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final iconBox = isDark ? const Color(0xFF1F1F28) : AppColors.surfaceLight;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: (isDark ? AppColors.border : AppColors.borderLight).withValues(
            alpha: 0.45,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconBox,
              borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
            ),
            child: const Icon(
              Icons.headphones,
              size: 20,
              color: Color(0xFFADC6FF),
            ),
          ),
          const SizedBox(width: AppDimensions.sm + 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ACTIVE WORKSPACE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFADC6FF),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Late Night Solitude: 432Hz Ambient Mix',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppDimensions.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _eqBar(8),
              const SizedBox(width: 2.5),
              _eqBar(15),
              const SizedBox(width: 2.5),
              _eqBar(11),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _eqBar(double height) {
    return Container(
      width: 3.5,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFADC6FF),
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
      ),
    );
  }
}

class _SocialDivider extends StatelessWidget {
  const _SocialDivider();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lineColor = isDark ? const Color(0xFF34343E) : AppColors.dividerLight;

    return Row(
      children: [
        Expanded(child: Divider(color: lineColor)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.sm),
          child: Text(
            'OR LINK ACOUSTIC STREAM',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        ),
        Expanded(child: Divider(color: lineColor)),
      ],
    );
  }
}

class _SocialStreamButton extends StatelessWidget {
  const _SocialStreamButton({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color iconColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return SizedBox(
      height: 46,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: surface,
          foregroundColor: theme.colorScheme.onSurface,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          side: BorderSide(
            color: (isDark ? AppColors.border : AppColors.borderLight)
                .withValues(alpha: 0.45),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: iconColor),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
