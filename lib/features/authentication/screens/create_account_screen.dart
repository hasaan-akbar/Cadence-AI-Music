import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/cadence_logo_widget.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_text_field.dart';

/// Registration screen for new Cadence AI listeners (SRS FR-AUTH-01, FR-ONB-01)
/// matching the Stitch `cadence_ai_create_account` reference.
class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  static const List<String> _acousticVibes = <String>[
    'Ambient & Lo-Fi',
    'Cyberpunk 808',
    'Neo-Classical',
    'Pop',
    'Neural Synth',
    'Hip-Hop',
    'Electronic',
    'Urdu & Ghazal',
    'Sufi',
  ];

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final Set<String> _selectedGenres = <String>{};
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateDisplayName(String? value) {
    final requiredError = Validators.validateRequired(
      value,
      fieldName: 'Display name',
    );
    if (requiredError != null) return requiredError;
    final trimmed = value!.trim();
    if (trimmed.length < 2 || trimmed.length > 80) {
      return 'Display name must be between 2 and 80 characters.';
    }
    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    setState(() => _error = null);

    final success = await auth.register(
      displayName: _nameController.text,
      email: _emailController.text,
      password: _passwordController.text,
      favoriteGenres: _selectedGenres.toList(growable: false),
    );
    if (!mounted) return;

    if (success) {
      final destination = auth.requiresOnboarding
          ? RouteNames.onboarding
          : RouteNames.home;
      Navigator.of(context).pushNamedAndRemoveUntil(destination, (_) => false);
    } else {
      setState(
        () => _error =
            auth.failure?.message ??
            'Unable to create account. Please try again.',
      );
    }
  }

  void _showComingSoonNotice(String providerName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$providerName sign-up is not configured yet. Please create an '
          'account with email and password.',
        ),
      ),
    );
  }

  void _showPolicyDialog({required String title, required String summary}) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(summary),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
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
        title: const Text('Create Account'),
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
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _CreateAccountHeader(),
                const SizedBox(height: AppDimensions.lg),
                AuthTextField(
                  label: 'Full Name / Artist Pseudonym',
                  hint: 'e.g. Elena Vance / Sylvan Echo',
                  icon: Icons.person_outline,
                  controller: _nameController,
                  validator: _validateDisplayName,
                ),
                const SizedBox(height: AppDimensions.md),
                AuthTextField(
                  label: 'Email Address',
                  hint: 'curator@soundscape.fm',
                  icon: Icons.mail_outline,
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  validator: Validators.validateEmail,
                ),
                const SizedBox(height: AppDimensions.md),
                AuthTextField(
                  label: 'Password',
                  hint: 'At least 8 characters',
                  icon: Icons.lock_outline,
                  controller: _passwordController,
                  obscureText: true,
                  validator: Validators.validatePassword,
                ),
                ListenableBuilder(
                  listenable: _passwordController,
                  builder: (context, _) => _PasswordStrengthMeter(
                    password: _passwordController.text,
                  ),
                ),
                const SizedBox(height: AppDimensions.lg),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Select Primary Acoustic Vibe',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.tune,
                          size: 14,
                          color: Color(0xFFD0BCFF),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Personalize',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFD0BCFF),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.sm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < _acousticVibes.length; i++) ...[
                        if (i > 0) const SizedBox(width: AppDimensions.sm),
                        _AcousticVibeChip(
                          label: _acousticVibes[i],
                          selected: _selectedGenres.contains(_acousticVibes[i]),
                          onSelected: isLoading
                              ? null
                              : (selected) => setState(() {
                                  if (selected) {
                                    _selectedGenres.add(_acousticVibes[i]);
                                  } else {
                                    _selectedGenres.remove(_acousticVibes[i]);
                                  }
                                }),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppDimensions.md),
                FormField<bool>(
                  initialValue: false,
                  validator: (accepted) => accepted == true ? null : 'Please accept the Terms of Service and Privacy Policy.',
                  builder: (state) {
                    final accepted = state.value ?? false;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: Checkbox(
                                value: accepted,
                                activeColor: const Color(0xFFA078FF),
                                checkColor: const Color(0xFF23005C),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                onChanged: isLoading
                                    ? null
                                    : (value) =>
                                          state.didChange(value ?? false),
                              ),
                            ),
                            const SizedBox(width: AppDimensions.sm + 2),
                            Expanded(
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  GestureDetector(
                                    onTap: isLoading
                                        ? null
                                        : () => state.didChange(!accepted),
                                    child: Text(
                                      'I agree to Cadence ',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => _showPolicyDialog(
                                      title: 'Terms of Service',
                                      summary:
                                          'By creating a Cadence AI account, '
                                          'you agree to use playback, personal '
                                          'playlists, and AI lyrics tools in '
                                          'accordance with applicable content '
                                          'rights and fair-use policies.',
                                    ),
                                    child: Text(
                                      'Terms of Service',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: const Color(0xFFD0BCFF),
                                            decoration:
                                                TextDecoration.underline,
                                            decorationColor: const Color(
                                              0xFF494454,
                                            ),
                                          ),
                                    ),
                                  ),
                                  Text(
                                    ' and ',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => _showPolicyDialog(
                                      title: 'Privacy Policy',
                                      summary:
                                          'Cadence AI stores your account, '
                                          'preferences, and personal library '
                                          'privately in MongoDB behind '
                                          'authenticated backend services. '
                                          'Passwords are hashed using Argon2id '
                                          'and you may manage or delete your '
                                          'data from Privacy & Security '
                                          'settings.',
                                    ),
                                    child: Text(
                                      'Privacy Policy',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: const Color(0xFFD0BCFF),
                                            decoration:
                                                TextDecoration.underline,
                                            decorationColor: const Color(
                                              0xFF494454,
                                            ),
                                          ),
                                    ),
                                  ),
                                  Text(
                                    '.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (state.hasError)
                          Padding(
                            padding: const EdgeInsets.only(
                              top: AppDimensions.xs,
                              left: 34,
                            ),
                            child: Text(
                              state.errorText!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.error,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppDimensions.md),
                  AuthMessageBanner(message: _error!),
                ],
                const SizedBox(height: AppDimensions.lg),
                SizedBox(
                  height: 54,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFA078FF),
                      foregroundColor: const Color(0xFF23005C),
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
                              Flexible(
                                child: Text(
                                  'Create Account & Tune Profile',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              SizedBox(width: 8),
                              Icon(Icons.arrow_forward, size: 18),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: AppDimensions.lg),
                const _SignUpDivider(),
                const SizedBox(height: AppDimensions.md),
                Row(
                  children: [
                    Expanded(
                      child: _SocialIconTile(
                        tooltip: 'Sign up with Google',
                        icon: Icons.g_mobiledata_rounded,
                        iconSize: 26,
                        iconColor: theme.colorScheme.onSurface,
                        onPressed: isLoading
                            ? null
                            : () => _showComingSoonNotice('Google'),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.sm + 4),
                    Expanded(
                      child: _SocialIconTile(
                        tooltip: 'Sign up with Spotify',
                        icon: Icons.album_outlined,
                        iconSize: 20,
                        iconColor: const Color(0xFF6BFF8F),
                        onPressed: isLoading
                            ? null
                            : () => _showComingSoonNotice('Spotify'),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.sm + 4),
                    Expanded(
                      child: _SocialIconTile(
                        tooltip: 'Sign up with Apple',
                        icon: Icons.apple,
                        iconSize: 20,
                        iconColor: theme.colorScheme.onSurface,
                        onPressed: isLoading
                            ? null
                            : () => _showComingSoonNotice('Apple'),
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
                      'Already a member?',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: isLoading
                          ? null
                          : () =>
                                Navigator.of(context)
                                    .pushReplacementNamed(RouteNames.signIn),
                      child: const Text('Sign In'),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.sm),
                const _NeuralStudioPassCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateAccountHeader extends StatelessWidget {
  const _CreateAccountHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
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
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF292933)
                          : AppColors.cardLight,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusFull,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome,
                          size: 14,
                          color: Color(0xFFD0BCFF),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'ACOUSTIC ENGINE V3.2',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFFD0BCFF),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimensions.xs + 2),
                  Text(
                    'Create Account',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.sm),
        Text(
          'Join Cadence to unlock limitless generative soundscapes and '
          '24-bit neural audio.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Live 4-segment password strength indicator matching the Stitch design.
class _PasswordStrengthMeter extends StatelessWidget {
  const _PasswordStrengthMeter({required this.password});

  final String password;

  int get _score {
    if (password.isEmpty) return 0;
    var score = 0;
    if (password.length >= 8) score++;
    if (RegExp('[a-z]').hasMatch(password) &&
        RegExp('[A-Z]').hasMatch(password)) {
      score++;
    }
    if (RegExp(r'\d').hasMatch(password)) score++;
    if (RegExp('[^A-Za-z0-9]').hasMatch(password)) score++;
    return score.clamp(1, 4);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final score = _score;
    final inactiveBar = isDark
        ? const Color(0xFF34343E)
        : AppColors.dividerLight;

    final (label, barColor, textColor) = switch (score) {
      0 => (
        'Minimum 8 characters',
        inactiveBar,
        theme.colorScheme.onSurfaceVariant,
      ),
      1 => ('Weak password', AppColors.error, AppColors.error),
      2 => ('Fair password', AppColors.warning, AppColors.warning),
      3 => ('Good password', const Color(0xFFA078FF), const Color(0xFFD0BCFF)),
      _ => (
        'Strong password',
        const Color(0xFFA078FF),
        const Color(0xFFD0BCFF),
      ),
    };

    return Padding(
      padding: const EdgeInsets.only(top: AppDimensions.sm, left: 2, right: 2),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < score ? barColor : inactiveBar,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusFull,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                score >= 3 ? Icons.verified_outlined : Icons.shield_outlined,
                size: 14,
                color: textColor,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '24-bit encryption',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AcousticVibeChip extends StatelessWidget {
  const _AcousticVibeChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final unselectedBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: onSelected,
      showCheckmark: true,
      checkmarkColor: const Color(0xFF3C0091),
      selectedColor: const Color(0xFFD0BCFF),
      backgroundColor: unselectedBg,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
      ),
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        color: selected
            ? const Color(0xFF3C0091)
            : theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    );
  }
}

class _SignUpDivider extends StatelessWidget {
  const _SignUpDivider();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lineColor = isDark ? const Color(0xFF34343E) : AppColors.dividerLight;

    return Row(
      children: [
        Expanded(child: Divider(color: lineColor)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.sm + 4),
          child: Text(
            'OR SIGN UP WITH',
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

class _SocialIconTile extends StatelessWidget {
  const _SocialIconTile({
    required this.tooltip,
    required this.icon,
    required this.iconSize,
    required this.iconColor,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final double iconSize;
  final Color iconColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return Tooltip(
      message: tooltip,
      child: SizedBox(
        height: 48,
        child: Material(
          color: surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            onTap: onPressed,
            child: Icon(icon, size: iconSize, color: iconColor),
          ),
        ),
      ),
    );
  }
}

class _NeuralStudioPassCard extends StatelessWidget {
  const _NeuralStudioPassCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF0D0D16) : AppColors.cardLight;

    return Container(
      padding: const EdgeInsets.all(AppDimensions.sm + 4),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: (isDark ? AppColors.border : AppColors.borderLight).withValues(
            alpha: 0.35,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color(0xFF3C0091),
                  Color(0xFF6D3BD7),
                  Color(0xFF0566D9),
                ],
              ),
            ),
            child: const Icon(Icons.waves, size: 20, color: Color(0xFFE9DDFF)),
          ),
          const SizedBox(width: AppDimensions.sm + 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Neural Studio Pass',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Instant access to 48 studio sound profiles upon '
                  'registration.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppDimensions.sm),
          const Icon(Icons.graphic_eq, size: 20, color: Color(0xFFD0BCFF)),
        ],
      ),
    );
  }
}
