import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../../settings/widgets/settings_section.dart';
import '../../settings/widgets/settings_tile.dart';
import '../models/notification_model.dart';
import '../providers/notification_provider.dart';
import '../widgets/notification_tile.dart';

/// Cadence AI Notifications & Alert Preferences screen (SRS FR-NOT-01, §10,
/// Screen 26; Stitch `cadence_ai_notifications`).
///
/// Provides two integrated views backed by MongoDB (`/api/v1/notifications`):
/// 1. **Inbox**: Paginated user-owned notifications, category/unread filters,
///    tap-to-read + safe deep-link routing, per-item delete, Mark All Read, and
///    confirmed Clear All.
/// 2. **Preferences**: Master push & quiet-hours controls, category toggles,
///    delivery channels, Reset All, and explicit Save persisted to MongoDB.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    this.notificationProvider,
    this.authProvider,
    this.playerProvider,
    this.initialTab = 0,
  });

  final NotificationProvider? notificationProvider;
  final AuthProvider? authProvider;
  final PlayerProvider? playerProvider;
  final int initialTab;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const Set<String> _allowedDeepLinks = <String>{
    RouteNames.home,
    RouteNames.library,
    RouteNames.playlists,
    RouteNames.aiStudio,
    RouteNames.aiPlaylistGenerator,
    RouteNames.discoveryRadar,
    RouteNames.recommendations,
    RouteNames.listeningInsights,
    RouteNames.downloads,
    RouteNames.audioSettings,
    RouteNames.membership,
    RouteNames.profile,
    RouteNames.settings,
    RouteNames.privacySettings,
    RouteNames.securitySettings,
    RouteNames.storageSettings,
  };

  NotificationProvider? _ownedProvider;
  NotificationProvider? _activeProvider;
  AuthProvider? _activeAuthProvider;
  PlayerProvider? _activePlayerProvider;

  late int _selectedTab;
  NotificationPreferencesModel _draftPreferences =
      const NotificationPreferencesModel();
  bool _hasUnsavedPreferences = false;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _activeAuthProvider =
        widget.authProvider ?? _maybeRead<AuthProvider>(context);
    _activePlayerProvider =
        widget.playerProvider ?? _maybeRead<PlayerProvider>(context);

    if (_activeProvider == null) {
      final inherited = _maybeRead<NotificationProvider>(context);
      if (widget.notificationProvider != null) {
        _activeProvider = widget.notificationProvider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = NotificationProvider(
          readAccessToken: _activeAuthProvider?.getAccessToken,
        );
        _activeProvider = _ownedProvider;
      }

      final provider = _activeProvider!;
      provider.addListener(_onProviderChanged);
      _draftPreferences = provider.preferences;

      if (!provider.hasLoadedOnce && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadNotifications();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _activeProvider?.removeListener(_onProviderChanged);
    _ownedProvider?.dispose();
    super.dispose();
  }

  void _onProviderChanged() {
    final provider = _activeProvider;
    if (!mounted || provider == null) return;
    if (!_hasUnsavedPreferences) {
      _draftPreferences = provider.preferences;
    }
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

  Future<void> _handleTapNotification(
    NotificationProvider provider,
    NotificationModel item,
  ) async {
    if (!item.isRead) {
      await provider.markAsRead(item.id);
    }
    if (!mounted) return;
    final route = item.deepLink?.trim();
    if (route != null && _allowedDeepLinks.contains(route)) {
      await Navigator.of(context).pushNamed(route);
    }
  }

  Future<void> _handleDeleteNotification(
    NotificationProvider provider,
    NotificationModel item,
  ) async {
    final ok = await provider.deleteNotification(item.id);
    if (!mounted) return;
    if (ok) {
      _showFeedback('Notification removed.');
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  Future<void> _handleMarkAllRead(NotificationProvider provider) async {
    final ok = await provider.markAllAsRead();
    if (!mounted) return;
    if (ok) {
      _showFeedback('All notifications marked as read.');
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  Future<void> _handleClearAll(NotificationProvider provider) async {
    final confirmed = await AppDialog.showConfirmation(
      context,
      title: 'Clear all notifications?',
      message: 'This permanently removes every notification from your Cadence AI inbox.',
      confirmLabel: 'Clear All',
      isDestructive: true,
    );

    if (!confirmed || !mounted) return;
    final cleared = await provider.clearAll();
    if (!mounted) return;
    if (cleared != null) {
      _showFeedback(
        cleared == 0
            ? 'Your inbox is already clear.'
            : 'Cleared $cleared notification${cleared == 1 ? '' : 's'}.',
      );
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  Future<void> _handleSavePreferences(NotificationProvider provider) async {
    final ok = await provider.savePreferences(_draftPreferences);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _draftPreferences = provider.preferences;
        _hasUnsavedPreferences = false;
      });
      _showFeedback('Notification preferences saved.');
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  Future<void> _handleResetPreferences(NotificationProvider provider) async {
    final ok = await provider.resetPreferencesToDefaults();
    if (!mounted) return;
    if (ok) {
      setState(() {
        _draftPreferences = provider.preferences;
        _hasUnsavedPreferences = false;
      });
      _showFeedback('Notification preferences reset to defaults.');
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  void _updateDraft(NotificationPreferencesModel next) {
    setState(() {
      _draftPreferences = next;
      _hasUnsavedPreferences = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scaffoldBg = isDark
        ? const Color(0xFF13131B)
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
              'Notifications',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            actions: <Widget>[
              if (!provider.isUnauthenticated &&
                  _selectedTab == 0 &&
                  provider.unreadCount > 0)
                IconButton(
                  tooltip: 'Mark all read',
                  onPressed: provider.isMutating
                      ? null
                      : () => _handleMarkAllRead(provider),
                  icon: const Icon(Icons.done_all_rounded),
                ),
            ],
          ),
          body: SafeArea(
            child: Stack(
              children: <Widget>[
                Column(
                  children: <Widget>[
                    if (!provider.isUnauthenticated)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: _NotificationsTabBar(
                          selectedTab: _selectedTab,
                          unreadCount: provider.unreadCount,
                          onChanged: (int tab) {
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            setState(() {
                              _selectedTab = tab;
                            });
                          },
                        ),
                      ),
                    Expanded(
                      child: provider.isUnauthenticated
                          ? _buildGuestGate(context, provider)
                          : _selectedTab == 0
                          ? _buildInboxTab(context, provider, hasMiniPlayer)
                          : _buildPreferencesTab(
                              context,
                              provider,
                              hasMiniPlayer,
                            ),
                    ),
                  ],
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

  Widget _buildGuestGate(BuildContext context, NotificationProvider provider) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1F1F28)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF2C2B3B)
        : theme.colorScheme.outlineVariant;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.notifications_active_outlined,
                  size: 28,
                  color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                provider.isSessionExpired
                    ? 'Session Expired'
                    : 'Sign In to View Notifications',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                provider.errorMessage ?? 'Sign in to receive artist releases, AI Studio render updates, and manage your alert preferences.',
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
                  onPressed: () {
                    Navigator.of(context).pushNamed(RouteNames.signIn);
                  },
                  child: const Text('Sign In'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInboxTab(
    BuildContext context,
    NotificationProvider provider,
    bool hasMiniPlayer,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = hasMiniPlayer ? 104.0 : 28.0;

    return Column(
      children: <Widget>[
        _buildFilterChips(context, provider),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  provider.unreadCount > 0
                      ? '${provider.unreadCount} unread'
                      : 'All caught up',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isDark
                        ? const Color(0xFFCBC3D7)
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (provider.unreadCount > 0)
                TextButton(
                  onPressed: provider.isMutating
                      ? null
                      : () => _handleMarkAllRead(provider),
                  child: const Text('Mark All Read'),
                ),
              if (provider.notifications.isNotEmpty)
                TextButton(
                  onPressed: provider.isMutating
                      ? null
                      : () => _handleClearAll(provider),
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  child: const Text('Clear All'),
                ),
            ],
          ),
        ),
        if (provider.errorMessage != null && provider.notifications.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: _ErrorBanner(
              message: provider.errorMessage!,
              onRetry: () => provider.loadNotifications(),
            ),
          ),
        Expanded(child: _buildInboxBody(context, provider, bottomPadding)),
      ],
    );
  }

  Widget _buildFilterChips(
    BuildContext context,
    NotificationProvider provider,
  ) {
    const filters = <({String key, String label, bool unreadOnly})>[
      (key: 'all', label: 'All', unreadOnly: false),
      (key: 'unread', label: 'Unread', unreadOnly: true),
      (key: 'releases', label: 'Releases', unreadOnly: false),
      (key: 'ai_studio', label: 'AI Studio', unreadOnly: false),
      (key: 'discovery', label: 'Discovery', unreadOnly: false),
      (key: 'system', label: 'System', unreadOnly: false),
    ];

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int index) {
          final f = filters[index];
          final selected = f.unreadOnly
              ? provider.unreadOnly
              : (!provider.unreadOnly && provider.selectedType == f.key);
          return ChoiceChip(
            label: Text(f.label),
            selected: selected,
            showCheckmark: false,
            backgroundColor: isDark
                ? const Color(0xFF1F1F28)
                : Theme.of(context).colorScheme.surfaceContainerHighest,
            selectedColor: isDark
                ? const Color(0xFFA078FF).withValues(alpha: 0.25)
                : AppColors.primary.withValues(alpha: 0.16),
            side: BorderSide(
              color: selected
                  ? (isDark ? const Color(0xFFA078FF) : AppColors.primary)
                  : (isDark
                        ? const Color(0xFF2C2B3B)
                        : Theme.of(context).colorScheme.outlineVariant),
            ),
            onSelected: (_) {
              provider.loadNotifications(
                unreadOnly: f.unreadOnly,
                type: f.unreadOnly ? 'all' : f.key,
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildInboxBody(
    BuildContext context,
    NotificationProvider provider,
    double bottomPadding,
  ) {
    if (provider.isLoading && provider.notifications.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.errorMessage != null && provider.notifications.isEmpty) {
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
                onPressed: () => provider.loadNotifications(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (provider.notifications.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => provider.loadNotifications(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 48, 16, bottomPadding),
          children: <Widget>[
            AppEmptyState(
              title: provider.unreadOnly
                  ? 'No Unread Notifications'
                  : 'No Notifications',
              subtitle: provider.unreadOnly
                  ? 'You have read all your recent updates.'
                  : 'New artist releases, AI Studio renders, and discovery picks will appear here.',
              icon: Icons.notifications_none_rounded,
            ),
          ],
        ),
      );
    }

    final itemCount =
        provider.notifications.length + (provider.hasMore ? 1 : 0);

    return RefreshIndicator(
      onRefresh: () => provider.loadNotifications(silent: true),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (BuildContext context, int index) {
          if (index >= provider.notifications.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: provider.isLoadingMore
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : OutlinedButton(
                        onPressed: () => provider.loadMore(),
                        child: const Text('Load More'),
                      ),
              ),
            );
          }

          final item = provider.notifications[index];
          return NotificationTile(
            key: ValueKey<String>('notification_tile_${item.id}'),
            notification: item,
            onTap: () => _handleTapNotification(provider, item),
            onDelete: () => _handleDeleteNotification(provider, item),
          );
        },
      ),
    );
  }

  Widget _buildPreferencesTab(
    BuildContext context,
    NotificationProvider provider,
    bool hasMiniPlayer,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final prefs = _draftPreferences;
    final bottomPadding = hasMiniPlayer ? 112.0 : 32.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
      children: <Widget>[
        _buildStatusStrip(context, provider, prefs),
        const SizedBox(height: 18),
        SettingsSection(
          title: 'Master Controls',
          children: <Widget>[
            SettingsTile(
              title: 'Allow Push Notifications',
              subtitle: 'Receive real-time alerts for music and AI updates',
              leadingIcon: Icons.notifications_active_outlined,
              showChevron: false,
              trailing: Switch.adaptive(
                key: const ValueKey<String>('pref_push_enabled'),
                value: prefs.pushEnabled,
                onChanged: (bool value) =>
                    _updateDraft(prefs.copyWith(pushEnabled: value)),
              ),
            ),
            SettingsTile(
              title: 'Quiet Hours',
              subtitle:
                  'Mute non-critical alerts between ${prefs.quietHoursStart} and ${prefs.quietHoursEnd}',
              leadingIcon: Icons.bedtime_outlined,
              badgeText: '${prefs.quietHoursStart}-${prefs.quietHoursEnd}',
              showChevron: false,
              trailing: Switch.adaptive(
                key: const ValueKey<String>('pref_quiet_hours'),
                value: prefs.quietHoursEnabled,
                onChanged: (bool value) =>
                    _updateDraft(prefs.copyWith(quietHoursEnabled: value)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        SettingsSection(
          title: 'Music Releases & Discovery',
          children: <Widget>[
            SettingsTile(
              title: 'Followed Artist Releases',
              subtitle: 'New tracks and albums from artists you follow',
              leadingIcon: Icons.album_outlined,
              showChevron: false,
              trailing: Switch.adaptive(
                key: const ValueKey<String>('pref_followed_releases'),
                value: prefs.followedArtistReleases,
                onChanged: (bool value) =>
                    _updateDraft(prefs.copyWith(followedArtistReleases: value)),
              ),
            ),
            SettingsTile(
              title: 'Weekly Discovery Drop',
              subtitle: 'Curated weekly listening recommendations',
              leadingIcon: Icons.explore_outlined,
              showChevron: false,
              trailing: Switch.adaptive(
                key: const ValueKey<String>('pref_weekly_discovery'),
                value: prefs.weeklyDiscovery,
                onChanged: (bool value) =>
                    _updateDraft(prefs.copyWith(weeklyDiscovery: value)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        SettingsSection(
          title: 'AI Studio & Renders',
          children: <Widget>[
            SettingsTile(
              title: 'AI Studio Task Completion',
              subtitle: 'Notify when acoustic prompts or stems finish',
              leadingIcon: Icons.auto_awesome_outlined,
              showChevron: false,
              trailing: Switch.adaptive(
                key: const ValueKey<String>('pref_ai_studio'),
                value: prefs.aiStudioCompletions,
                onChanged: (bool value) =>
                    _updateDraft(prefs.copyWith(aiStudioCompletions: value)),
              ),
            ),
            SettingsTile(
              title: 'AI Playlist Ready',
              subtitle: 'Alert when generated playlists finish curating',
              leadingIcon: Icons.queue_music_rounded,
              showChevron: false,
              trailing: Switch.adaptive(
                key: const ValueKey<String>('pref_ai_playlist'),
                value: prefs.aiPlaylistReady,
                onChanged: (bool value) =>
                    _updateDraft(prefs.copyWith(aiPlaylistReady: value)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        SettingsSection(
          title: 'System & Storage',
          children: <Widget>[
            SettingsTile(
              title: 'Offline Storage Warnings',
              subtitle: 'Alert when cached downloads approach storage limits',
              leadingIcon: Icons.storage_rounded,
              showChevron: false,
              trailing: Switch.adaptive(
                key: const ValueKey<String>('pref_storage_warnings'),
                value: prefs.storageWarnings,
                onChanged: (bool value) =>
                    _updateDraft(prefs.copyWith(storageWarnings: value)),
              ),
            ),
            SettingsTile(
              title: 'Account & Security Alerts',
              subtitle: 'Sign-in, password, and session security notices',
              leadingIcon: Icons.shield_outlined,
              showChevron: false,
              trailing: Switch.adaptive(
                key: const ValueKey<String>('pref_security_alerts'),
                value: prefs.securityAlerts,
                onChanged: (bool value) =>
                    _updateDraft(prefs.copyWith(securityAlerts: value)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Text(
            'DELIVERY CHANNELS',
            style: theme.textTheme.labelMedium?.copyWith(
              color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              fontSize: 11.5,
            ),
          ),
        ),
        Row(
          children: <Widget>[
            Expanded(
              child: _DeliveryChannelCard(
                key: const ValueKey<String>('channel_in_app'),
                title: 'In-App Inbox',
                subtitle: 'Inside Cadence AI',
                icon: Icons.inbox_rounded,
                enabled: prefs.inAppEnabled,
                onTap: () => _updateDraft(
                  prefs.copyWith(inAppEnabled: !prefs.inAppEnabled),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _DeliveryChannelCard(
                key: const ValueKey<String>('channel_email'),
                title: 'Email Digest',
                subtitle: 'Weekly summary',
                icon: Icons.mail_outline_rounded,
                enabled: prefs.emailDigestEnabled,
                onTap: () => _updateDraft(
                  prefs.copyWith(emailDigestEnabled: !prefs.emailDigestEnabled),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            key: const ValueKey<String>('save_notification_preferences_btn'),
            onPressed: provider.isMutating
                ? null
                : () => _handleSavePreferences(provider),
            style: FilledButton.styleFrom(
              backgroundColor: isDark
                  ? const Color(0xFFA078FF)
                  : AppColors.primary,
              foregroundColor: isDark ? const Color(0xFF13131B) : Colors.white,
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
                : const Text(
                    'Save Notification Preferences',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusStrip(
    BuildContext context,
    NotificationProvider provider,
    NotificationPreferencesModel prefs,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final active = prefs.pushEnabled || prefs.inAppEnabled;
    final dotColor = active ? AppColors.success : AppColors.warning;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F1F28) : theme.colorScheme.surface,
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
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              active ? 'Alerts Active' : 'Alerts Paused',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            key: const ValueKey<String>('reset_notification_preferences_btn'),
            onPressed: provider.isMutating
                ? null
                : () => _handleResetPreferences(provider),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Reset All'),
          ),
        ],
      ),
    );
  }
}

class _NotificationsTabBar extends StatelessWidget {
  const _NotificationsTabBar({
    required this.selectedTab,
    required this.unreadCount,
    required this.onChanged,
  });

  final int selectedTab;
  final int unreadCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final containerBg = isDark
        ? const Color(0xFF1F1F28)
        : theme.colorScheme.surfaceContainerHighest;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2C2B3B)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _SegmentButton(
              key: const ValueKey<String>('notifications_tab_inbox'),
              label: 'Inbox',
              badgeCount: unreadCount,
              selected: selectedTab == 0,
              onTap: () => onChanged(0),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SegmentButton(
              key: const ValueKey<String>('notifications_tab_preferences'),
              label: 'Preferences',
              badgeCount: 0,
              selected: selectedTab == 1,
              onTap: () => onChanged(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    super.key,
    required this.label,
    required this.badgeCount,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int badgeCount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeBg = isDark ? const Color(0xFF2E2A44) : AppColors.primary;
    final activeFg = isDark ? const Color(0xFFF4F4FA) : Colors.white;
    final inactiveFg = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: selected ? activeBg : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: selected ? activeFg : inactiveFg,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (badgeCount > 0) ...<Widget>[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFFA078FF)
                        : (selected ? Colors.white : AppColors.primary),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeCount > 99 ? '99+' : '$badgeCount',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isDark
                          ? const Color(0xFF13131B)
                          : (selected ? AppColors.primary : Colors.white),
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DeliveryChannelCard extends StatelessWidget {
  const _DeliveryChannelCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeColor = isDark ? const Color(0xFFA078FF) : AppColors.primary;
    final cardColor = isDark
        ? const Color(0xFF1F1F28)
        : theme.colorScheme.surface;
    final borderColor = enabled
        ? activeColor.withValues(alpha: 0.7)
        : (isDark ? const Color(0xFF2C2B3B) : theme.colorScheme.outlineVariant);

    return Material(
      color: cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    icon,
                    size: 20,
                    color: enabled
                        ? activeColor
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const Spacer(),
                  Icon(
                    enabled
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: enabled
                        ? activeColor
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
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
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
