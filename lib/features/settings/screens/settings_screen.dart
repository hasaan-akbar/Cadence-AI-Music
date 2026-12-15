import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../shared/enums/music_language.dart';
import '../../audio_settings/models/audio_settings_model.dart';
import '../../audio_settings/providers/audio_settings_provider.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../downloads/providers/download_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../../profile/providers/profile_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/settings_section.dart';
import '../widgets/settings_tile.dart';

/// Main Cadence AI App Settings hub (Stitch `cadence_ai_app_settings`,
/// SRS FR-SET-01, FR-SET-02, Screen 06).
///
/// Manages app-level preferences via [SettingsProvider] synced with MongoDB
/// (`/api/v1/users/me/preferences`), displays live summaries from
/// [ProfileProvider], [AudioSettingsProvider], and [DownloadProvider], and
/// navigates to dedicated audio, storage, privacy, security, notifications,
/// and diagnostics screens without duplicating their controls.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.settingsProvider,
    this.authProvider,
    this.profileProvider,
    this.audioSettingsProvider,
    this.downloadProvider,
    this.playerProvider,
  });

  final SettingsProvider? settingsProvider;
  final AuthProvider? authProvider;
  final ProfileProvider? profileProvider;
  final AudioSettingsProvider? audioSettingsProvider;
  final DownloadProvider? downloadProvider;
  final PlayerProvider? playerProvider;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _searchController = TextEditingController();

  SettingsProvider? _ownedSettingsProvider;
  SettingsProvider? _activeSettingsProvider;
  AuthProvider? _activeAuthProvider;
  ProfileProvider? _activeProfileProvider;
  AudioSettingsProvider? _activeAudioSettingsProvider;
  DownloadProvider? _activeDownloadProvider;
  PlayerProvider? _activePlayerProvider;

  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _activeAuthProvider =
        widget.authProvider ?? _maybeRead<AuthProvider>(context);
    _activeProfileProvider =
        widget.profileProvider ?? _maybeRead<ProfileProvider>(context);
    _activeAudioSettingsProvider =
        widget.audioSettingsProvider ??
        _maybeRead<AudioSettingsProvider>(context);
    _activeDownloadProvider =
        widget.downloadProvider ?? _maybeRead<DownloadProvider>(context);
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

  void _onSearchChanged() {
    final next = _searchController.text.trim().toLowerCase();
    if (next == _searchQuery) return;
    setState(() => _searchQuery = next);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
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

  bool _matchesQuery(String searchable) {
    if (_searchQuery.isEmpty) return true;
    return searchable.toLowerCase().contains(_searchQuery);
  }

  Future<void> _openLanguagePicker(SettingsProvider provider) async {
    final current = provider.settings.preferredLanguage;
    final selected = await showModalBottomSheet<MusicLanguage>(
      context: context,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF1F1F28)
          : Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            children: <Widget>[
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF494454),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Language & Catalog Locale',
                style: Theme.of(sheetContext).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (final lang in MusicLanguage.values)
                ListTile(
                  key: Key('settings_language_option_${lang.code}'),
                  title: Text(lang.displayName),
                  trailing: lang == current
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFFD0BCFF),
                        )
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(lang),
                ),
            ],
          ),
        );
      },
    );

    if (selected == null || selected == current || !mounted) return;
    final ok = await provider.setPreferredLanguage(selected);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Language set to ${selected.displayName}.')),
        );
    }
  }

  Future<void> _confirmAndSignOut() async {
    final confirmed = await AppDialog.showConfirmation(
      context,
      title: 'Log out of Cadence AI?',
      message:
          'Your synced playlists and preferences remain saved to your account.',
      confirmLabel: 'Log Out',
      isDestructive: true,
      badgeLabel: 'Account Session',
      confirmIcon: Icons.logout_rounded,
    );

    if (!confirmed || !mounted) return;
    await _activeAuthProvider?.signOut();
    _activeProfileProvider?.clearForSignOut();
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Logged out of Cadence AI.')),
      );
    Navigator.of(context)
        .pushNamedAndRemoveUntil(RouteNames.signIn, (route) => false);
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    const mb = 1024 * 1024;
    const gb = 1024 * 1024 * 1024;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = _activeSettingsProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final barColor = isDark
        ? const Color(0xFF0D0D16)
        : theme.colorScheme.surface;

    final listenables = <Listenable>[
      settingsProvider,
      ?_activeAuthProvider,
      ?_activeProfileProvider,
      ?_activeAudioSettingsProvider,
      ?_activeDownloadProvider,
      ?_activePlayerProvider,
    ];

    return Scaffold(
      backgroundColor: canvasColor,
      appBar: AppBar(
        backgroundColor: barColor,
        title: const Text('App Settings'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Open Profile',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () =>
                Navigator.of(context).pushNamed(RouteNames.profile),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge(listenables),
        builder: (context, _) {
          return _buildBody(context, settingsProvider);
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

  Widget _buildBody(BuildContext context, SettingsProvider settingsProvider) {
    final settings = settingsProvider.settings;
    final profile = _activeProfileProvider?.profile;
    final authUser = _activeAuthProvider?.user;
    final isSignedIn = authUser != null || profile != null;

    final audioSettings = _activeAudioSettingsProvider?.settings;
    final streamingTier = audioSettings != null
        ? AudioQualityTier.fromRaw(audioSettings.streamingQuality)
        : AudioQualityTier.high;
    final eqPreset = audioSettings != null
        ? EqualizerPreset.fromRaw(audioSettings.equalizerPreset)
        : EqualizerPreset.flat;
    final crossfadeSec = audioSettings?.crossfadeSeconds ?? 0;
    final gapless = audioSettings?.gaplessPlayback ?? true;

    final vaultCount = _activeDownloadProvider?.completedCount ?? 0;
    final vaultBytes = _activeDownloadProvider?.totalVaultDiskBytes ?? 0;
    final vaultBytesFormatted = _formatBytes(vaultBytes);

    // Build filterable sections
    final playbackItems = <Widget>[
      if (_matchesQuery(
        'audio quality streaming lossless bitrate sound flac high standard',
      ))
        SettingsTile(
          key: const Key('settings_tile_audio_quality'),
          title: 'Audio Quality & Streaming',
          subtitle: streamingTier.summaryLabel,
          leadingIcon: Icons.graphic_eq_rounded,
          badgeText: streamingTier.shortTag,
          onTap: () =>
              Navigator.of(context).pushNamed(RouteNames.audioSettings),
        ),
      if (_matchesQuery('equalizer eq dsp tuning sound preset'))
        SettingsTile(
          key: const Key('settings_tile_equalizer'),
          title: 'Equalizer & Sound Tuning',
          subtitle: audioSettings != null && audioSettings.equalizerEnabled
              ? 'Active: ${eqPreset.label} • 5-Band EQ'
              : 'Equalizer Off • Tap to tune 5-band EQ',
          leadingIcon: Icons.tune_rounded,
          onTap: () => Navigator.of(context).pushNamed(RouteNames.equalizer),
        ),
      if (_matchesQuery('queue transitions crossfade gapless playback'))
        SettingsTile(
          key: const Key('settings_tile_transitions'),
          title: 'Playback & Queue Transitions',
          subtitle:
              '${crossfadeSec > 0 ? '${crossfadeSec}s crossfade' : 'Crossfade off'} • '
              '${gapless ? 'Gapless playback on' : 'Gapless playback off'}',
          leadingIcon: Icons.swap_horiz_rounded,
          onTap: () =>
              Navigator.of(context).pushNamed(RouteNames.audioSettings),
        ),
    ];

    final storageItems = <Widget>[
      if (_matchesQuery('offline storage cache quota cleanup disk memory'))
        SettingsTile(
          key: const Key('settings_tile_storage'),
          title: 'Offline & Storage Settings',
          subtitle: vaultCount > 0
              ? '$vaultCount verified ${vaultCount == 1 ? 'track' : 'tracks'} • $vaultBytesFormatted used'
              : 'Manage cache limits, stems & local storage',
          leadingIcon: Icons.storage_rounded,
          onTap: () =>
              Navigator.of(context).pushNamed(RouteNames.storageSettings),
        ),
      if (_matchesQuery('offline vault downloads verified audio'))
        SettingsTile(
          key: const Key('settings_tile_offline_vault'),
          title: 'Offline Vault',
          subtitle: vaultCount > 0
              ? 'Inspect $vaultCount locally verified offline tracks'
              : 'No offline tracks downloaded yet',
          leadingIcon: Icons.folder_zip_outlined,
          onTap: () => Navigator.of(context).pushNamed(RouteNames.offlineVault),
        ),
      if (_matchesQuery('wifi only auto download network cellular mobile data'))
        SettingsTile(
          key: const Key('settings_tile_wifi_only'),
          title: 'Download Over Wi-Fi Only',
          subtitle: 'Avoid mobile data usage when syncing offline audio',
          leadingIcon: Icons.wifi_rounded,
          showChevron: false,
          trailing: Switch(
            key: const Key('settings_switch_wifi_only'),
            value: settings.wifiOnlyDownloads,
            onChanged: settingsProvider.isSyncing
                ? null
                : settingsProvider.setWifiOnlyDownloads,
          ),
        ),
    ];

    final aiItems = <Widget>[
      if (_matchesQuery('cadence ai assistant copilot chat recommendations'))
        SettingsTile(
          key: const Key('settings_tile_ai_copilot'),
          title: 'Cadence AI Assistant',
          subtitle: 'Enable personalized conversational music curation',
          leadingIcon: Icons.auto_awesome_rounded,
          showChevron: false,
          trailing: Switch(
            key: const Key('settings_switch_ai_copilot'),
            value: settings.aiCopilotEnabled,
            onChanged: settingsProvider.isSyncing
                ? null
                : settingsProvider.setAiCopilotEnabled,
          ),
        ),
      if (_matchesQuery('ai studio stems prompt synthesis generation'))
        SettingsTile(
          key: const Key('settings_tile_ai_studio'),
          title: 'AI Music Studio',
          subtitle: 'Acoustic prompts, stem isolation & generated tasks',
          leadingIcon: Icons.layers_outlined,
          onTap: () => Navigator.of(context).pushNamed(RouteNames.aiStudio),
        ),
      if (_matchesQuery('listening insights analytics habits stats export'))
        SettingsTile(
          key: const Key('settings_tile_insights'),
          title: 'Listening Insights',
          subtitle: 'Weekly activity, top genres & JSON export',
          leadingIcon: Icons.insights_rounded,
          onTap: () =>
              Navigator.of(context).pushNamed(RouteNames.listeningInsights),
        ),
    ];

    final accountItems = <Widget>[
      if (_matchesQuery('dark mode theme appearance light display'))
        SettingsTile(
          key: const Key('settings_tile_dark_mode'),
          title: 'Dark Theme',
          subtitle: settings.darkMode
              ? 'Obsidian dark mode active (baseline)'
              : 'Light theme active',
          leadingIcon: Icons.dark_mode_outlined,
          showChevron: false,
          trailing: Switch(
            key: const Key('settings_switch_dark_mode'),
            value: settings.darkMode,
            onChanged: settingsProvider.isSyncing
                ? null
                : settingsProvider.setDarkMode,
          ),
        ),
      if (_matchesQuery('language locale catalog english urdu hindi'))
        SettingsTile(
          key: const Key('settings_tile_language'),
          title: 'Language & Catalog Locale',
          subtitle: settings.preferredLanguage.displayName,
          leadingIcon: Icons.translate_rounded,
          onTap: () => _openLanguagePicker(settingsProvider),
        ),
      if (_matchesQuery('notifications push alerts bell'))
        SettingsTile(
          key: const Key('settings_tile_notifications'),
          title: 'Notifications & Alerts',
          subtitle: settings.pushNotificationsEnabled
              ? 'Push alerts enabled • Tap to view inbox'
              : 'Push alerts paused • Tap to view inbox',
          leadingIcon: Icons.notifications_none_rounded,
          onTap: () =>
              Navigator.of(context).pushNamed(RouteNames.notifications),
        ),
      if (_matchesQuery('privacy session visibility history data'))
        SettingsTile(
          key: const Key('settings_tile_privacy'),
          title: 'Privacy Settings',
          subtitle: 'Listening visibility and private session controls',
          leadingIcon: Icons.privacy_tip_outlined,
          onTap: () =>
              Navigator.of(context).pushNamed(RouteNames.privacySettings),
        ),
      if (_matchesQuery('security password sessions authentication account'))
        SettingsTile(
          key: const Key('settings_tile_security'),
          title: 'Security Settings',
          subtitle: 'Password management and active account sessions',
          leadingIcon: Icons.security_outlined,
          onTap: () =>
              Navigator.of(context).pushNamed(RouteNames.securitySettings),
        ),
      if (_matchesQuery('membership subscription plan billing pro'))
        SettingsTile(
          key: const Key('settings_tile_membership'),
          title: 'Membership & Plan',
          subtitle: profile?.planLabel ?? 'View Cadence AI plan details',
          leadingIcon: Icons.workspace_premium_outlined,
          onTap: () => Navigator.of(context).pushNamed(RouteNames.membership),
        ),
    ];

    final systemItems = <Widget>[
      if (_matchesQuery('data saver mode bandwidth compression cellular'))
        SettingsTile(
          key: const Key('settings_tile_data_saver'),
          title: 'Data Saver Mode',
          subtitle: 'Prefer lower streaming bitrates on metered connections',
          leadingIcon: Icons.data_saver_on_rounded,
          showChevron: false,
          trailing: Switch(
            key: const Key('settings_switch_data_saver'),
            value: settings.dataSaverMode,
            onChanged: settingsProvider.isSyncing
                ? null
                : settingsProvider.setDataSaverMode,
          ),
        ),
      if (_matchesQuery('diagnostics playback buffer telemetry health'))
        SettingsTile(
          key: const Key('settings_tile_diagnostics'),
          title: 'Playback Diagnostics',
          subtitle: 'Inspect audio buffer state and playback health',
          leadingIcon: Icons.troubleshoot_rounded,
          onTap: () =>
              Navigator.of(context).pushNamed(RouteNames.playbackDiagnostics),
        ),
      if (_matchesQuery('version build info about cadence'))
        SettingsTile(
          key: const Key('settings_tile_version'),
          title: 'App Version',
          subtitle: '${AppConstants.appName} v${AppConstants.appVersion}',
          leadingIcon: Icons.info_outline_rounded,
          badgeText: 'v${AppConstants.appVersion}',
          badgeColor: const Color(0xFF4AE176),
          showChevron: false,
        ),
      if (_matchesQuery(
        'permissions device microphone notifications media governance os',
      ))
        SettingsTile(
          key: const Key('settings_tile_permissions'),
          title: 'Permissions Governance',
          subtitle: 'Review runtime OS permissions and privacy rationale',
          leadingIcon: Icons.admin_panel_settings_outlined,
          onTap: () =>
              Navigator.of(context).pushNamed(RouteNames.permissionsGovernance),
        ),
    ];

    final hasVisibleResults =
        playbackItems.isNotEmpty ||
        storageItems.isNotEmpty ||
        aiItems.isNotEmpty ||
        accountItems.isNotEmpty ||
        systemItems.isNotEmpty;

    return RefreshIndicator(
      onRefresh: () => settingsProvider.load(silent: true),
      color: const Color(0xFFD0BCFF),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: <Widget>[
          // Search & Filter Bar (Stitch top search bar)
          _SettingsSearchBar(
            controller: _searchController,
            hasQuery: _searchQuery.isNotEmpty,
            onClear: () => _searchController.clear(),
          ),
          const SizedBox(height: 14),

          if (settingsProvider.errorMessage != null) ...<Widget>[
            _SettingsErrorBanner(
              message: settingsProvider.errorMessage!,
              isSessionExpired: settingsProvider.isSessionExpired,
              onRetry: () => settingsProvider.load(silent: true),
              onSignIn: () =>
                  Navigator.of(context).pushNamed(RouteNames.signIn),
            ),
            const SizedBox(height: 14),
          ],

          // Profile Quick Glance Card (real authenticated identity or Sign In prompt)
          if (_searchQuery.isEmpty) ...<Widget>[
            _ProfileQuickCard(
              displayName: profile?.displayName ?? authUser?.displayName ?? '',
              email: profile?.email ?? authUser?.email ?? '',
              avatarUrl: profile?.avatarUrl ?? authUser?.avatarUrl,
              planLabel: profile?.planLabel ?? 'Free Listener',
              isEmailVerified:
                  profile?.isEmailVerified ??
                  authUser?.isEmailVerified ??
                  false,
              isSignedIn: isSignedIn,
              onTap: () => Navigator.of(
                context,
              ).pushNamed(isSignedIn ? RouteNames.profile : RouteNames.signIn),
            ),
            const SizedBox(height: 18),
          ],

          if (!hasVisibleResults) ...<Widget>[
            AppEmptyState(
              icon: Icons.search_off_rounded,
              title: 'No matching settings',
              subtitle: 'No settings matched "$_searchQuery".',
              action: OutlinedButton(
                onPressed: () => _searchController.clear(),
                child: const Text('Clear Search'),
              ),
            ),
          ] else ...<Widget>[
            if (playbackItems.isNotEmpty) ...<Widget>[
              SettingsSection(
                title: 'Playback & Audio Engine',
                children: playbackItems,
              ),
              const SizedBox(height: 18),
            ],
            if (storageItems.isNotEmpty) ...<Widget>[
              SettingsSection(
                title: 'Storage & Offline',
                trailing: Text(
                  vaultBytesFormatted,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                children: storageItems,
              ),
              const SizedBox(height: 18),
            ],
            if (aiItems.isNotEmpty) ...<Widget>[
              SettingsSection(
                title: 'AI & Studio',
                trailing: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 15,
                  color: Color(0xFFD0BCFF),
                ),
                children: aiItems,
              ),
              const SizedBox(height: 18),
            ],
            if (accountItems.isNotEmpty) ...<Widget>[
              SettingsSection(
                title: 'Account & App Preferences',
                children: accountItems,
              ),
              const SizedBox(height: 18),
            ],
            if (systemItems.isNotEmpty) ...<Widget>[
              SettingsSection(title: 'System & Support', children: systemItems),
              const SizedBox(height: 20),
            ],
          ],

          if (isSignedIn && _searchQuery.isEmpty) ...<Widget>[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('settings_logout_button'),
                onPressed: _confirmAndSignOut,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF93000A)
                      .withValues(alpha: 0.28),
                  foregroundColor: const Color(0xFFFFB4AB),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.logout_rounded, size: 19),
                label: Text(
                  profile != null && profile.formattedHandle.isNotEmpty
                      ? 'Log Out (${profile.formattedHandle})'
                      : 'Log Out',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SettingsSearchBar extends StatelessWidget {
  const _SettingsSearchBar({
    required this.controller,
    required this.hasQuery,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool hasQuery;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TextField(
      key: const Key('settings_search_input'),
      controller: controller,
      decoration: InputDecoration(
        hintText: 'Search audio, storage, privacy, theme...',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: hasQuery
            ? IconButton(
                key: const Key('settings_search_clear_button'),
                tooltip: 'Clear search',
                icon: const Icon(Icons.cancel_outlined, size: 18),
                onPressed: onClear,
              )
            : null,
        filled: true,
        fillColor: isDark
            ? const Color(0xFF1F1F28)
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _ProfileQuickCard extends StatelessWidget {
  const _ProfileQuickCard({
    required this.displayName,
    required this.email,
    required this.avatarUrl,
    required this.planLabel,
    required this.isEmailVerified,
    required this.isSignedIn,
    required this.onTap,
  });

  final String displayName;
  final String email;
  final String? avatarUrl;
  final String planLabel;
  final bool isEmailVerified;
  final bool isSignedIn;
  final VoidCallback onTap;

  String get _initials {
    final parts = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.isNotEmpty) {
      if (parts.length == 1) return parts.first[0].toUpperCase();
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    if (email.trim().isNotEmpty) return email.trim()[0].toUpperCase();
    return 'C';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1F1F28)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF2E2C3E)
        : theme.colorScheme.outlineVariant;
    final cleanAvatar = avatarUrl?.trim() ?? '';
    final resolvedAvatar = cleanAvatar.startsWith('/')
        ? '${ApiConstants.baseUrl}$cleanAvatar'
        : cleanAvatar;

    return InkWell(
      key: const Key('settings_profile_card'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: <Widget>[
            if (isSignedIn && resolvedAvatar.isNotEmpty)
              ClipOval(
                child: AppNetworkImage(
                  imageUrl: resolvedAvatar,
                  width: 50,
                  height: 50,
                  borderRadius: AppDimensions.radiusFull,
                ),
              )
            else
              Container(
                width: 50,
                height: 50,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: <Color>[Color(0xFF6D3BD7), Color(0xFF26174A)],
                  ),
                ),
                alignment: Alignment.center,
                child: isSignedIn
                    ? Text(
                        _initials,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: const Color(0xFFE9DDFF),
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : const Icon(
                        Icons.person_outline_rounded,
                        color: Color(0xFFE9DDFF),
                      ),
              ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          isSignedIn
                              ? (displayName.trim().isNotEmpty
                                    ? displayName.trim()
                                    : 'Cadence Listener')
                              : 'Sign in to Cadence AI',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (isSignedIn && isEmailVerified) ...<Widget>[
                        const SizedBox(width: 5),
                        const Icon(
                          Icons.verified_rounded,
                          size: 16,
                          color: Color(0xFFD0BCFF),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    isSignedIn
                        ? '$planLabel${email.isNotEmpty ? ' • $email' : ''}'
                        : 'Sync preferences, playlists & audio settings',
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
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsErrorBanner extends StatelessWidget {
  const _SettingsErrorBanner({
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
