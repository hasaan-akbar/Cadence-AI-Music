import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../providers/settings_provider.dart';
import '../widgets/settings_section.dart';
import '../widgets/settings_tile.dart';

/// Cadence AI Privacy Settings screen (SRS FR-SET-01, FR-SEC-01, §12.2,
/// Screen 39; Stitch `cadence_ai_security_privacy`).
///
/// Manages operational privacy controls through [SettingsProvider] synced with
/// MongoDB (`/api/v1/users/me/preferences` and `/api/v1/users/me/privacy/*`):
/// - `privateSession` & `saveListeningHistory` actively suppress backend
///   listening-history and recent-search persistence.
/// - `personalizationEnabled` actively toggles personal genre/history ranking
///   in Home & Discovery feeds.
/// - `aiModelTrainingOptIn` requires explicit informed consent before opt-in.
/// - `Clear Listening History` & `Clear Recent Searches` purge the caller's
///   records in MongoDB after confirmation.
class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({
    super.key,
    this.settingsProvider,
    this.authProvider,
    this.playerProvider,
  });

  final SettingsProvider? settingsProvider;
  final AuthProvider? authProvider;
  final PlayerProvider? playerProvider;

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  SettingsProvider? _ownedSettingsProvider;
  SettingsProvider? _activeSettingsProvider;
  AuthProvider? _activeAuthProvider;
  PlayerProvider? _activePlayerProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _activeAuthProvider =
        widget.authProvider ?? _maybeRead<AuthProvider>(context);
    _activePlayerProvider =
        widget.playerProvider ?? _maybeRead<PlayerProvider>(context);

    if (_activeSettingsProvider == null) {
      final inherited = _maybeRead<SettingsProvider>(context);
      if (widget.settingsProvider != null) {
        _activeSettingsProvider = widget.settingsProvider;
      } else if (inherited != null) {
        _activeSettingsProvider = inherited;
      } else {
        _ownedSettingsProvider = SettingsProvider(
          readAccessToken: _activeAuthProvider?.getAccessToken,
        );
        _activeSettingsProvider = _ownedSettingsProvider;
      }

      final provider = _activeSettingsProvider!;
      if (!provider.hasLoadedOnce && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.load();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _ownedSettingsProvider?.dispose();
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

  Future<void> _handlePrivateSessionToggle(
    SettingsProvider provider,
    bool value,
  ) async {
    final ok = await provider.setPrivateSession(value);
    if (!ok || !mounted) return;
    _showFeedback(
      value
          ? 'Private Session enabled — plays and searches will not be saved.'
          : 'Private Session disabled — activity recording follows your settings.',
    );
  }

  Future<void> _handlePersonalizationToggle(
    SettingsProvider provider,
    bool value,
  ) async {
    final ok = await provider.setPersonalizationEnabled(value);
    if (!ok || !mounted) return;
    _showFeedback(
      value ? 'Personalized recommendations enabled for Home & Discovery.' : 'Personalization paused — Home & Discovery will show non-personalized picks.',
    );
  }

  Future<void> _handleSaveHistoryToggle(
    SettingsProvider provider,
    bool value,
  ) async {
    final ok = await provider.setSaveListeningHistory(value);
    if (!ok || !mounted) return;
    _showFeedback(
      value
          ? 'Listening and search history recording resumed.'
          : 'Listening and search history recording paused.',
    );
  }

  Future<void> _handleAnalyticsToggle(
    SettingsProvider provider,
    bool value,
  ) async {
    final ok = await provider.setAnalyticsEnabled(value);
    if (!ok || !mounted) return;
    _showFeedback(
      value
          ? 'Product reliability analytics enabled.'
          : 'Product analytics disabled.',
    );
  }

  Future<void> _handleAiTrainingToggle(
    SettingsProvider provider,
    bool value,
  ) async {
    if (!value) {
      final ok = await provider.setAiModelTrainingOptIn(false);
      if (ok && mounted) {
        _showFeedback('AI model training opt-in disabled.');
      }
      return;
    }

    // SRS §12.2 requires separate explicit consent before opting into training.
    final consented = await AppDialog.showConfirmation(
      context,
      title: 'Opt in to AI Model Improvement?',
      message:
          'By opting in, anonymized acoustic interaction signals may help '
          'improve Cadence AI recommendations. Private credentials are never '
          'shared, and you can withdraw consent at any time.',
      confirmLabel: 'Allow Opt-In',
      badgeLabel: 'Explicit Consent',
      confirmIcon: Icons.psychology_outlined,
      confirmButtonKey: const Key('privacy_confirm_ai_training_button'),
    );

    if (!consented || !mounted) return;
    final ok = await provider.setAiModelTrainingOptIn(true);
    if (ok && mounted) {
      _showFeedback('AI model training opt-in saved.');
    }
  }

  Future<void> _handleClearListeningHistory(SettingsProvider provider) async {
    final confirmed = await AppDialog.showConfirmation(
      context,
      title: 'Clear Listening History?',
      message:
          'This permanently removes your recorded listening history and cached '
          'Listening Insights snapshots from your account. Your playlists and '
          'liked tracks will not be affected.',
      confirmLabel: 'Clear History',
      isDestructive: true,
      confirmButtonKey: const Key('privacy_confirm_clear_history_button'),
    );

    if (!confirmed || !mounted) return;
    final cleared = await provider.clearListeningHistory();
    if (cleared == null || !mounted) return;
    _showFeedback(
      cleared > 0
          ? 'Cleared $cleared listening history ${cleared == 1 ? 'record' : 'records'}.'
          : 'Listening history is already empty.',
    );
  }

  Future<void> _handleClearSearchHistory(SettingsProvider provider) async {
    final confirmed = await AppDialog.showConfirmation(
      context,
      title: 'Clear Recent Searches?',
      message:
          'This permanently removes all saved recent search queries from your '
          'Cadence AI account.',
      confirmLabel: 'Clear Searches',
      isDestructive: true,
      confirmButtonKey: const Key('privacy_confirm_clear_searches_button'),
    );

    if (!confirmed || !mounted) return;
    final cleared = await provider.clearSearchHistory();
    if (cleared == null || !mounted) return;
    _showFeedback(
      cleared > 0
          ? 'Cleared $cleared saved ${cleared == 1 ? 'search' : 'searches'}.'
          : 'Recent search history is already empty.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeSettingsProvider!;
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
        title: const Text('Privacy Settings'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Security Settings',
            icon: const Icon(Icons.shield_outlined),
            onPressed: () =>
                Navigator.of(context).pushNamed(RouteNames.securitySettings),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: provider,
        builder: (context, _) {
          final settings = provider.settings;
          final isSyncing = provider.isSyncing;

          return RefreshIndicator(
            onRefresh: () => provider.load(silent: true),
            color: const Color(0xFFD0BCFF),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: <Widget>[
                if (provider.errorMessage != null) ...<Widget>[
                  _PrivacyErrorBanner(
                    message: provider.errorMessage!,
                    isSessionExpired: provider.isSessionExpired,
                    onSignIn: () =>
                        Navigator.of(context).pushNamed(RouteNames.signIn),
                    onRetry: () => provider.load(silent: true),
                  ),
                  const SizedBox(height: 14),
                ],

                // Privacy Posture Card
                _PrivacySummaryCard(
                  privateSession: settings.privateSession,
                  personalizationEnabled: settings.personalizationEnabled,
                  saveHistory: settings.saveListeningHistory,
                  aiTrainingOptIn: settings.aiModelTrainingOptIn,
                ),
                const SizedBox(height: 18),

                // Listening Activity & Personalization (SRS §12.2)
                SettingsSection(
                  title: 'Listening & Personalization',
                  children: <Widget>[
                    SettingsTile(
                      key: const Key('privacy_tile_private_session'),
                      title: 'Private Listening Session',
                      subtitle: 'Suppresses saving new plays and searches to your account history',
                      leadingIcon: Icons.visibility_off_outlined,
                      showChevron: false,
                      trailing: Switch(
                        key: const Key('privacy_switch_private_session'),
                        value: settings.privateSession,
                        onChanged: isSyncing
                            ? null
                            : (v) => _handlePrivateSessionToggle(provider, v),
                      ),
                    ),
                    SettingsTile(
                      key: const Key('privacy_tile_personalization'),
                      title: 'Personalized Recommendations',
                      subtitle: 'Use your saved genres and listening history to tailor Home & Discovery',
                      leadingIcon: Icons.auto_awesome_outlined,
                      showChevron: false,
                      trailing: Switch(
                        key: const Key('privacy_switch_personalization'),
                        value: settings.personalizationEnabled,
                        onChanged: isSyncing
                            ? null
                            : (v) => _handlePersonalizationToggle(provider, v),
                      ),
                    ),
                    SettingsTile(
                      key: const Key('privacy_tile_save_history'),
                      title: 'Save Listening History',
                      subtitle: 'Record plays and searches for Listening Insights and Library',
                      leadingIcon: Icons.history_rounded,
                      showChevron: false,
                      trailing: Switch(
                        key: const Key('privacy_switch_save_history'),
                        value: settings.saveListeningHistory,
                        onChanged: isSyncing
                            ? null
                            : (v) => _handleSaveHistoryToggle(provider, v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Analytics & AI Consent (SRS §12.2)
                SettingsSection(
                  title: 'Analytics & AI Consent',
                  children: <Widget>[
                    SettingsTile(
                      key: const Key('privacy_tile_analytics'),
                      title: 'Product Analytics',
                      subtitle: 'Share anonymized app reliability and playback diagnostics',
                      leadingIcon: Icons.analytics_outlined,
                      showChevron: false,
                      trailing: Switch(
                        key: const Key('privacy_switch_analytics'),
                        value: settings.analyticsEnabled,
                        onChanged: isSyncing
                            ? null
                            : (v) => _handleAnalyticsToggle(provider, v),
                      ),
                    ),
                    SettingsTile(
                      key: const Key('privacy_tile_ai_training'),
                      title: 'AI Model Training Opt-In',
                      subtitle: 'Disabled by default. Requires explicit consent before enabling',
                      leadingIcon: Icons.psychology_outlined,
                      showChevron: false,
                      trailing: Switch(
                        key: const Key('privacy_switch_ai_training'),
                        value: settings.aiModelTrainingOptIn,
                        onChanged: isSyncing
                            ? null
                            : (v) => _handleAiTrainingToggle(provider, v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Stored Activity Data Controls (real MongoDB purges)
                SettingsSection(
                  title: 'Stored Activity Controls',
                  children: <Widget>[
                    SettingsTile(
                      key: const Key('privacy_tile_clear_listening_history'),
                      title: 'Clear Listening History',
                      subtitle: 'Permanently delete recorded plays and cached insight snapshots',
                      leadingIcon: Icons.delete_sweep_outlined,
                      onTap: isSyncing
                          ? null
                          : () => _handleClearListeningHistory(provider),
                    ),
                    SettingsTile(
                      key: const Key('privacy_tile_clear_search_history'),
                      title: 'Clear Recent Searches',
                      subtitle:
                          'Remove all saved search queries from your account',
                      leadingIcon: Icons.search_off_rounded,
                      onTap: isSyncing
                          ? null
                          : () => _handleClearSearchHistory(provider),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // SRS §12.2 Data Processing Disclosure Card
                const _DataProcessingDisclosureCard(),
                const SizedBox(height: 18),

                // Link to Security Settings & Permissions Governance (no duplication)
                SettingsSection(
                  title: 'Account Security & Device Controls',
                  children: <Widget>[
                    SettingsTile(
                      key: const Key('privacy_tile_open_permissions'),
                      title: 'Runtime Permissions Governance',
                      subtitle: 'Inspect OS permissions, rationale, and denied-permission guidance',
                      leadingIcon: Icons.admin_panel_settings_outlined,
                      onTap: () =>
                          Navigator.of(context)
                              .pushNamed(RouteNames.permissionsGovernance),
                    ),
                    SettingsTile(
                      key: const Key('privacy_tile_open_security'),
                      title: 'Security, Sessions & Data Export',
                      subtitle: 'Change password, revoke active sessions, export JSON, or delete account',
                      leadingIcon: Icons.shield_outlined,
                      onTap: () =>
                          Navigator.of(context)
                              .pushNamed(RouteNames.securitySettings),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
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
}

class _PrivacySummaryCard extends StatelessWidget {
  const _PrivacySummaryCard({
    required this.privateSession,
    required this.personalizationEnabled,
    required this.saveHistory,
    required this.aiTrainingOptIn,
  });

  final bool privateSession;
  final bool personalizationEnabled;
  final bool saveHistory;
  final bool aiTrainingOptIn;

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

    final historyLabel = (privateSession || !saveHistory)
        ? 'History Paused'
        : 'History Active';
    final personalizationLabel = personalizationEnabled
        ? 'Personalization On'
        : 'Personalization Off';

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
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFF2D2B40),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              privateSession
                  ? Icons.visibility_off_rounded
                  : Icons.privacy_tip_rounded,
              color: const Color(0xFFD0BCFF),
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  privateSession
                      ? 'Private Session Active'
                      : 'Owner-Isolated Privacy',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$historyLabel • $personalizationLabel • AI training '
                  '${aiTrainingOptIn ? 'opted in' : 'disabled'}.',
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

class _DataProcessingDisclosureCard extends StatelessWidget {
  const _DataProcessingDisclosureCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B1B24) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2E2C3E)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: Color(0xFFD0BCFF),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'How Cadence AI Processes Data',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '• Playback metadata and user-initiated prompts are processed via '
            'authorized backend APIs strictly scoped to your account.\n'
            '• Microphone capture or audio uploads require explicit user action '
            'and are never recorded passively.\n'
            '• Cadence AI does not infer health, mental state, biometric, '
            'political, or religious attributes from your listening activity.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyErrorBanner extends StatelessWidget {
  const _PrivacyErrorBanner({
    required this.message,
    required this.isSessionExpired,
    required this.onRetry,
    required this.onSignIn,
  });

  final String message;
  final bool isSessionExpired;
  final VoidCallback onRetry;
  final VoidCallback onSignIn;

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
          TextButton(
            onPressed: isSessionExpired ? onSignIn : onRetry,
            child: Text(isSessionExpired ? 'Sign In' : 'Retry'),
          ),
        ],
      ),
    );
  }
}
