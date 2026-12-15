import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../audio_settings/models/audio_settings_model.dart';
import '../../audio_settings/providers/audio_settings_provider.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../downloads/providers/download_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/profile_model.dart';
import '../providers/profile_provider.dart';
import '../widgets/profile_header.dart';

enum _ProfileSectionTab { overview, playlists, activity }

/// Authenticated Cadence AI User Profile screen (Stitch `cadence_ai_user_profile`,
/// SRS FR-AUTH-05, §10, §11.2).
///
/// Displays real authenticated user attributes and owner-scoped statistics from
/// MongoDB via `GET /api/v1/users/me`, real local storage metrics from
/// `DownloadProvider`, live audio quality preferences from
/// `AudioSettingsProvider`, and safe navigation to account and system screens.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.profileProvider,
    this.authProvider,
    this.downloadProvider,
    this.audioSettingsProvider,
  });

  final ProfileProvider? profileProvider;
  final AuthProvider? authProvider;
  final DownloadProvider? downloadProvider;
  final AudioSettingsProvider? audioSettingsProvider;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  ProfileProvider? _ownedProfileProvider;
  ProfileProvider? _activeProfileProvider;
  AuthProvider? _activeAuthProvider;
  DownloadProvider? _activeDownloadProvider;
  AudioSettingsProvider? _activeAudioSettingsProvider;

  String? _lastAuthUserId;
  bool _hasSubscribedAuth = false;
  _ProfileSectionTab _selectedTab = _ProfileSectionTab.overview;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final auth = widget.authProvider ?? _maybeRead<AuthProvider>(context);
    final download =
        widget.downloadProvider ?? _maybeRead<DownloadProvider>(context);
    final audio =
        widget.audioSettingsProvider ??
        _maybeRead<AudioSettingsProvider>(context);

    _activeDownloadProvider = download;
    _activeAudioSettingsProvider = audio;

    if (_activeAuthProvider != auth) {
      if (_hasSubscribedAuth) {
        _activeAuthProvider?.removeListener(_onAuthChanged);
      }
      _activeAuthProvider = auth;
      _activeAuthProvider?.addListener(_onAuthChanged);
      _hasSubscribedAuth = _activeAuthProvider != null;
      _lastAuthUserId = _activeAuthProvider?.user?.id;
    }

    if (_activeProfileProvider == null) {
      final inherited = _maybeRead<ProfileProvider>(context);
      if (widget.profileProvider != null) {
        _activeProfileProvider = widget.profileProvider;
      } else if (inherited != null) {
        _activeProfileProvider = inherited;
      } else {
        _ownedProfileProvider = ProfileProvider(
          readAccessToken: auth?.getAccessToken,
        );
        _activeProfileProvider = _ownedProfileProvider;
      }

      final provider = _activeProfileProvider!;
      if (!provider.hasLoadedOnce && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.loadProfile();
          }
        });
      }
    }
  }

  void _onAuthChanged() {
    if (!mounted) return;
    final currentUserId = _activeAuthProvider?.user?.id;
    if (currentUserId == _lastAuthUserId) return;
    _lastAuthUserId = currentUserId;

    final provider = _activeProfileProvider;
    if (provider == null) return;
    if (currentUserId == null || currentUserId.isEmpty) {
      provider.clearForSignOut();
    } else {
      provider.loadProfile();
    }
  }

  @override
  void dispose() {
    if (_hasSubscribedAuth) {
      _activeAuthProvider?.removeListener(_onAuthChanged);
    }
    _ownedProfileProvider?.dispose();
    super.dispose();
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _copyToClipboard(String text, String confirmation) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(confirmation)));
  }

  Future<void> _openEditProfile() async {
    await Navigator.of(context).pushNamed(RouteNames.editProfile);
    if (!mounted) return;
    await _activeProfileProvider?.loadProfile(silent: true);
  }

  Future<void> _confirmAndSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Sign out of Cadence AI?'),
          content: const Text(
            'Your cloud library and playlists stay synced to your account. '
            'You can sign back in anytime.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF6B7A),
                foregroundColor: const Color(0xFF13121C),
              ),
              child: const Text('Sign Out'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    await _activeAuthProvider?.signOut();
    _activeProfileProvider?.clearForSignOut();
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Signed out of Cadence AI.')),
      );

    Navigator.of(context)
        .pushNamedAndRemoveUntil(RouteNames.signIn, (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final profileProvider = _activeProfileProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final barColor = isDark
        ? const Color(0xFF0D0D16)
        : theme.colorScheme.surface;

    final listenables = <Listenable>[
      profileProvider,
      ?_activeAuthProvider,
      ?_activeDownloadProvider,
      ?_activeAudioSettingsProvider,
    ];

    final isStandaloneRoute = Navigator.of(context).canPop();
    final playerProvider = isStandaloneRoute
        ? _maybeRead<PlayerProvider>(context)
        : null;

    return Scaffold(
      backgroundColor: canvasColor,
      appBar: AppBar(
        backgroundColor: barColor,
        titleSpacing: AppDimensions.md,
        title: Row(
          children: <Widget>[
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[Color(0xFFA078FF), Color(0xFF3C0091)],
                ),
              ),
              child: const Icon(
                Icons.graphic_eq,
                size: 17,
                color: Color(0xFFE9DDFF),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'Profile',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 18,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Cadence AI',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () =>
                Navigator.of(context).pushNamed(RouteNames.notifications),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () =>
                Navigator.of(context).pushNamed(RouteNames.settings),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge(listenables),
        builder: (context, _) {
          return _buildBody(context, profileProvider);
        },
      ),
      bottomNavigationBar: isStandaloneRoute && playerProvider != null
          ? ListenableBuilder(
              listenable: playerProvider,
              builder: (context, _) {
                if (playerProvider.state.currentTrack == null) {
                  return const SizedBox.shrink();
                }
                return const SafeArea(top: false, child: MiniPlayer());
              },
            )
          : null,
    );
  }

  Widget _buildBody(BuildContext context, ProfileProvider provider) {
    if (provider.isLoading && provider.profile == null) {
      return const _ProfileLoadingView();
    }

    if (provider.isUnauthenticated && provider.profile == null) {
      return _GuestProfileGate(
        isSessionExpired: provider.isSessionExpired,
        downloadProvider: _activeDownloadProvider,
        audioSettingsProvider: _activeAudioSettingsProvider,
      );
    }

    if (provider.errorMessage != null && provider.profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.lg),
          child: AppErrorWidget(
            message: provider.errorMessage!,
            onRetry: provider.loadProfile,
          ),
        ),
      );
    }

    final profile = provider.profile;
    if (profile == null) {
      return _GuestProfileGate(
        isSessionExpired: false,
        downloadProvider: _activeDownloadProvider,
        audioSettingsProvider: _activeAudioSettingsProvider,
      );
    }

    final authUser = _activeAuthProvider?.user;
    final displayName = profile.displayName.trim().isNotEmpty
        ? profile.displayName.trim()
        : (authUser?.displayName ?? 'Cadence Listener');
    final email = profile.email.trim().isNotEmpty
        ? profile.email.trim()
        : (authUser?.email ?? '');
    final handle = profile.formattedHandle;

    return RefreshIndicator(
      onRefresh: () => provider.loadProfile(silent: true),
      color: const Color(0xFFD0BCFF),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            sliver: SliverList(
              delegate: SliverChildListDelegate(<Widget>[
                if (provider.errorMessage != null) ...<Widget>[
                  _InlineBanner(
                    message: provider.errorMessage!,
                    onRetry: () => provider.loadProfile(silent: true),
                  ),
                  const SizedBox(height: 12),
                ],
                ProfileHeader(
                  displayName: displayName,
                  bio: profile.bio,
                  avatarUrl: profile.avatarUrl ?? authUser?.avatarUrl,
                  handle: handle.isNotEmpty ? handle : null,
                  email: email.isNotEmpty ? email : null,
                  planLabel: profile.planLabel,
                  initials: profile.initials,
                  isEmailVerified: profile.isEmailVerified,
                  memberSince: profile.createdAt,
                  onCopyHandle: handle.isEmpty
                      ? null
                      : () => _copyToClipboard(
                          handle,
                          'Copied $handle to clipboard.',
                        ),
                  onEditProfile: _openEditProfile,
                  onShareProfile: () {
                    final shareText = handle.isNotEmpty
                        ? '$displayName ($handle) on Cadence AI'
                        : '$displayName on Cadence AI';
                    _copyToClipboard(
                      shareText,
                      'Copied profile summary to clipboard.',
                    );
                  },
                ),
                const SizedBox(height: 16),

                // 4-Column Account Stats Bar (real MongoDB counts)
                _ProfileStatsBar(stats: profile.stats),
                const SizedBox(height: 16),

                // Listening Identity & Favorite Genres Card
                _ListeningIdentityCard(profile: profile),
                const SizedBox(height: 16),

                // Segment Tabs: Overview / Playlists / Activity
                _ProfileSegmentBar(
                  selectedTab: _selectedTab,
                  playlistsCount: profile.playlists.length,
                  activityCount: profile.recentActivity.length,
                  onChanged: (tab) => setState(() => _selectedTab = tab),
                ),
                const SizedBox(height: 14),

                if (_selectedTab == _ProfileSectionTab.overview) ...<Widget>[
                  _OfflineVaultSummaryCard(
                    downloadProvider: _activeDownloadProvider,
                  ),
                  const SizedBox(height: 14),
                  _RecentActivitySection(
                    entries: profile.recentActivity.take(3).toList(),
                    showSeeAll: profile.recentActivity.length > 3,
                    onSeeAll: () => setState(
                      () => _selectedTab = _ProfileSectionTab.activity,
                    ),
                  ),
                ] else if (_selectedTab ==
                    _ProfileSectionTab.playlists) ...<Widget>[
                  _OwnedPlaylistsSection(playlists: profile.playlists),
                ] else ...<Widget>[
                  _RecentActivitySection(
                    entries: profile.recentActivity,
                    showSeeAll: false,
                  ),
                ],

                const SizedBox(height: 18),

                // System & Audio Shortcuts
                _SystemShortcutsCard(
                  audioSettingsProvider: _activeAudioSettingsProvider,
                  downloadProvider: _activeDownloadProvider,
                ),
                const SizedBox(height: 18),

                // Sign Out Button
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _confirmAndSignOut,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFF8693),
                      side: BorderSide(
                        color: const Color(0xFFFF6B7A).withValues(alpha: 0.4),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Sign Out'),
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileLoadingView extends StatelessWidget {
  const _ProfileLoadingView();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shimmerColor = isDark
        ? const Color(0xFF1F1F28)
        : Theme.of(context).colorScheme.surfaceContainerHighest;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Container(
          height: 250,
          decoration: BoxDecoration(
            color: shimmerColor,
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: const CircularProgressIndicator(color: Color(0xFFA078FF)),
        ),
        const SizedBox(height: 16),
        Container(
          height: 82,
          decoration: BoxDecoration(
            color: shimmerColor,
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          height: 150,
          decoration: BoxDecoration(
            color: shimmerColor,
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ],
    );
  }
}

class _InlineBanner extends StatelessWidget {
  const _InlineBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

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
            color: Color(0xFFFF8693),
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: const Color(0xFFFFD6DB)),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _GuestProfileGate extends StatelessWidget {
  const _GuestProfileGate({
    required this.isSessionExpired,
    this.downloadProvider,
    this.audioSettingsProvider,
  });

  final bool isSessionExpired;
  final DownloadProvider? downloadProvider;
  final AudioSettingsProvider? audioSettingsProvider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF2E2C3E)
        : theme.colorScheme.outlineVariant;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            children: <Widget>[
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[Color(0xFFA078FF), Color(0xFF3C0091)],
                  ),
                ),
                child: const Icon(
                  Icons.person_outline_rounded,
                  size: 34,
                  color: Color(0xFFE9DDFF),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isSessionExpired
                    ? 'Your session expired'
                    : 'Sign in to your Cadence profile',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isSessionExpired
                    ? 'Sign in again to sync your playlists, listening insights, '
                          'and AI Studio activity.'
                    : 'Access your personal playlists, listening analytics, '
                          'followed artists, and synced preferences across devices.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () =>
                      Navigator.of(context).pushNamed(RouteNames.signIn),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFA078FF),
                    foregroundColor: const Color(0xFF13121C),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: const Text('Sign In'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed(RouteNames.createAccount),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text('Create Account'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _SystemShortcutsCard(
          audioSettingsProvider: audioSettingsProvider,
          downloadProvider: downloadProvider,
        ),
      ],
    );
  }
}

class _ProfileStatsBar extends StatelessWidget {
  const _ProfileStatsBar({required this.stats});

  final ProfileStats stats;

  static String _formatCount(int value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}K';
    }
    return '$value';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF2E2C3E)
        : theme.colorScheme.outlineVariant;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _StatCell(
              value: _formatCount(stats.playlistsCount),
              label: 'Playlists',
              onTap: () =>
                  Navigator.of(context).pushNamed(RouteNames.playlists),
            ),
          ),
          _StatDivider(color: borderColor),
          Expanded(
            child: _StatCell(
              value: _formatCount(stats.likedTracksCount),
              label: 'Liked',
              onTap: () =>
                  Navigator.of(context).pushNamed(RouteNames.likedSongs),
            ),
          ),
          _StatDivider(color: borderColor),
          Expanded(
            child: _StatCell(
              value: _formatCount(stats.followedArtistsCount),
              label: 'Following',
              onTap: () => Navigator.of(context).pushNamed(RouteNames.library),
            ),
          ),
          _StatDivider(color: borderColor),
          Expanded(
            child: _StatCell(
              value: _formatCount(stats.aiTasksCount),
              label: 'AI Studio',
              onTap: () => Navigator.of(context).pushNamed(RouteNames.aiStudio),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.value, required this.label, this.onTap});

  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 30, color: color);
  }
}

class _ListeningIdentityCard extends StatelessWidget {
  const _ListeningIdentityCard({required this.profile});

  final ProfileModel profile;

  static String _formatListeningDuration(int totalMinutes) {
    if (totalMinutes <= 0) return '0 min listened';
    if (totalMinutes < 60) return '$totalMinutes min listened';
    final hours = totalMinutes ~/ 60;
    final rem = totalMinutes % 60;
    if (rem == 0) return '$hours hr listened';
    return '${hours}h ${rem}m listened';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1F1F28)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF34304B)
        : theme.colorScheme.outlineVariant;
    final accentViolet = isDark ? const Color(0xFFD0BCFF) : AppColors.primary;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.insights_rounded, size: 18, color: accentViolet),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Listening Identity',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                _formatListeningDuration(profile.stats.totalMinutesListened),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: accentViolet,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            profile.stats.totalPlaysCount > 0
                ? '${profile.stats.totalPlaysCount} recorded '
                      '${profile.stats.totalPlaysCount == 1 ? 'play' : 'plays'}'
                      ' • ${profile.stats.savedAlbumsCount} saved '
                      '${profile.stats.savedAlbumsCount == 1 ? 'album' : 'albums'}'
                : 'Start playing tracks to build your personal listening profile.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (profile.favoriteGenres.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: profile.favoriteGenres
                  .take(6)
                  .map(
                    (genre) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF2B2740)
                            : theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        genre,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isDark
                              ? const Color(0xFFE9DDFF)
                              : theme.colorScheme.onSecondaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
          const SizedBox(height: 14),
          InkWell(
            onTap: () =>
                Navigator.of(context).pushNamed(RouteNames.listeningInsights),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF282538)
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'View Full Listening Insights',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: accentViolet,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: accentViolet,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileSegmentBar extends StatelessWidget {
  const _ProfileSegmentBar({
    required this.selectedTab,
    required this.playlistsCount,
    required this.activityCount,
    required this.onChanged,
  });

  final _ProfileSectionTab selectedTab;
  final int playlistsCount;
  final int activityCount;
  final ValueChanged<_ProfileSectionTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark
        ? const Color(0xFF1B1B24)
        : Theme.of(context).colorScheme.surfaceContainerHighest;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _SegmentButton(
              label: 'Overview',
              isSelected: selectedTab == _ProfileSectionTab.overview,
              onTap: () => onChanged(_ProfileSectionTab.overview),
            ),
          ),
          Expanded(
            child: _SegmentButton(
              label: playlistsCount > 0
                  ? 'Playlists ($playlistsCount)'
                  : 'Playlists',
              isSelected: selectedTab == _ProfileSectionTab.playlists,
              onTap: () => onChanged(_ProfileSectionTab.playlists),
            ),
          ),
          Expanded(
            child: _SegmentButton(
              label: activityCount > 0
                  ? 'Activity ($activityCount)'
                  : 'Activity',
              isSelected: selectedTab == _ProfileSectionTab.activity,
              onTap: () => onChanged(_ProfileSectionTab.activity),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? const Color(0xFF322E46) : theme.colorScheme.surface)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(
            color: isSelected
                ? (isDark
                      ? const Color(0xFFE9DDFF)
                      : theme.colorScheme.onSurface)
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _OfflineVaultSummaryCard extends StatelessWidget {
  const _OfflineVaultSummaryCard({this.downloadProvider});

  final DownloadProvider? downloadProvider;

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    const mb = 1024 * 1024;
    const gb = 1024 * 1024 * 1024;
    if (bytes >= gb) {
      return '${(bytes / gb).toStringAsFixed(2)} GB';
    }
    if (bytes >= mb) {
      return '${(bytes / mb).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF2E2C3E)
        : theme.colorScheme.outlineVariant;

    final verifiedCount = downloadProvider?.completedCount ?? 0;
    final vaultBytes = downloadProvider?.totalVaultDiskBytes ?? 0;
    final formattedBytes = _formatBytes(vaultBytes);

    return InkWell(
      onTap: () => Navigator.of(context).pushNamed(RouteNames.offlineVault),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFF2B2740),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.verified_user_outlined,
                color: Color(0xFFD0BCFF),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Local Offline Vault',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    verifiedCount > 0
                        ? '$verifiedCount verified '
                              '${verifiedCount == 1 ? 'track' : 'tracks'} • '
                              '$formattedBytes on device'
                        : 'No offline tracks saved on this device yet',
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
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.storageSettings),
              child: const Text('Manage'),
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnedPlaylistsSection extends StatelessWidget {
  const _OwnedPlaylistsSection({required this.playlists});

  final List<ProfilePlaylistItem> playlists;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF2E2C3E)
        : theme.colorScheme.outlineVariant;

    if (playlists.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: AppEmptyState(
          icon: Icons.queue_music_rounded,
          title: 'No playlists yet',
          subtitle:
              'Create a personal playlist or generate one with Cadence AI.',
          action: FilledButton.icon(
            onPressed: () =>
                Navigator.of(context).pushNamed(RouteNames.createPlaylist),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Create Playlist'),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: <Widget>[
          for (var i = 0; i < playlists.length; i++) ...<Widget>[
            _PlaylistRow(playlist: playlists[i]),
            if (i < playlists.length - 1)
              Divider(height: 1, indent: 68, color: borderColor),
          ],
        ],
      ),
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({required this.playlist});

  final ProfilePlaylistItem playlist;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = playlist.coverUrl?.trim() ?? '';

    return InkWell(
      onTap: () =>
          Navigator.of(context)
              .pushNamed(RouteNames.playlistDetails, arguments: playlist.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: <Widget>[
            if (cover.isNotEmpty)
              AppNetworkImage(
                imageUrl: cover,
                width: 44,
                height: 44,
                borderRadius: 10,
              )
            else
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: const LinearGradient(
                    colors: <Color>[Color(0xFF4F28B8), Color(0xFF26174A)],
                  ),
                ),
                child: Icon(
                  playlist.isAiGenerated
                      ? Icons.auto_awesome_rounded
                      : Icons.queue_music_rounded,
                  color: const Color(0xFFE9DDFF),
                  size: 20,
                ),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    playlist.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${playlist.trackCount} '
                    '${playlist.trackCount == 1 ? 'track' : 'tracks'} • '
                    '${playlist.visibility}',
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

class _RecentActivitySection extends StatelessWidget {
  const _RecentActivitySection({
    required this.entries,
    required this.showSeeAll,
    this.onSeeAll,
  });

  final List<ProfileActivityEntry> entries;
  final bool showSeeAll;
  final VoidCallback? onSeeAll;

  static IconData _iconForKind(String kind) {
    switch (kind) {
      case 'ai_studio':
        return Icons.auto_awesome_rounded;
      case 'playlist':
        return Icons.queue_music_rounded;
      default:
        return Icons.headphones_rounded;
    }
  }

  static String _relativeTime(DateTime? timestamp) {
    if (timestamp == null) return '';
    final diff = DateTime.now().toUtc().difference(timestamp.toUtc());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 30) return '${diff.inDays}d ago';
    return '${timestamp.month}/${timestamp.day}/${timestamp.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF2E2C3E)
        : theme.colorScheme.outlineVariant;

    if (entries.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: const AppEmptyState(
          icon: Icons.history_rounded,
          title: 'No recent activity yet',
          subtitle:
              'Plays, newly created playlists, and AI Studio sessions will '
              'appear here automatically.',
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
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
              Expanded(
                child: Text(
                  'Recent Activity',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (showSeeAll && onSeeAll != null)
                TextButton(onPressed: onSeeAll, child: const Text('See All')),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < entries.length; i++) ...<Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF282538),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _iconForKind(entries[i].kind),
                      size: 18,
                      color: const Color(0xFFD0BCFF),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          entries[i].title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          entries[i].subtitle,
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
                  Text(
                    _relativeTime(entries[i].timestamp),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (i < entries.length - 1) Divider(height: 1, color: borderColor),
          ],
        ],
      ),
    );
  }
}

class _SystemShortcutsCard extends StatelessWidget {
  const _SystemShortcutsCard({
    this.audioSettingsProvider,
    this.downloadProvider,
  });

  final AudioSettingsProvider? audioSettingsProvider;
  final DownloadProvider? downloadProvider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF2E2C3E)
        : theme.colorScheme.outlineVariant;

    final audioSettings = audioSettingsProvider?.settings;
    final audioSubtitle = audioSettings != null
        ? 'Streaming: ${AudioQualityTier.fromRaw(audioSettings.streamingQuality).title} • '
              'EQ ${audioSettings.equalizerEnabled ? 'On' : 'Off'}'
        : 'Streaming quality, equalizer & playback';

    final verifiedCount = downloadProvider?.completedCount ?? 0;
    final vaultSubtitle = downloadProvider != null
        ? '$verifiedCount verified '
              '${verifiedCount == 1 ? 'track' : 'tracks'} on device'
        : 'Inspect locally verified offline audio';

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              'SYSTEM & AUDIO',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _ShortcutTile(
            icon: Icons.graphic_eq_rounded,
            title: 'Audio Engine & Quality',
            subtitle: audioSubtitle,
            onTap: () =>
                Navigator.of(context).pushNamed(RouteNames.audioSettings),
          ),
          Divider(height: 1, indent: 56, color: borderColor),
          _ShortcutTile(
            icon: Icons.download_done_rounded,
            title: 'Offline Vault & Downloads',
            subtitle: vaultSubtitle,
            onTap: () =>
                Navigator.of(context).pushNamed(RouteNames.offlineVault),
          ),
          Divider(height: 1, indent: 56, color: borderColor),
          _ShortcutTile(
            icon: Icons.storage_rounded,
            title: 'Offline & Storage Settings',
            subtitle: 'Cache quota, downloads & stems storage',
            onTap: () =>
                Navigator.of(context).pushNamed(RouteNames.storageSettings),
          ),
          Divider(height: 1, indent: 56, color: borderColor),
          _ShortcutTile(
            icon: Icons.shield_outlined,
            title: 'Privacy & Security',
            subtitle: 'Account security and session controls',
            onTap: () =>
                Navigator.of(context).pushNamed(RouteNames.securitySettings),
          ),
          Divider(height: 1, indent: 56, color: borderColor),
          _ShortcutTile(
            icon: Icons.tune_rounded,
            title: 'App Preferences',
            subtitle: 'Theme, playback & notification settings',
            onTap: () => Navigator.of(context).pushNamed(RouteNames.settings),
          ),
        ],
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 20, color: const Color(0xFFD0BCFF)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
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
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
