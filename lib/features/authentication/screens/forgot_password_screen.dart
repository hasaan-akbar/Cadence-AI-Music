import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/utils/validators.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_text_field.dart';

enum _RecoveryChannel { email, sms }

/// Password recovery screen (SRS FR-AUTH-03, Screen 17) matching the Stitch
/// `cadence_ai_forgot_password` reference.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _requestFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _tokenController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  _RecoveryChannel _channel = _RecoveryChannel.email;
  bool _showTokenResetForm = false;
  bool _passwordUpdated = false;
  String? _error;
  String? _sentTo;

  @override
  void dispose() {
    _emailController.dispose();
    _tokenController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submitRecoveryRequest() async {
    FocusScope.of(context).unfocus();
    if (_channel == _RecoveryChannel.sms) {
      setState(() {
        _error =
            'SMS recovery is not configured yet. Please use Email Recovery.';
      });
      return;
    }
    if (!_requestFormKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    final email = _emailController.text.trim();
    setState(() {
      _error = null;
      _sentTo = null;
      _passwordUpdated = false;
    });

    final success = await auth.sendPasswordReset(email);
    if (!mounted) return;

    setState(() {
      if (success) {
        _sentTo = email;
      } else {
        _error =
            auth.failure?.message ??
            'Unable to send recovery link. Please try again.';
      }
    });
  }

  Future<void> _submitPasswordUpdate() async {
    FocusScope.of(context).unfocus();
    if (!_resetFormKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    setState(() {
      _error = null;
      _passwordUpdated = false;
    });

    final success = await auth.resetPassword(
      token: _tokenController.text,
      newPassword: _newPasswordController.text,
    );
    if (!mounted) return;

    setState(() {
      if (success) {
        _passwordUpdated = true;
        _showTokenResetForm = false;
        _tokenController.clear();
        _newPasswordController.clear();
        _confirmPasswordController.clear();
      } else {
        _error =
            auth.failure?.message ??
            'Unable to update password. Check your token and try again.';
      }
    });
  }

  void _navigateBackToSignIn() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).maybePop();
    } else {
      Navigator.of(context).pushReplacementNamed(RouteNames.signIn);
    }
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
        title: const Text('Forgot Password'),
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
            AppDimensions.sm,
            AppDimensions.md,
            AppDimensions.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _RecoveryHero(),
              const SizedBox(height: AppDimensions.lg),
              _ChannelSelectorTabs(
                selected: _channel,
                enabled: !isLoading,
                onChanged: (next) => setState(() {
                  _channel = next;
                  _error = null;
                }),
              ),
              const SizedBox(height: AppDimensions.lg),
              Form(
                key: _requestFormKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_channel == _RecoveryChannel.email)
                      ListenableBuilder(
                        listenable: _emailController,
                        builder: (context, _) {
                          final hasValidFormat =
                              Validators.validateEmail(_emailController.text) ==
                              null;
                          return _EmailRecoveryField(
                            controller: _emailController,
                            hasValidFormat: hasValidFormat,
                            enabled: !isLoading,
                          );
                        },
                      )
                    else
                      _SmsUnavailableCard(
                        onSwitchToEmail: () => setState(() {
                          _channel = _RecoveryChannel.email;
                          _error = null;
                        }),
                      ),
                    const SizedBox(height: AppDimensions.md),
                    const _NeuralProtocolCard(),
                    if (_error != null) ...[
                      const SizedBox(height: AppDimensions.md),
                      AuthMessageBanner(message: _error!),
                    ],
                    if (_sentTo != null) ...[
                      const SizedBox(height: AppDimensions.md),
                      _DispatchConfirmationBanner(email: _sentTo!),
                    ],
                    if (_passwordUpdated) ...[
                      const SizedBox(height: AppDimensions.md),
                      const AuthMessageBanner(
                        isError: false,
                        title: 'Password Updated',
                        message:
                            'Your password has been reset and previous '
                            'sessions were revoked. Please sign in again.',
                      ),
                    ],
                    const SizedBox(height: AppDimensions.lg),
                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed:
                            (isLoading || _channel == _RecoveryChannel.sms)
                            ? null
                            : _submitRecoveryRequest,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD0BCFF),
                          foregroundColor: const Color(0xFF3C0091),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.md,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusMd,
                            ),
                          ),
                          textStyle: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: isLoading && !_showTokenResetForm
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Color(0xFF3C0091),
                                ),
                              )
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Send Recovery Link',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Icon(Icons.send_outlined, size: 18),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimensions.md),
              Center(
                child: TextButton(
                  onPressed: isLoading
                      ? null
                      : () => setState(() {
                          _showTokenResetForm = !_showTokenResetForm;
                          _error = null;
                        }),
                  child: Text(
                    _showTokenResetForm
                        ? 'Hide recovery token form'
                        : 'Already have a recovery token?',
                  ),
                ),
              ),
              if (_showTokenResetForm) ...[
                const SizedBox(height: AppDimensions.sm),
                _TokenResetCard(
                  formKey: _resetFormKey,
                  tokenController: _tokenController,
                  newPasswordController: _newPasswordController,
                  confirmPasswordController: _confirmPasswordController,
                  isLoading: isLoading,
                  onSubmit: _submitPasswordUpdate,
                ),
              ],
              const SizedBox(height: AppDimensions.lg),
              Column(
                children: [
                  Text(
                    'Remember your password?',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppDimensions.xs),
                  TextButton.icon(
                    onPressed: isLoading ? null : _navigateBackToSignIn,
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text('Back to Sign In'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecoveryHero extends StatelessWidget {
  const _RecoveryHero();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final outerCircle = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final innerCircle = isDark
        ? const Color(0xFF292933)
        : AppColors.surfaceLight;

    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFD0BCFF).withValues(alpha: 0.14),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            SizedBox(
              width: 84,
              height: 84,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Center(
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: outerCircle,
                      ),
                      child: Center(
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: innerCircle,
                          ),
                          child: const Icon(
                            Icons.lock_reset,
                            size: 30,
                            color: Color(0xFFD0BCFF),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF00A74B),
                      ),
                      child: const Icon(
                        Icons.graphic_eq,
                        size: 16,
                        color: Color(0xFF003111),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.sm),
        Text(
          'Reset Password',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppDimensions.xs + 2),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Text(
            'Enter the email associated with your Cadence account. '
            "We'll send an acoustic verification code to restore your session.",
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

class _ChannelSelectorTabs extends StatelessWidget {
  const _ChannelSelectorTabs({
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final _RecoveryChannel selected;
  final bool enabled;
  final ValueChanged<_RecoveryChannel> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ChannelTab(
              label: 'Email Recovery',
              icon: Icons.mail_outline,
              isSelected: selected == _RecoveryChannel.email,
              onTap: enabled ? () => onChanged(_RecoveryChannel.email) : null,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _ChannelTab(
              label: 'SMS Security',
              icon: Icons.sms_outlined,
              isSelected: selected == _RecoveryChannel.sms,
              onTap: enabled ? () => onChanged(_RecoveryChannel.sms) : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChannelTab extends StatelessWidget {
  const _ChannelTab({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = isSelected
        ? const Color(0xFF3C0091)
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: isSelected ? const Color(0xFFD0BCFF) : Colors.transparent,
      borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmailRecoveryField extends StatelessWidget {
  const _EmailRecoveryField({
    required this.controller,
    required this.hasValidFormat,
    required this.enabled,
  });

  final TextEditingController controller;
  final bool hasValidFormat;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fillColor = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Cadence Sound ID or Email',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              AnimatedOpacity(
                opacity: hasValidFormat ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle_outline,
                      size: 14,
                      color: Color(0xFF4AE176),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Verified Format',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFF4AE176),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppDimensions.xs + 2),
        TextFormField(
          controller: controller,
          enabled: enabled,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          validator: Validators.validateEmail,
          decoration: InputDecoration(
            hintText: 'name@soundlab.io',
            filled: true,
            fillColor: fillColor,
            prefixIcon: const Icon(Icons.alternate_email),
            suffixIcon: hasValidFormat
                ? const Icon(
                    Icons.check_circle_outline,
                    color: Color(0xFF4AE176),
                  )
                : null,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }
}

class _SmsUnavailableCard extends StatelessWidget {
  const _SmsUnavailableCard({required this.onSwitchToEmail});

  final VoidCallback onSwitchToEmail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: (isDark ? AppColors.border : AppColors.borderLight).withValues(
            alpha: 0.45,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.sms_failed_outlined,
                size: 20,
                color: Color(0xFFD0BCFF),
              ),
              const SizedBox(width: AppDimensions.sm),
              Expanded(
                child: Text(
                  'SMS Security Not Configured',
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.xs),
          Text(
            'SMS password recovery is not enabled in this deployment. '
            'Use Email Recovery to receive a 15-minute verification link.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppDimensions.sm),
          TextButton(
            onPressed: onSwitchToEmail,
            child: const Text('Switch to Email Recovery'),
          ),
        ],
      ),
    );
  }
}

class _NeuralProtocolCard extends StatelessWidget {
  const _NeuralProtocolCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final iconBg = isDark ? const Color(0xFF1F1F28) : AppColors.surfaceLight;

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
            ),
            child: const Icon(
              Icons.info_outline,
              size: 18,
              color: Color(0xFFD0BCFF),
            ),
          ),
          const SizedBox(width: AppDimensions.sm + 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Neural Security Protocol',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Remember to check your spam or filter routing if the '
                  "acoustic verification link doesn't arrive within 2 minutes.",
                  style: theme.textTheme.bodySmall?.copyWith(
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

class _DispatchConfirmationBanner extends StatelessWidget {
  const _DispatchConfirmationBanner({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF34343E) : AppColors.cardLight;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppDimensions.md),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          border: Border.all(
            color: const Color(0xFF4AE176).withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF4AE176),
              ),
              child: const Icon(
                Icons.mark_email_read_outlined,
                size: 20,
                color: Color(0xFF003915),
              ),
            ),
            const SizedBox(width: AppDimensions.sm + 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Acoustic Token Transmitted',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'If an account exists for $email, a reset link has been '
                    'sent (active for 15 minutes).',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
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

class _TokenResetCard extends StatelessWidget {
  const _TokenResetCard({
    required this.formKey,
    required this.tokenController,
    required this.newPasswordController,
    required this.confirmPasswordController,
    required this.isLoading,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController tokenController;
  final TextEditingController newPasswordController;
  final TextEditingController confirmPasswordController;
  final bool isLoading;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: (isDark ? AppColors.border : AppColors.borderLight).withValues(
            alpha: 0.45,
          ),
        ),
      ),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Complete Password Reset', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppDimensions.xs),
            Text(
              'Paste the recovery token from your email and choose a new '
              'password.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppDimensions.md),
            AuthTextField(
              label: 'Recovery Token',
              hint: 'Paste token from recovery email',
              icon: Icons.vpn_key_outlined,
              controller: tokenController,
              validator: (value) => Validators.validateRequired(
                value,
                fieldName: 'Recovery token',
              ),
            ),
            const SizedBox(height: AppDimensions.md),
            AuthTextField(
              label: 'New Password',
              hint: 'At least 8 characters',
              icon: Icons.lock_outline,
              controller: newPasswordController,
              obscureText: true,
              validator: Validators.validatePassword,
            ),
            const SizedBox(height: AppDimensions.md),
            AuthTextField(
              label: 'Confirm New Password',
              hint: 'Re-enter your new password',
              icon: Icons.lock_outline,
              controller: confirmPasswordController,
              obscureText: true,
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please confirm your new password.';
                }
                if (value != newPasswordController.text) {
                  return 'Passwords do not match.';
                }
                return null;
              },
            ),
            const SizedBox(height: AppDimensions.md),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: isLoading ? null : onSubmit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFA078FF),
                  foregroundColor: const Color(0xFF23005C),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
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
                    : const Text('Update Password'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
