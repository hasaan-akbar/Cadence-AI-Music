import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/social_sync_model.dart';
import '../providers/social_sync_provider.dart';

/// Cadence AI Social Sonic Sync screen (SRS Screen 41, §2.2, §2.3, §12.4;
/// Stitch `cadence_ai_social_sonic_sync`).
///
/// Implements strictly authenticated, private-by-default listening sync
/// sessions via invite codes, host-controlled playback synchronization with
/// [PlayerProvider], real personal Sonic Summary computed from MongoDB
/// `listening_history`, and owned playlist session linking — without public
/// social feeds, messaging, or fabricated telemetry.
class SocialSonicSyncScreen extends StatefulWidget {
  const SocialSonicSyncScreen({
    super.key,
    this.socialSyncProvider,
    this.authProvider,
    this.playerProvider,
  });

  final SocialSyncProvider? socialSyncProvider;
  final AuthProvider? authProvider;
  final PlayerProvider? playerProvider;

  @override
  State<SocialSonicSyncScreen> createState() => _SocialSonicSyncScreenState();
}

class _SocialSonicSyncScreenState extends State<SocialSonicSyncScreen> {
  final _joinFormKey = GlobalKey<FormState>();
  final _inviteController = TextEditingController();

  SocialSyncProvider? _ownedProvider;
  SocialSyncProvider? _activeProvider;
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
      final inherited = _maybeRead<SocialSyncProvider>(context);
      if (widget.socialSyncProvider != null) {
        _activeProvider = widget.socialSyncProvider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = SocialSyncProvider(
          readAccessToken: _activeAuthProvider?.getAccessToken,
        );
        _activeProvider = _ownedProvider;
      }

      final provider = _activeProvider!;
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
    _inviteController.dispose();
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

  Future<void> _copyText(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    _showFeedback('$label copied.');
  }

  Future<void> _showCreateSessionDialog(
    SocialSyncProvider provider, {
    String? preselectedPlaylistId,
    String? suggestedTitle,
  }) async {
    final title = await showDialog<String>(
      context: context,
      builder: (_) => _CreateSyncSessionDialog(
        initialTitle: suggestedTitle ?? 'Private Listening Session',
      ),
    );

    if (title == null || title.isEmpty || !mounted) return;

    final currentTrackId = _activePlayerProvider?.state.currentTrack?.id;
    final created = await provider.createSession(
      title: title,
      trackId: currentTrackId,
      playlistId: preselectedPlaylistId,
    );
    if (!mounted) return;
    if (created != null) {
      _showFeedback(
        'Private session created. Invite code: ${created.inviteCode}',
      );
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  Future<void> _handleJoinByCode(SocialSyncProvider provider) async {
    if (!(_joinFormKey.currentState?.validate() ?? false)) return;
    final code = _inviteController.text.trim().toUpperCase();
    final joined = await provider.joinByInviteCode(code);
    if (!mounted) return;
    if (joined != null) {
      _inviteController.clear();
      _showFeedback('Joined "${joined.title}".');
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  Future<void> _handleSyncToLocalPlayer(
    SocialSyncProvider provider,
    SyncSessionModel session,
  ) async {
    final fresh = await provider.refreshSession(session.sessionId);
    final active = fresh ?? session;
    final track = active.currentTrack;
    final player = _activePlayerProvider;

    if (!mounted) return;
    if (track == null || track.audioUrl.isEmpty) {
      _showFeedback('Host has not synced a catalog track yet.');
      return;
    }
    if (player == null) {
      _showFeedback(
        'Synced track: ${track.title} (${_formatSeconds(active.positionSeconds)}).',
      );
      return;
    }

    await player.playTrack(
      track.toTrackModel(),
      contextLabel: 'Sonic Sync • ${active.title}',
    );
    if (active.positionSeconds > 0) {
      await player.seek(Duration(seconds: active.positionSeconds));
    }
    if (!active.isPlaying) {
      await player.pause();
    }
    if (!mounted) return;
    _showFeedback('Player synced to "${track.title}".');
  }

  Future<void> _handleHostPushPlayback(
    SocialSyncProvider provider,
    SyncSessionModel session,
  ) async {
    final player = _activePlayerProvider;
    final track = player?.state.currentTrack;
    final pos = player?.state.position.inSeconds ?? session.positionSeconds;
    final playing = player?.state.isPlaying ?? !session.isPlaying;

    final updated = await provider.pushPlayback(
      sessionId: session.sessionId,
      trackId: track?.id,
      positionSeconds: pos,
      isPlaying: playing,
    );
    if (!mounted) return;
    if (updated != null) {
      _showFeedback('Session playback state updated for synced members.');
    } else if (provider.errorMessage != null) {
      _showFeedback(provider.errorMessage!);
    }
  }

  Future<void> _handleLeaveOrEnd(
    SocialSyncProvider provider,
    SyncSessionModel session,
  ) async {
    final isHost = session.isHost;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text(isHost ? 'End sync session?' : 'Leave sync session?'),
          content: Text(
            isHost
                ? 'Ending "${session.title}" closes the private room for all joined members.'
                : 'You can rejoin later with the invite code if the session is still active.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              child: Text(isHost ? 'End Session' : 'Leave'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    final ok = isHost
        ? await provider.endSession(session.sessionId)
        : await provider.leaveSession(session.sessionId);
    if (!mounted) return;
    if (ok) {
      _showFeedback(isHost ? 'Sync session ended.' : 'Left sync session.');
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
              'Sonic Sync',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            actions: <Widget>[
              if (!provider.isUnauthenticated)
                IconButton(
                  tooltip: 'Listening Insights',
                  onPressed: () =>
                      Navigator.of(context)
                          .pushNamed(RouteNames.listeningInsights),
                  icon: const Icon(Icons.insights_rounded),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: IconButton(
                  tooltip: provider.isUnauthenticated ? 'Sign In' : 'Profile',
                  onPressed: () => Navigator.of(context).pushNamed(
                    provider.isUnauthenticated
                        ? RouteNames.signIn
                        : RouteNames.profile,
                  ),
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
    SocialSyncProvider provider,
    bool hasMiniPlayer,
  ) {
    if (provider.isLoading && !provider.hasLoadedOnce) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.isUnauthenticated) {
      return _buildGuestGate(context, provider);
    }

    final bottomPadding = hasMiniPlayer ? 112.0 : 32.0;
    final session = provider.primarySession;

    return RefreshIndicator(
      onRefresh: () => provider.loadOverview(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPadding),
        children: <Widget>[
          if (provider.errorMessage != null) ...<Widget>[
            _buildErrorBanner(context, provider.errorMessage!),
            const SizedBox(height: 12),
          ],
          if (session != null) ...<Widget>[
            _buildActiveSessionCard(context, provider, session),
            const SizedBox(height: 16),
          ],
          _buildStartOrJoinCard(context, provider),
          const SizedBox(height: 20),
          _buildPersonalSonicSummaryCard(context, provider.sonicSummary),
          const SizedBox(height: 20),
          _buildSessionPlaylistsCard(context, provider),
        ],
      ),
    );
  }

  Widget _buildGuestGate(BuildContext context, SocialSyncProvider provider) {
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
                Icons.spatial_audio_rounded,
                size: 40,
                color: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
              ),
              const SizedBox(height: 14),
              Text(
                provider.isSessionExpired
                    ? 'Session Expired'
                    : 'Sign In to Use Sonic Sync',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                provider.errorMessage ?? 'Private listening sync rooms and invite codes require an authenticated Cadence AI account.',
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

  Widget _buildActiveSessionCard(
    BuildContext context,
    SocialSyncProvider provider,
    SyncSessionModel session,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentGreen = isDark ? const Color(0xFF4AE176) : AppColors.success;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;
    final track = session.currentTrack;
    final progress = (track != null && track.durationSeconds > 0)
        ? (session.positionSeconds / track.durationSeconds).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      key: ValueKey<String>('active_sync_session_${session.sessionId}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF292933) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFFD0BCFF).withValues(alpha: 0.35)
              : AppColors.primary.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0D0D16)
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: accentGreen,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'PRIVATE ROOM • ${session.memberCount} SYNCED',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: accentGreen,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ActionChip(
                key: const ValueKey<String>('copy_sync_invite_code_chip'),
                avatar: const Icon(Icons.copy_rounded, size: 15),
                label: Text(session.inviteCode),
                onPressed: () => _copyText(session.inviteCode, 'Invite code'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            session.title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Hosted by ${session.hostDisplayName} • Private invite-only',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1B1B24)
                  : theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.graphic_eq_rounded,
                        color: isDark
                            ? const Color(0xFFD0BCFF)
                            : AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            track?.title ?? 'No Track Synced Yet',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            track?.artistName ??
                                (session.isHost
                                    ? 'Play a track and tap Push Playback'
                                    : 'Waiting for host to sync a track'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (track != null) ...<Widget>[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        _formatSeconds(session.positionSeconds),
                        style: theme.textTheme.labelSmall,
                      ),
                      Text(
                        _formatSeconds(track.durationSeconds),
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final member in session.members)
                Chip(
                  avatar: CircleAvatar(
                    radius: 11,
                    child: Text(
                      member.displayName.isNotEmpty
                          ? member.displayName[0].toUpperCase()
                          : 'L',
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                  label: Text(
                    member.isHost
                        ? '${member.displayName} (Host)'
                        : member.displayName,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton(
                  key: const ValueKey<String>('sync_to_player_btn'),
                  onPressed: provider.isMutating
                      ? null
                      : () => session.isHost
                            ? _handleHostPushPlayback(provider, session)
                            : _handleSyncToLocalPlayer(provider, session),
                  style: FilledButton.styleFrom(
                    backgroundColor: isDark
                        ? const Color(0xFFD0BCFF)
                        : AppColors.primary,
                    foregroundColor: isDark
                        ? const Color(0xFF3C0091)
                        : Colors.white,
                  ),
                  child: Text(
                    session.isHost ? 'Push Playback' : 'Sync to Player',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: const ValueKey<String>('leave_or_end_sync_btn'),
                onPressed: provider.isMutating
                    ? null
                    : () => _handleLeaveOrEnd(provider, session),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                ),
                child: Text(session.isHost ? 'End' : 'Leave'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStartOrJoinCard(
    BuildContext context,
    SocialSyncProvider provider,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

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
          Text(
            'Private Listening Rooms',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Start a private invite-only sync session or join a friend using their session code.',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey<String>('start_sync_session_btn'),
              onPressed: provider.isMutating
                  ? null
                  : () => _showCreateSessionDialog(provider),
              child: const Text('Start Private Sync Session'),
            ),
          ),
          const SizedBox(height: 14),
          Form(
            key: _joinFormKey,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: TextFormField(
                    key: const ValueKey<String>('join_invite_code_field'),
                    controller: _inviteController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Invite Code',
                      hintText: 'CAD-XXXX',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    validator: (String? value) {
                      final code = value?.trim() ?? '';
                      if (code.length < 4) {
                        return 'Enter a valid code.';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    key: const ValueKey<String>('join_sync_session_btn'),
                    onPressed: provider.isMutating
                        ? null
                        : () => _handleJoinByCode(provider),
                    child: const Text('Join'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalSonicSummaryCard(
    BuildContext context,
    PersonalSonicSummaryModel summary,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

    final shareText = summary.totalPlays == 0
        ? 'Cadence AI Listening Summary: Start listening to build your personal sonic profile.'
        : 'Cadence AI Sonic Summary: ${summary.totalPlays} plays'
              '${summary.topGenre != null ? ' • Top Genre: ${summary.topGenre}' : ''}'
              '${summary.averageBpm != null ? ' • Avg Tempo: ${summary.averageBpm} BPM' : ''}.';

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
                  'Your Sonic Summary',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.of(context)
                        .pushNamed(RouteNames.listeningInsights),
                child: const Text('Insights'),
              ),
            ],
          ),
          Text(
            'Computed from your private MongoDB listening history.',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricTile(
                  label: 'Plays',
                  value: '${summary.totalPlays}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Top Genre',
                  value: summary.topGenre ?? '—',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Avg BPM',
                  value: summary.averageBpm != null
                      ? '${summary.averageBpm}'
                      : '—',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            key: const ValueKey<String>('copy_sonic_summary_btn'),
            onPressed: () => _copyText(shareText, 'Sonic summary'),
            child: const Text('Copy Shareable Summary'),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionPlaylistsCard(
    BuildContext context,
    SocialSyncProvider provider,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;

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
                  'Your Session Playlists',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed(RouteNames.playlists),
                child: const Text('All Playlists'),
              ),
            ],
          ),
          if (provider.playlists.isEmpty)
            Text(
              'Create a personal playlist to launch a private sync room around it.',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            )
          else
            for (final pl in provider.playlists) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          pl.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${pl.trackCount} tracks • ${pl.visibility}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: provider.isMutating
                        ? null
                        : () => _showCreateSessionDialog(
                            provider,
                            preselectedPlaylistId: pl.playlistId,
                            suggestedTitle: '${pl.name} Sync',
                          ),
                    child: const Text('Sync'),
                  ),
                ],
              ),
            ],
        ],
      ),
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

  static String _formatSeconds(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final mins = safe ~/ 60;
    final secs = safe % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
}

class _CreateSyncSessionDialog extends StatefulWidget {
  const _CreateSyncSessionDialog({required this.initialTitle});

  final String initialTitle;

  @override
  State<_CreateSyncSessionDialog> createState() =>
      _CreateSyncSessionDialogState();
}

class _CreateSyncSessionDialogState extends State<_CreateSyncSessionDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Start Private Sync Session'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Sessions are private by default. Only authenticated listeners with your invite code can join.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey<String>('create_sync_title_field'),
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Session Title',
                border: OutlineInputBorder(),
              ),
              maxLength: 80,
              validator: (String? value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.length < 3) {
                  return 'Title must be at least 3 characters.';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('confirm_create_sync_btn'),
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop(_titleController.text.trim());
            }
          },
          child: const Text('Start Session'),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1B1B24)
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: isDark
                  ? const Color(0xFFCBC3D7)
                  : theme.colorScheme.onSurfaceVariant,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
