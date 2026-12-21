import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../downloads/providers/download_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../providers/permissions_provider.dart';

/// Cadence AI Runtime Permissions & Governance screen (Stitch
/// `cadence_ai_permissions_governance`, SRS FR-ONB-02, BR-018, NFR-COMP-02,
/// NFR-COMP-03, §12.2, Screen 30).
///
/// Follows strict least-privilege governance:
/// - Explains each permission's exact purpose BEFORE triggering the native
///   Android/iOS OS prompt (`FR-ONB-02`).
/// - Requests only permissions tied to genuine Cadence AI capabilities
///   (Notifications, Microphone, optional Local Audio Media).
/// - Never bypasses OS privacy controls: permanently denied permissions show
///   clear non-blocking guidance and an `Open OS Settings` handoff.
/// - Re-queries live OS permission states automatically when returning from
///   system settings (`AppLifecycleState.resumed`).
class PermissionsGovernanceScreen extends StatefulWidget {
  const PermissionsGovernanceScreen({
    super.key,
    this.permissionsProvider,
    this.downloadProvider,
    this.playerProvider,
    this.platformOverride,
  });

  final PermissionsProvider? permissionsProvider;
  final DownloadProvider? downloadProvider;
  final PlayerProvider? playerProvider;
  final TargetPlatform? platformOverride;

  @override
  State<PermissionsGovernanceScreen> createState() =>
      _PermissionsGovernanceScreenState();
}

class _PermissionsGovernanceScreenState
    extends State<PermissionsGovernanceScreen>
    with WidgetsBindingObserver {
  static const Color _bgDark = Color(0xFF13121C);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceHighest = Color(0xFF34343E);
  static const Color _borderSubtle = Color(0xFF494454);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _primaryFixed = Color(0xFFE9DDFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _signalGreen = Color(0xFF4AE176);
  static const Color _warningAmber = Color(0xFFF59E0B);
  static const Color _errorRose = Color(0xFFFFB4AB);
  static const Color _errorContainer = Color(0xFF93000A);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _textMuted = Color(0xFF958EA0);

  PermissionsProvider? _ownedProvider;
  PermissionsProvider? _activeProvider;
  DownloadProvider? _activeDownloadProvider;
  PlayerProvider? _activePlayerProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _activeDownloadProvider =
        widget.downloadProvider ?? _maybeRead<DownloadProvider>(context);
    _activePlayerProvider =
        widget.playerProvider ?? _maybeRead<PlayerProvider>(context);

    if (_activeProvider == null) {
      final inherited = _maybeRead<PermissionsProvider>(context);
      if (widget.permissionsProvider != null) {
        _activeProvider = widget.permissionsProvider;
      } else if (inherited != null) {
        _activeProvider = inherited;
      } else {
        _ownedProvider = PermissionsProvider();
        _activeProvider = _ownedProvider;
      }

      final provider = _activeProvider!;
      if (!provider.hasLoadedOnce && !provider.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            provider.refreshAll();
          }
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _activeProvider?.refreshAll(silent: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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

  TargetPlatform get _effectivePlatform =>
      widget.platformOverride ?? defaultTargetPlatform;

  String get _platformBadgeLabel {
    switch (_effectivePlatform) {
      case TargetPlatform.android:
        return 'Android OS';
      case TargetPlatform.iOS:
        return 'iOS';
      case TargetPlatform.windows:
        return 'Windows';
      case TargetPlatform.macOS:
        return 'macOS';
      case TargetPlatform.linux:
        return 'Linux';
      case TargetPlatform.fuchsia:
        return 'Fuchsia';
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    const mb = 1024 * 1024;
    const gb = 1024 * 1024 * 1024;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  void _showFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Displays the SRS FR-ONB-02 pre-prompt purpose explanation dialog BEFORE
  /// invoking the native Android/iOS OS permission dialog.
  Future<void> _explainAndRequestPermission(
    PermissionsProvider provider,
    AppPermissionType type,
  ) async {
    final metadata = PermissionService.metadataFor(
      type,
      platform: _effectivePlatform,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final shouldProceed = await AppDialog.showConfirmation(
      context,
      title: 'Allow ${metadata.title}?',
      message: metadata.prePromptExplanation,
      confirmLabel: 'Continue to OS Prompt',
      cancelLabel: 'Not Now',
      badgeLabel: 'Runtime Permission',
      confirmIcon: _iconForPermission(type),
      confirmButtonKey: const Key('permission_dialog_continue'),
      cancelButtonKey: const Key('permission_dialog_cancel'),
      extraContent: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isDark
              ? _surfaceLow
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'OS Permission: ${metadata.osIdentifier}',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: isDark
                ? _textMuted
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );

    if (!shouldProceed || !mounted) return;

    await provider.requestPermission(type);
    if (!mounted) return;
    final message = provider.statusMessage ?? provider.errorMessage;
    if (message != null && message.isNotEmpty) {
      _showFeedback(message);
    }
  }

  Future<void> _openOsSettings(
    PermissionsProvider provider, {
    AppPermissionType? type,
  }) async {
    await provider.openSystemSettings(
      permission: type,
      beforeOpen: _activePlayerProvider?.persistSessionNow,
    );
    if (!mounted) return;
    final message = provider.statusMessage;
    if (message != null && message.isNotEmpty) {
      _showFeedback(message);
    }
  }

  static IconData _iconForPermission(AppPermissionType type) {
    switch (type) {
      case AppPermissionType.notifications:
        return Icons.notifications_active_outlined;
      case AppPermissionType.microphone:
        return Icons.graphic_eq_rounded;
      case AppPermissionType.storage:
        return Icons.audio_file_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark ? _bgDark : theme.scaffoldBackgroundColor;
    final barColor = isDark ? _surfaceLowest : theme.colorScheme.surface;

    final listenables = <Listenable>[
      provider,
      ?_activeDownloadProvider,
      ?_activePlayerProvider,
    ];

    return Scaffold(
      backgroundColor: canvasColor,
      appBar: AppBar(
        backgroundColor: barColor,
        elevation: 0,
        leading: IconButton(
          key: const Key('permissions_back_button'),
          tooltip: 'Go back',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'Permissions Governance',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          Center(
            child: Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? _surfaceHigh
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isDark
                      ? _borderSubtle.withValues(alpha: 0.45)
                      : theme.colorScheme.outlineVariant,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                'SYSTEM',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: isDark
                      ? _textSecondary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          IconButton(
            key: const Key('permissions_close_button'),
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge(listenables),
        builder: (context, _) {
          return RefreshIndicator(
            onRefresh: () => provider.refreshAll(silent: true),
            color: _primaryViolet,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: <Widget>[
                _buildStatusTelemetryBar(context, provider, isDark),
                const SizedBox(height: 14),
                _buildHeroHeader(context, isDark),
                const SizedBox(height: 16),

                if (provider.errorMessage != null) ...<Widget>[
                  _PermissionsErrorBanner(
                    message: provider.errorMessage!,
                    onRetry: () => provider.refreshAll(),
                  ),
                  const SizedBox(height: 14),
                ],

                if (provider.isLoading && !provider.hasLoadedOnce)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: CircularProgressIndicator(color: _primaryViolet),
                    ),
                  )
                else ...<Widget>[
                  for (final type
                      in PermissionService.governedPermissions) ...<Widget>[
                    _PermissionGovernanceCard(
                      key: Key('permission_card_${type.name}'),
                      metadata: PermissionService.metadataFor(
                        type,
                        platform: _effectivePlatform,
                      ),
                      status: provider.statusFor(type),
                      notificationAvailability:
                          type == AppPermissionType.notifications
                          ? provider.notificationAvailability
                          : null,
                      icon: _iconForPermission(type),
                      isRequesting: provider.activeRequest == type,
                      disableActions: provider.isRequesting,
                      onRequest: () =>
                          _explainAndRequestPermission(provider, type),
                      onOpenSettings: () =>
                          _openOsSettings(provider, type: type),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],

                const SizedBox(height: 6),
                _OsManagedCapabilitiesCard(
                  isDark: isDark,
                  vaultCount: _activeDownloadProvider?.completedCount ?? 0,
                  vaultBytesFormatted: _formatBytes(
                    _activeDownloadProvider?.totalVaultDiskBytes ?? 0,
                  ),
                  onOpenStorageSettings: () =>
                      Navigator.of(context)
                          .pushNamed(RouteNames.storageSettings),
                ),
                const SizedBox(height: 14),
                _PrivacyCharterCard(
                  isDark: isDark,
                  onOpenPrivacySettings: () =>
                      Navigator.of(context)
                          .pushNamed(RouteNames.privacySettings),
                ),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: Listenable.merge(listenables),
        builder: (context, _) {
          final hasTrack = _activePlayerProvider?.state.currentTrack != null;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (hasTrack) const MiniPlayer(),
              _buildBottomFooter(context, provider, isDark),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatusTelemetryBar(
    BuildContext context,
    PermissionsProvider provider,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final granted = provider.grantedCount;
    final blocked = provider.deniedOrBlockedCount;
    final optionalPending = provider.optionalPendingCount;

    final String secondarySummary;
    final Color secondaryColor;
    if (blocked > 0) {
      secondarySummary = '$blocked Needs Action';
      secondaryColor = _warningAmber;
    } else if (optionalPending > 0) {
      secondarySummary = '$optionalPending Optional';
      secondaryColor = _primaryContainer;
    } else if (granted == provider.totalCount) {
      secondarySummary = 'All Active';
      secondaryColor = _signalGreen;
    } else {
      secondarySummary = 'OS Managed';
      secondaryColor = _textMuted;
    }

    return Row(
      children: <Widget>[
        Flexible(
          child: Container(
            key: const Key('permissions_summary_pill'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isDark
                  ? _surfaceHigh
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: blocked > 0 ? _warningAmber : _signalGreen,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: isDark
                            ? _textSecondary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      children: <InlineSpan>[
                        const TextSpan(text: 'PERMISSIONS • '),
                        TextSpan(
                          text: '$granted Granted',
                          style: const TextStyle(color: _signalGreen),
                        ),
                        const TextSpan(text: ' • '),
                        TextSpan(
                          text: secondarySummary,
                          style: TextStyle(color: secondaryColor),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          _platformBadgeLabel.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: isDark ? _textMuted : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildHeroHeader(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(
              Icons.verified_user_outlined,
              size: 18,
              color: isDark ? _primaryViolet : theme.colorScheme.primary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'LEAST-PRIVILEGE AUDIO GOVERNANCE',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: isDark ? _primaryViolet : theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Device Permissions & Privacy',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: isDark ? _textPrimary : theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Cadence AI requests runtime permissions only when you choose to use '
          'a feature and explains why before showing any OS prompt. Core music '
          'playback works even if optional permissions stay off.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isDark ? _textSecondary : theme.colorScheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _buildBottomFooter(
    BuildContext context,
    PermissionsProvider provider,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: isDark ? _surfaceLowest : theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: isDark
                ? _borderSubtle.withValues(alpha: 0.35)
                : theme.colorScheme.outlineVariant,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Row(
            children: <Widget>[
              TextButton.icon(
                key: const Key('permissions_refresh_button'),
                onPressed: provider.isLoading || provider.isRequesting
                    ? null
                    : () => provider.refreshAll(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Refresh'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    key: const Key('permissions_done_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _primaryContainer,
                      foregroundColor: _onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.done_all_rounded, size: 19),
                    label: const Text(
                      'Done',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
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

class _PermissionGovernanceCard extends StatelessWidget {
  const _PermissionGovernanceCard({
    super.key,
    required this.metadata,
    required this.status,
    required this.icon,
    required this.isRequesting,
    required this.disableActions,
    required this.onRequest,
    required this.onOpenSettings,
    this.notificationAvailability,
  });

  final PermissionMetadata metadata;
  final AppPermissionStatus status;
  final NotificationAvailabilityInfo? notificationAvailability;
  final IconData icon;
  final bool isRequesting;
  final bool disableActions;
  final VoidCallback onRequest;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? _PermissionsGovernanceScreenState._surfaceContainer
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? _PermissionsGovernanceScreenState._borderSubtle.withValues(
            alpha: 0.35,
          )
        : theme.colorScheme.outlineVariant;

    final bool isGrantedLike = status.isGrantedLike;
    final bool isBlockedOrDenied =
        status == AppPermissionStatus.denied ||
        status == AppPermissionStatus.permanentlyDenied ||
        status == AppPermissionStatus.restricted;

    final Color iconBgColor;
    final Color iconFgColor;
    final Color badgeBgColor;
    final Color badgeFgColor;

    if (isGrantedLike) {
      iconBgColor = isDark
          ? _PermissionsGovernanceScreenState._surfaceHighest
          : const Color(0xFF4AE176).withValues(alpha: 0.14);
      iconFgColor = _PermissionsGovernanceScreenState._signalGreen;
      badgeBgColor = _PermissionsGovernanceScreenState._signalGreen.withValues(
        alpha: 0.16,
      );
      badgeFgColor = _PermissionsGovernanceScreenState._signalGreen;
    } else if (status == AppPermissionStatus.permanentlyDenied ||
        status == AppPermissionStatus.restricted) {
      iconBgColor = _PermissionsGovernanceScreenState._errorContainer
          .withValues(alpha: 0.32);
      iconFgColor = _PermissionsGovernanceScreenState._errorRose;
      badgeBgColor = _PermissionsGovernanceScreenState._errorContainer
          .withValues(alpha: 0.35);
      badgeFgColor = _PermissionsGovernanceScreenState._errorRose;
    } else if (status == AppPermissionStatus.denied) {
      iconBgColor = _PermissionsGovernanceScreenState._warningAmber.withValues(
        alpha: 0.18,
      );
      iconFgColor = _PermissionsGovernanceScreenState._warningAmber;
      badgeBgColor = _PermissionsGovernanceScreenState._warningAmber.withValues(
        alpha: 0.18,
      );
      badgeFgColor = _PermissionsGovernanceScreenState._warningAmber;
    } else {
      iconBgColor = _PermissionsGovernanceScreenState._primaryContainer
          .withValues(alpha: 0.2);
      iconFgColor = isDark
          ? _PermissionsGovernanceScreenState._primaryViolet
          : theme.colorScheme.primary;
      badgeBgColor = _PermissionsGovernanceScreenState._primaryContainer
          .withValues(alpha: 0.22);
      badgeFgColor = isDark
          ? _PermissionsGovernanceScreenState._primaryFixed
          : theme.colorScheme.primary;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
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
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconFgColor, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            metadata.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? _PermissionsGovernanceScreenState
                                        ._textPrimary
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          key: Key('permission_badge_${metadata.type.name}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBgColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (isGrantedLike) ...<Widget>[
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 12,
                                  color: badgeFgColor,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                status.badgeLabel.toUpperCase(),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: badgeFgColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      metadata.purposeSummary,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? _PermissionsGovernanceScreenState._textSecondary
                            : theme.colorScheme.onSurfaceVariant,
                        height: 1.42,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (isBlockedOrDenied) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              key: Key('permission_guidance_${metadata.type.name}'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? _PermissionsGovernanceScreenState._surfaceLow
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: badgeFgColor.withValues(alpha: 0.35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: badgeFgColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (notificationAvailability != null &&
                              (notificationAvailability!.status ==
                                      NotificationAvailabilityStatus
                                          .appNotificationsDisabled ||
                                  notificationAvailability!.status ==
                                      NotificationAvailabilityStatus
                                          .mediaChannelDisabled))
                          ? notificationAvailability!.guidanceMessage
                          : metadata.deniedGuidance,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        height: 1.4,
                        color: isDark
                            ? _PermissionsGovernanceScreenState._textSecondary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),
          _buildBottomRow(context, isDark),
        ],
      ),
    );
  }

  Widget _buildBottomRow(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final mutedColor = isDark
        ? _PermissionsGovernanceScreenState._textMuted
        : theme.colorScheme.onSurfaceVariant;

    if (status.isGrantedLike) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: isDark
              ? _PermissionsGovernanceScreenState._surfaceLow
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: _PermissionsGovernanceScreenState._signalGreen,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                metadata.featureScopeNote,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isDark
                      ? _PermissionsGovernanceScreenState._textSecondary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (status == AppPermissionStatus.granted) ...<Widget>[
              const SizedBox(width: 8),
              InkWell(
                key: Key('permission_manage_${metadata.type.name}'),
                onTap: disableActions ? null : onOpenSettings,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    'OS Settings',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isDark
                          ? _PermissionsGovernanceScreenState._primaryViolet
                          : theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    if (status.canRequestDirectly) {
      return Row(
        children: <Widget>[
          Expanded(
            child: Text(
              metadata.osIdentifier,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(color: mutedColor),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.icon(
            key: Key('permission_request_${metadata.type.name}'),
            style: FilledButton.styleFrom(
              backgroundColor:
                  _PermissionsGovernanceScreenState._primaryContainer,
              foregroundColor: _PermissionsGovernanceScreenState._onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: disableActions ? null : onRequest,
            icon: isRequesting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _PermissionsGovernanceScreenState._onPrimary,
                    ),
                  )
                : const Icon(Icons.verified_user_outlined, size: 16),
            label: Text(
              status == AppPermissionStatus.denied
                  ? 'Review & Retry'
                  : 'Review & Allow',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
        ],
      );
    }

    if (status.requiresSettingsRedirect) {
      return Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'Managed in OS App Settings',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(color: mutedColor),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            key: Key('permission_settings_${metadata.type.name}'),
            style: OutlinedButton.styleFrom(
              foregroundColor: isDark
                  ? _PermissionsGovernanceScreenState._primaryViolet
                  : theme.colorScheme.primary,
              side: BorderSide(
                color:
                    (isDark
                            ? _PermissionsGovernanceScreenState._primaryViolet
                            : theme.colorScheme.primary)
                        .withValues(alpha: 0.6),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: disableActions ? null : onOpenSettings,
            icon: const Icon(Icons.settings_outlined, size: 16),
            label: const Text(
              'Open OS Settings',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
        ],
      );
    }

    // Restricted or unavailable on desktop/non-mobile runtime
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: isDark
            ? _PermissionsGovernanceScreenState._surfaceLow
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status == AppPermissionStatus.restricted
            ? 'Restricted by device or parental policy — cannot be requested.'
            : '${metadata.osIdentifier} • Managed on Android & iOS mobile builds.',
        style: theme.textTheme.labelSmall?.copyWith(color: mutedColor),
      ),
    );
  }
}

class _OsManagedCapabilitiesCard extends StatelessWidget {
  const _OsManagedCapabilitiesCard({
    required this.isDark,
    required this.vaultCount,
    required this.vaultBytesFormatted,
    required this.onOpenStorageSettings,
  });

  final bool isDark;
  final int vaultCount;
  final String vaultBytesFormatted;
  final VoidCallback onOpenStorageSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardColor = isDark
        ? _PermissionsGovernanceScreenState._surfaceContainer
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? _PermissionsGovernanceScreenState._borderSubtle.withValues(
            alpha: 0.35,
          )
        : theme.colorScheme.outlineVariant;

    return Container(
      padding: const EdgeInsets.all(16),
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
              Icon(
                Icons.headphones_outlined,
                size: 19,
                color: isDark
                    ? _PermissionsGovernanceScreenState._signalGreen
                    : theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'No Extra Permission Required',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? _PermissionsGovernanceScreenState._textPrimary
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _CapabilityBullet(
            isDark: isDark,
            icon: Icons.folder_outlined,
            title: 'Offline Vault (App-Private Storage)',
            detail: vaultCount > 0
                ? '$vaultCount verified ${vaultCount == 1 ? 'track' : 'tracks'} • $vaultBytesFormatted stored privately without broad disk permissions.'
                : 'Downloads stay inside app-private storage ($vaultBytesFormatted used) with no broad storage permission required.',
          ),
          const SizedBox(height: 8),
          _CapabilityBullet(
            isDark: isDark,
            icon: Icons.bluetooth_audio_rounded,
            title: 'Bluetooth & USB Audio Routing',
            detail: 'Handled automatically via standard Android/iOS audio sessions. Cadence AI does not request location, nearby scan, or kernel/USB passthrough permissions.',
          ),
          const SizedBox(height: 8),
          _CapabilityBullet(
            isDark: isDark,
            icon: Icons.favorite_border_rounded,
            title: 'Biometrics & Health Sensors',
            detail: 'Not requested. Per SRS §12.2, Cadence AI does not collect biometric, heart-rate, or health telemetry.',
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              key: const Key('permissions_open_storage_link'),
              onTap: onOpenStorageSettings,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        'Manage Offline & Storage Settings',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: isDark
                              ? _PermissionsGovernanceScreenState._primaryViolet
                              : theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 15,
                      color: isDark
                          ? _PermissionsGovernanceScreenState._primaryViolet
                          : theme.colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CapabilityBullet extends StatelessWidget {
  const _CapabilityBullet({
    required this.isDark,
    required this.icon,
    required this.title,
    required this.detail,
  });

  final bool isDark;
  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            icon,
            size: 16,
            color: isDark
                ? _PermissionsGovernanceScreenState._textMuted
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? _PermissionsGovernanceScreenState._textPrimary
                      : theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  height: 1.4,
                  color: isDark
                      ? _PermissionsGovernanceScreenState._textSecondary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PrivacyCharterCard extends StatelessWidget {
  const _PrivacyCharterCard({
    required this.isDark,
    required this.onOpenPrivacySettings,
  });

  final bool isDark;
  final VoidCallback onOpenPrivacySettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? _PermissionsGovernanceScreenState._surfaceHigh
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? _PermissionsGovernanceScreenState._borderSubtle.withValues(
                  alpha: 0.35,
                )
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _PermissionsGovernanceScreenState._primaryViolet
                  .withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.enhanced_encryption_outlined,
              size: 20,
              color: isDark
                  ? _PermissionsGovernanceScreenState._primaryViolet
                  : theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Least-Privilege Privacy Commitment',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? _PermissionsGovernanceScreenState._textPrimary
                        : theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Cadence AI respects OS privacy controls at all times. '
                  'Permissions are never requested silently, audio is never '
                  'captured in the background, and you can revoke any granted '
                  'permission anytime in system settings.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? _PermissionsGovernanceScreenState._textSecondary
                        : theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                InkWell(
                  key: const Key('permissions_open_privacy_link'),
                  onTap: onOpenPrivacySettings,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            'Open Privacy Settings',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: isDark
                                  ? _PermissionsGovernanceScreenState
                                        ._primaryViolet
                                  : theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 15,
                          color: isDark
                              ? _PermissionsGovernanceScreenState._primaryViolet
                              : theme.colorScheme.primary,
                        ),
                      ],
                    ),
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

class _PermissionsErrorBanner extends StatelessWidget {
  const _PermissionsErrorBanner({required this.message, required this.onRetry});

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
            size: 18,
            color: Color(0xFFFF8693),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
