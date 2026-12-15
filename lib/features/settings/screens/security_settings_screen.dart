import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../../profile/providers/profile_provider.dart';
import '../models/security_models.dart';
import '../providers/security_provider.dart';
import '../widgets/settings_section.dart';
import '../widgets/settings_tile.dart';

/// Cadence AI Security Settings screen (Stitch `cadence_ai_security_privacy`,
/// SRS FR-AUTH-06, FR-SEC-01, FR-SEC-02, Screen 39, §12.1–12.4).
///
/// Focuses on account authentication/credentials, backend-managed active
/// sessions & revocation, sanitized JSON data export, and confirmed account
/// deletion, while linking cleanly to [PrivacySettingsScreen] for listening
/// privacy, personalization, and analytics controls.
class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({
    super.key,
    this.securityProvider,
    this.authProvider,
    this.profileProvider,
    this.playerProvider,
  });

  final SecurityProvider? securityProvider;
  final AuthProvider? authProvider;
  final ProfileProvider? profileProvider;
  final PlayerProvider? playerProvider;

  @override
  State<SecuritySettingsScreen> createState() => _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen> {
  SecurityProvider? _ownedSecurityProvider;
  SecurityProvider? _activeSecurityProvider;
  AuthProvider? _activeAuthProvider;
  ProfileProvider? _activeProfileProvider;
  PlayerProvider? _activePlayerProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _activeAuthProvider =
        widget.authProvider ?? _maybeRead<AuthProvider>(context);
    _activeProfileProvider =
        widget.profileProvider ?? _maybeRead<ProfileProvider>(context);
    _activePlayerProvider =
        widget.playerProvider ?? _maybeRead<PlayerProvider>(context);

    if (_activeSecurityProvider == null) {
      final inherited = _maybeRead<SecurityProvider>(context);
      if (widget.securityProvider != null) {
        _activeSecurityProvider = widget.securityProvider;
      } else if (inherited != null) {
        _activeSecurityProvider = inherited;
      } else {
        _ownedSecurityProvider = SecurityProvider(
          readAccessToken: _activeAuthProvider?.getAccessToken,
        );
        _activeSecurityProvider = _ownedSecurityProvider;
      }

      final provider = _activeSecurityProvider!;
      if (!provider.hasLoadedOnce && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadOverview();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _ownedSecurityProvider?.dispose();
    super.dispose();
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  static String _formatDateShort(DateTime? date) {
    if (date == null) return 'Not recorded';
    final local = date.toLocal();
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
    return '${months[(local.month - 1).clamp(0, 11)]} ${local.day}, ${local.year}';
  }

  Future<void> _openChangePasswordDialog(SecurityProvider provider) async {
    final formKey = GlobalKey<FormState>();
    final currentCtrl = TextEditingController();
    final nextCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    var obscureCurrent = true;
    var obscureNext = true;
    String? dialogError;
    var submitting = false;

    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Change Password'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Text(
                        'Updating your password hashes it with Argon2id and '
                        'revokes all other active sessions.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      if (dialogError != null) ...<Widget>[
                        const SizedBox(height: 10),
                        Text(
                          dialogError!,
                          style: const TextStyle(
                            color: Color(0xFFFF8693),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('security_current_password_input'),
                        controller: currentCtrl,
                        enabled: !submitting,
                        obscureText: obscureCurrent,
                        decoration: InputDecoration(
                          labelText: 'Current Password',
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureCurrent
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setDialogState(
                              () => obscureCurrent = !obscureCurrent,
                            ),
                          ),
                        ),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Current password is required.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('security_new_password_input'),
                        controller: nextCtrl,
                        enabled: !submitting,
                        obscureText: obscureNext,
                        decoration: InputDecoration(
                          labelText: 'New Password (min 8 chars)',
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureNext
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setDialogState(
                              () => obscureNext = !obscureNext,
                            ),
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.length < 8) {
                            return 'Must be at least 8 characters.';
                          }
                          if (v == currentCtrl.text) {
                            return 'Must differ from current password.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('security_confirm_password_input'),
                        controller: confirmCtrl,
                        enabled: !submitting,
                        obscureText: obscureNext,
                        decoration: const InputDecoration(
                          labelText: 'Confirm New Password',
                        ),
                        validator: (v) => v != nextCtrl.text
                            ? 'Passwords do not match.'
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  key: const Key('security_submit_password_button'),
                  onPressed: submitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setDialogState(() {
                            submitting = true;
                            dialogError = null;
                          });
                          final err = await provider.changePassword(
                            currentPassword: currentCtrl.text,
                            newPassword: nextCtrl.text,
                          );
                          if (!dialogContext.mounted) return;
                          if (err == null) {
                            Navigator.of(dialogContext).pop(true);
                          } else {
                            setDialogState(() {
                              submitting = false;
                              dialogError = err;
                            });
                          }
                        },
                  child: Text(submitting ? 'Updating...' : 'Update Password'),
                ),
              ],
            );
          },
        );
      },
    );

    currentCtrl.dispose();
    nextCtrl.dispose();
    confirmCtrl.dispose();

    if (updated == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Password updated and all other sessions were revoked.',
            ),
          ),
        );
    }
  }

  Future<void> _handleRevokeSession(
    SecurityProvider provider,
    ActiveSessionModel session,
  ) async {
    final ok = await provider.revokeSession(session.sessionId);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Revoked session "${session.label}".')),
        );
    }
  }

  Future<void> _handleRevokeOtherSessions(SecurityProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Revoke all other sessions?'),
        content: const Text(
          'Every other signed-in device will be logged out immediately. '
          'Your current session stays active.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('security_confirm_revoke_others_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Revoke Others'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final count = await provider.revokeOtherSessions();
    if (!mounted || count == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? 'Revoked $count other ${count == 1 ? 'session' : 'sessions'}.'
                : 'No other active sessions to revoke.',
          ),
        ),
      );
  }

  Future<void> _handleExportAccountData(SecurityProvider provider) async {
    final jsonBundle = await provider.exportAccountData();
    if (!mounted || jsonBundle == null) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Account Data Export (JSON)'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              jsonBundle,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            key: const Key('security_copy_export_button'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonBundle));
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              if (!mounted) return;
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text('Account data JSON copied to clipboard.'),
                  ),
                );
            },
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text('Copy JSON'),
          ),
        ],
      ),
    );
  }

  Future<void> _openDeleteAccountDialog(SecurityProvider provider) async {
    final formKey = GlobalKey<FormState>();
    final passwordCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? dialogError;
    var submitting = false;

    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Delete Cadence Account?'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Text(
                        'This permanently removes your account, personal '
                        'playlists, liked tracks, listening history, AI tasks, '
                        'preferences, and all active sessions from Cadence AI. '
                        'This action cannot be undone.',
                        style: TextStyle(fontSize: 12.5, height: 1.4),
                      ),
                      if (dialogError != null) ...<Widget>[
                        const SizedBox(height: 10),
                        Text(
                          dialogError!,
                          style: const TextStyle(
                            color: Color(0xFFFF8693),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('security_delete_password_input'),
                        controller: passwordCtrl,
                        enabled: !submitting,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Current Password',
                        ),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Password is required.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('security_delete_confirm_input'),
                        controller: confirmCtrl,
                        enabled: !submitting,
                        decoration: const InputDecoration(
                          labelText: 'Type DELETE to confirm',
                        ),
                        validator: (v) => (v?.trim() != 'DELETE')
                            ? 'Type DELETE in uppercase to confirm.'
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  key: const Key('security_confirm_delete_account_button'),
                  onPressed: submitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setDialogState(() {
                            submitting = true;
                            dialogError = null;
                          });
                          final err = await provider.deleteAccount(
                            currentPassword: passwordCtrl.text,
                            confirmation: confirmCtrl.text.trim(),
                          );
                          if (!dialogContext.mounted) return;
                          if (err == null) {
                            Navigator.of(dialogContext).pop(true);
                          } else {
                            setDialogState(() {
                              submitting = false;
                              dialogError = err;
                            });
                          }
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFF6B7A),
                    foregroundColor: const Color(0xFF13121C),
                  ),
                  child: Text(submitting ? 'Deleting...' : 'Delete Account'),
                ),
              ],
            );
          },
        );
      },
    );

    passwordCtrl.dispose();
    confirmCtrl.dispose();

    if (deleted == true && mounted) {
      await _activeAuthProvider?.signOut();
      _activeProfileProvider?.clearForSignOut();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Your Cadence AI account was deleted.')),
        );
      Navigator.of(context)
          .pushNamedAndRemoveUntil(RouteNames.welcome, (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeSecurityProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final barColor = isDark
        ? const Color(0xFF0D0D16)
        : theme.colorScheme.surface;

    return Scaffold(
      backgroundColor: canvasColor,
      appBar: AppBar(
        backgroundColor: barColor,
        title: const Text('Security Settings'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Privacy Settings',
            icon: const Icon(Icons.privacy_tip_outlined),
            onPressed: () =>
                Navigator.of(context).pushNamed(RouteNames.privacySettings),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: provider,
        builder: (context, _) => _buildBody(context, provider),
      ),
      bottomNavigationBar: _activePlayerProvider != null
          ? ListenableBuilder(
              listenable: _activePlayerProvider!,
              builder: (context, _) {
                if (_activePlayerProvider!.state.currentTrack == null) {
                  return const SizedBox.shrink();
                }
                return const SafeArea(top: false, child: MiniPlayer());
              },
            )
          : null,
    );
  }

  Widget _buildBody(BuildContext context, SecurityProvider provider) {
    if (provider.isLoading && provider.overview == null) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFA078FF)),
      );
    }

    if (provider.isUnauthenticated && provider.overview == null) {
      return _buildGuestGate(context, isExpired: provider.isSessionExpired);
    }

    if (provider.errorMessage != null && provider.overview == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.lg),
          child: AppErrorWidget(
            message: provider.errorMessage!,
            onRetry: provider.loadOverview,
          ),
        ),
      );
    }

    final overview = provider.overview;
    if (overview == null) {
      return _buildGuestGate(context, isExpired: false);
    }

    return RefreshIndicator(
      onRefresh: () => provider.loadOverview(silent: true),
      color: const Color(0xFFD0BCFF),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: <Widget>[
          if (provider.errorMessage != null) ...<Widget>[
            _InlineSecurityBanner(message: provider.errorMessage!),
            const SizedBox(height: 14),
          ],

          // Honest Account Protection Posture Card (SRS Screen 39)
          _SecurityPostureCard(overview: overview),
          const SizedBox(height: 18),

          // Section 1: Credentials & Authentication
          SettingsSection(
            title: 'Authentication & Credentials',
            children: <Widget>[
              SettingsTile(
                key: const Key('security_tile_change_password'),
                title: 'Change Password',
                subtitle: overview.passwordUpdatedAt != null
                    ? 'Last updated ${_formatDateShort(overview.passwordUpdatedAt)} • ${overview.passwordHashAlgorithm}'
                    : 'Protected with ${overview.passwordHashAlgorithm} hashing',
                leadingIcon: Icons.password_rounded,
                onTap: provider.isMutating
                    ? null
                    : () => _openChangePasswordDialog(provider),
              ),
              SettingsTile(
                key: const Key('security_tile_email_status'),
                title: 'Account Email Verification',
                subtitle: overview.email,
                leadingIcon: Icons.verified_user_outlined,
                badgeText: overview.isEmailVerified ? 'Verified' : 'Unverified',
                badgeColor: overview.isEmailVerified
                    ? const Color(0xFF4AE176)
                    : const Color(0xFFF59E0B),
                showChevron: false,
              ),
              SettingsTile(
                key: const Key('security_tile_password_recovery'),
                title: 'Password Recovery',
                subtitle: 'Send a reset link to your registered email address',
                leadingIcon: Icons.lock_reset_rounded,
                onTap: () =>
                    Navigator.of(context).pushNamed(RouteNames.forgotPassword),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Section 2: Active Sessions (real MongoDB sessions)
          _ActiveSessionsCard(
            overview: overview,
            isMutating: provider.isMutating,
            onRevokeSession: (session) =>
                _handleRevokeSession(provider, session),
            onRevokeAllOthers: () => _handleRevokeOtherSessions(provider),
          ),
          const SizedBox(height: 18),

          // Section 3: Privacy Controls Link (clean separation, no duplication)
          SettingsSection(
            title: 'Privacy Controls',
            children: <Widget>[
              SettingsTile(
                key: const Key('security_tile_open_privacy'),
                title: 'Listening & Data Privacy',
                subtitle: 'Manage private session, personalization, history & AI consent',
                leadingIcon: Icons.privacy_tip_outlined,
                onTap: () =>
                    Navigator.of(context).pushNamed(RouteNames.privacySettings),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Section 4: Account Data Management & Danger Zone (FR-AUTH-06, FR-SEC-02)
          SettingsSection(
            title: 'Account Data Management',
            children: <Widget>[
              SettingsTile(
                key: const Key('security_tile_export_data'),
                title: 'Export Account Data (JSON)',
                subtitle:
                    'Download your profile, playlists, library & preferences',
                leadingIcon: Icons.download_rounded,
                trailing: provider.isExporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(
                        Icons.cloud_download_outlined,
                        size: 20,
                        color: Color(0xFFD0BCFF),
                      ),
                onTap: provider.isExporting
                    ? null
                    : () => _handleExportAccountData(provider),
              ),
              _DeleteAccountDangerTile(
                enabled: !provider.isMutating,
                onTap: () => _openDeleteAccountDialog(provider),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGuestGate(BuildContext context, {required bool isExpired}) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF1F1F28),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF2E2C3E)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.shield_outlined,
                size: 36,
                color: Color(0xFFD0BCFF),
              ),
              const SizedBox(height: 14),
              Text(
                isExpired
                    ? 'Your session expired'
                    : 'Sign in to manage account security',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Authentication is required to inspect active sessions, rotate '
                'your password, export data, or delete your account.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed(RouteNames.signIn),
                child: const Text('Sign In'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SecurityPostureCard extends StatelessWidget {
  const _SecurityPostureCard({required this.overview});

  final SecurityOverviewModel overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF232231)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF343248)
        : theme.colorScheme.outlineVariant;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFF2D2B40),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.verified_user_rounded,
              color: Color(0xFF4AE176),
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Account Security',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4AE176).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        overview.accountStatus.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF4AE176),
                          fontWeight: FontWeight.w700,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${overview.passwordHashAlgorithm} Password Protection • '
                  '${overview.activeSessionsCount} Active '
                  '${overview.activeSessionsCount == 1 ? 'Session' : 'Sessions'} • '
                  '${overview.isEmailVerified ? 'Email Verified' : 'Email Unverified'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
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

class _ActiveSessionsCard extends StatelessWidget {
  const _ActiveSessionsCard({
    required this.overview,
    required this.isMutating,
    required this.onRevokeSession,
    required this.onRevokeAllOthers,
  });

  final SecurityOverviewModel overview;
  final bool isMutating;
  final ValueChanged<ActiveSessionModel> onRevokeSession;
  final VoidCallback onRevokeAllOthers;

  static String _sessionMeta(ActiveSessionModel session) {
    final created = session.createdAt.toLocal();
    final expires = session.expiresAt.toLocal();
    return 'Started ${created.month}/${created.day}/${created.year} • '
        'Expires ${expires.month}/${expires.day}/${expires.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sessions = overview.sessions;

    return SettingsSection(
      title: 'Active Sessions',
      trailing: Text(
        '${sessions.length} active',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      children: <Widget>[
        if (sessions.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No active backend sessions recorded.'),
          )
        else
          for (final session in sessions)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFF292933),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      session.isCurrent
                          ? Icons.devices_rounded
                          : Icons.key_rounded,
                      size: 19,
                      color: session.isCurrent
                          ? const Color(0xFF4AE176)
                          : const Color(0xFFD0BCFF),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                session.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (session.isCurrent) ...<Widget>[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF4AE176)
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'This Session',
                                  style: TextStyle(
                                    color: Color(0xFF4AE176),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _sessionMeta(session),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (session.isCurrent)
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF4AE176),
                      ),
                    )
                  else
                    IconButton(
                      key: Key('security_revoke_session_${session.sessionId}'),
                      tooltip: 'Revoke session',
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: Color(0xFFFF8693),
                      ),
                      onPressed: isMutating
                          ? null
                          : () => onRevokeSession(session),
                    ),
                ],
              ),
            ),
        if (overview.otherSessionsCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('security_revoke_other_sessions_button'),
                onPressed: isMutating ? null : onRevokeAllOthers,
                icon: const Icon(Icons.power_settings_new_rounded, size: 18),
                label: const Text('Revoke All Other Sessions'),
              ),
            ),
          ),
      ],
    );
  }
}

class _DeleteAccountDangerTile extends StatelessWidget {
  const _DeleteAccountDangerTile({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      key: const Key('security_tile_delete_account'),
      onTap: enabled ? onTap : null,
      child: Container(
        color: const Color(0xFF93000A).withValues(alpha: 0.2),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFF93000A).withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.delete_forever_rounded,
                size: 20,
                color: Color(0xFFFFB4AB),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Delete Cadence Account',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: const Color(0xFFFFB4AB),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Permanently delete your account, playlists & history',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: const Color(0xFFFFB4AB).withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.warning_amber_rounded,
              size: 20,
              color: Color(0xFFFFB4AB),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineSecurityBanner extends StatelessWidget {
  const _InlineSecurityBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF2B1C27),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFFF6B7A).withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: Color(0xFFFF8693),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
