import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../audio_settings/models/audio_settings_model.dart';
import '../../audio_settings/providers/audio_settings_provider.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/download_model.dart';
import '../providers/download_provider.dart';
import '../widgets/download_progress_tile.dart';
import '../widgets/storage_usage_card.dart';

/// Cadence AI Offline Vault & Downloads screen (SRS Screen 12, FR-DL-01,
/// FR-DL-02, NFR-REL-03) matching Stitch `cadence_ai_downloads_offline_vault`
/// and `DESIGN.md`.
///
/// Manages real HTTP streaming downloads into local device storage, byte-level
/// progress, cancellation, retry, local file verification, explicit
/// confirmation for destructive removals, and local `file://` offline playback.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({
    super.key,
    this.provider,
    this.playerProvider,
    this.audioSettingsProvider,
  });

  /// Optional provider overrides for route-level injection or widget testing.
  final DownloadProvider? provider;
  final PlayerProvider? playerProvider;
  final AudioSettingsProvider? audioSettingsProvider;

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  static const Color _bgDark = Color(0xFF12121B);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1E1E28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderSubtle = Color(0xFF2C2C3D);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _electricBlue = Color(0xFF4B8EFF);
  static const Color _signalGreen = Color(0xFF4AE176);
  static const Color _errorRose = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _textMuted = Color(0xFF958E9F);

  final TextEditingController _searchController = TextEditingController();
  DownloadProvider? _ownedProvider;
  DownloadProvider? _activeProvider;
  bool _showSearchBar = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_activeProvider != null) return;

    final inherited = _maybeRead<DownloadProvider>(context);
    final auth = _maybeRead<AuthProvider>(context);
    final audioSettings =
        widget.audioSettingsProvider ??
        _maybeRead<AudioSettingsProvider>(context);

    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      _ownedProvider = DownloadProvider(
        readAccessToken: auth?.getAccessToken,
        readDefaultQuality: () =>
            audioSettings?.settings.downloadQuality ?? 'lossless',
      );
      _activeProvider = _ownedProvider;
    }

    final provider = _activeProvider!;
    if (!provider.hasLoadedOnce && !provider.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadDownloads();
        }
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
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

  static T? _maybeWatch<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: true);
    } on ProviderNotFoundException {
      return null;
    }
  }

  PlayerProvider? _resolvePlayer(BuildContext context) {
    return widget.playerProvider ?? _maybeWatch<PlayerProvider>(context);
  }

  AudioSettingsProvider? _resolveAudioSettings(BuildContext context) {
    return widget.audioSettingsProvider ??
        _maybeWatch<AudioSettingsProvider>(context);
  }

  Future<void> _playOfflineItem(
    DownloadProvider provider,
    DownloadModel item,
  ) async {
    if (!item.canPlayOffline) {
      _showSnack('File is not verified locally yet. Tap Retry to download.');
      return;
    }
    final player = widget.playerProvider ?? _maybeRead<PlayerProvider>(context);
    if (player == null) {
      _showSnack('Audio player is unavailable in this view.');
      return;
    }

    final playable = provider.filteredCompletedDownloads
        .where((entry) => entry.canPlayOffline)
        .toList(growable: false);
    final tracks = playable
        .map((entry) => entry.toOfflineTrackModel())
        .toList(growable: false);
    final index = tracks.indexWhere((track) => track.id == item.trackId);

    if (index >= 0) {
      await player.playTrack(
        tracks[index],
        queue: tracks,
        queueIndex: index,
        contextLabel: 'Offline Vault',
      );
    } else {
      await player.playTrack(
        item.toOfflineTrackModel(),
        contextLabel: 'Offline Vault',
      );
    }
  }

  Future<void> _shuffleVault(DownloadProvider provider) async {
    final completed = provider.completedDownloads;
    if (completed.isEmpty) {
      _showSnack('Download at least one track to shuffle your Offline Vault.');
      return;
    }
    final player = widget.playerProvider ?? _maybeRead<PlayerProvider>(context);
    if (player == null) {
      _showSnack('Audio player is unavailable in this view.');
      return;
    }
    final shuffled = completed
        .map((entry) => entry.toOfflineTrackModel())
        .toList();
    shuffled.shuffle(math.Random());
    await player.playTrack(
      shuffled.first,
      queue: shuffled,
      queueIndex: 0,
      contextLabel: 'Offline Vault (Shuffled)',
    );
  }

  Future<void> _confirmRemoveDownload(
    DownloadProvider provider,
    DownloadModel item,
  ) async {
    final sizeLabel = Formatters.formatBytes(item.sizeBytes);
    final confirmed = await AppDialog.showConfirmation(
      context,
      title: 'Remove Download?',
      message:
          'Remove "${item.title}" ($sizeLabel) from this device? '
          'You can re-download it later when online.',
      confirmLabel: 'Remove',
      isDestructive: true,
      confirmButtonKey: const Key('confirm_remove_download_button'),
      impactItems: <AppDialogImpactItem>[
        AppDialogImpactItem(
          icon: Icons.delete_outline_rounded,
          title: item.title,
          subtitle: 'Removed from local offline storage',
          metric: '-$sizeLabel',
          tone: AppDialogImpactTone.destructive,
        ),
      ],
    );
    if (confirmed && mounted) {
      await provider.removeDownload(item.trackId);
    }
  }

  Future<void> _confirmClearAll(DownloadProvider provider) async {
    if (provider.downloads.isEmpty) {
      _showSnack('Offline Vault is already empty.');
      return;
    }
    final sizeLabel = Formatters.formatBytes(provider.totalStorageBytes);
    final count = provider.completedCount;
    final confirmed = await AppDialog.showConfirmation(
      context,
      title: 'Clear All Downloads?',
      message:
          'This will permanently delete $count verified '
          'offline ${count == 1 ? 'file' : 'files'} '
          '($sizeLabel) from local device storage.',
      confirmLabel: 'Clear All',
      isDestructive: true,
      confirmButtonKey: const Key('confirm_clear_all_downloads_button'),
      impactItems: <AppDialogImpactItem>[
        AppDialogImpactItem(
          icon: Icons.delete_sweep_rounded,
          title: '$count Offline ${count == 1 ? 'File' : 'Files'}',
          subtitle: 'Permanently removed from this device',
          metric: '-$sizeLabel',
          tone: AppDialogImpactTone.destructive,
        ),
      ],
    );
    if (confirmed && mounted) {
      await provider.clearAllDownloads();
    }
  }

  Future<void> _openStorageManagementSheet(DownloadProvider provider) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _textMuted.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Manage Offline Storage',
                  style: AppTextStyles.titleLarge.copyWith(color: _textPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  '${Formatters.formatBytes(provider.totalStorageBytes)} across '
                  '${provider.completedCount} verified local '
                  '${provider.completedCount == 1 ? 'file' : 'files'}.',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: _textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                Material(
                  color: _surfaceLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    side: const BorderSide(color: _borderSubtle),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.verified_outlined,
                          color: _signalGreen,
                        ),
                        title: Text(
                          'Verify Local Files',
                          style: AppTextStyles.titleSmall.copyWith(
                            color: _textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'Check every downloaded file on disk and refresh byte totals.',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: _textSecondary,
                          ),
                        ),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          provider.verifyLocalVault();
                        },
                      ),
                      const Divider(height: 1, color: _borderSubtle),
                      ListTile(
                        leading: const Icon(
                          Icons.tune_rounded,
                          color: _primaryViolet,
                        ),
                        title: Text(
                          'Download Quality Settings',
                          style: AppTextStyles.titleSmall.copyWith(
                            color: _textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'Adjust FLAC / Hi-Res / High Fidelity download quality tier.',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: _textSecondary,
                          ),
                        ),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          Navigator.of(context)
                              .pushNamed(RouteNames.audioSettings);
                        },
                      ),
                      const Divider(height: 1, color: _borderSubtle),
                      ListTile(
                        key: const Key('sheet_clear_all_downloads'),
                        leading: const Icon(
                          Icons.delete_sweep_outlined,
                          color: _errorRose,
                        ),
                        title: Text(
                          'Clear All Offline Downloads',
                          style: AppTextStyles.titleSmall.copyWith(
                            color: _errorRose,
                          ),
                        ),
                        subtitle: Text(
                          'Delete all local audio files from device storage.',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: _textSecondary,
                          ),
                        ),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _confirmClearAll(provider);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;
    final player = _resolvePlayer(context);
    final audioSettings = _resolveAudioSettings(context);

    final listenables = <Listenable>[provider, ?player, ?audioSettings];

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final activeTrackId = player?.state.currentTrack?.id;
        final isPlaying = player?.state.status.isActive ?? false;
        final downloadTier = AudioQualityTier.fromRaw(
          audioSettings?.settings.downloadQuality,
          fallback: AudioQualityTier.lossless,
        );
        final completedItems = provider.filteredCompletedDownloads;
        final activeItems = provider.filteredActiveDownloads;
        final availableTracks = provider.availableTracks;

        return Scaffold(
          backgroundColor: _bgDark,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildTopBar(provider),
                if (_showSearchBar) _buildSearchField(provider),
                Expanded(
                  child: RefreshIndicator(
                    color: _primaryViolet,
                    backgroundColor: _surfaceContainer,
                    onRefresh: provider.loadDownloads,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate([
                              _buildHeroHeader(provider),
                              const SizedBox(height: 16),
                              StorageUsageCard(
                                usedBytes: provider.totalStorageBytes,
                                audioBytes: provider.audioStorageBytes,
                                stemBytes: provider.stemStorageBytes,
                                fileCount: provider.completedCount,
                                isVerifying: provider.isVerifying,
                                onManageTap: () =>
                                    _openStorageManagementSheet(provider),
                              ),
                              const SizedBox(height: 14),
                              _buildOfflineModeCard(provider, downloadTier),
                              if (provider.errorMessage != null) ...[
                                const SizedBox(height: 12),
                                _FeedbackBanner(
                                  message: provider.errorMessage!,
                                  isError: true,
                                  onDismiss: provider.clearMessages,
                                ),
                              ] else if (provider.statusMessage != null) ...[
                                const SizedBox(height: 12),
                                _FeedbackBanner(
                                  message: provider.statusMessage!,
                                  isError: false,
                                  onDismiss: provider.clearMessages,
                                ),
                              ],
                              const SizedBox(height: 18),
                              _buildCategoryChips(provider),
                              const SizedBox(height: 14),
                              _buildActionBar(provider),
                              const SizedBox(height: 18),
                              if (provider.isLoading &&
                                  !provider.hasLoadedOnce) ...[
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 48),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      color: _primaryViolet,
                                    ),
                                  ),
                                ),
                              ] else ...[
                                if (activeItems.isNotEmpty) ...[
                                  _SectionHeader(
                                    title: 'Active & Queued Transfers',
                                    trailing: '${activeItems.length}',
                                  ),
                                  const SizedBox(height: 10),
                                  ...activeItems.map(
                                    (item) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 10,
                                      ),
                                      child: DownloadProgressTile(
                                        download: item,
                                        onCancel: item.isActive
                                            ? () => provider.cancelDownload(
                                                item.trackId,
                                              )
                                            : null,
                                        onRetry:
                                            (!item.isActive &&
                                                !provider.offlineOnlyMode)
                                            ? () => provider.retryDownload(
                                                item.trackId,
                                              )
                                            : null,
                                        onRemove: () => _confirmRemoveDownload(
                                          provider,
                                          item,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                ],
                                _SectionHeader(
                                  title: 'Downloaded Content',
                                  trailing: '${completedItems.length}',
                                ),
                                const SizedBox(height: 10),
                                if (completedItems.isEmpty)
                                  _buildEmptyVaultCard(provider)
                                else
                                  ...completedItems.map(
                                    (item) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 10,
                                      ),
                                      child: DownloadProgressTile(
                                        download: item,
                                        isCurrentlyPlaying:
                                            activeTrackId == item.trackId &&
                                            isPlaying,
                                        onTap: () =>
                                            _playOfflineItem(provider, item),
                                        onVerify: provider.verifyLocalVault,
                                        onRemove: () => _confirmRemoveDownload(
                                          provider,
                                          item,
                                        ),
                                      ),
                                    ),
                                  ),
                                if (!provider.offlineOnlyMode &&
                                    availableTracks.isNotEmpty) ...[
                                  const SizedBox(height: 22),
                                  _SectionHeader(
                                    title: 'Available for Offline Download',
                                    trailing: '${availableTracks.length}',
                                  ),
                                  const SizedBox(height: 10),
                                  ...availableTracks.map(
                                    (candidate) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 10,
                                      ),
                                      child: _AvailableTrackTile(
                                        option: candidate,
                                        onDownload: () =>
                                            provider.startDownload(
                                              candidate.toTrackModel(),
                                              quality: downloadTier.apiValue,
                                              category:
                                                  candidate.defaultCategory,
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SafeArea(top: false, child: MiniPlayer(floating: true)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar(DownloadProvider provider) {
    final canPop = Navigator.of(context).canPop();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          if (canPop)
            IconButton(
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: _textPrimary,
                size: 20,
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.all(10),
              child: Icon(
                Icons.offline_pin_rounded,
                color: _primaryViolet,
                size: 22,
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Library',
                  style: AppTextStyles.labelSmall.copyWith(
                    color: _textMuted,
                    letterSpacing: 0.6,
                  ),
                ),
                Text(
                  'Offline Vault & Downloads',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleMedium.copyWith(
                    color: _textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('downloads_search_toggle'),
            tooltip: _showSearchBar ? 'Close search' : 'Search downloads',
            onPressed: () {
              setState(() {
                _showSearchBar = !_showSearchBar;
                if (!_showSearchBar) {
                  _searchController.clear();
                  provider.setSearchQuery('');
                }
              });
            },
            icon: Icon(
              _showSearchBar ? Icons.close_rounded : Icons.search_rounded,
              color: _textPrimary,
            ),
          ),
          PopupMenuButton<String>(
            key: const Key('downloads_overflow_menu'),
            tooltip: 'More options',
            icon: const Icon(Icons.more_vert_rounded, color: _textPrimary),
            color: _surfaceHigh,
            onSelected: (value) {
              switch (value) {
                case 'verify':
                  provider.verifyLocalVault();
                case 'quality':
                  Navigator.of(context).pushNamed(RouteNames.audioSettings);
                case 'clear':
                  _confirmClearAll(provider);
              }
            },
            itemBuilder: (context) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'verify',
                child: Row(
                  children: [
                    Icon(Icons.verified_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Verify Local Files'),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'quality',
                child: Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Download Quality Settings'),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'clear',
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_sweep_outlined,
                      size: 18,
                      color: _errorRose,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Clear All Downloads',
                      style: TextStyle(color: _errorRose),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField(DownloadProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: TextField(
        key: const Key('downloads_search_input'),
        controller: _searchController,
        onChanged: provider.setSearchQuery,
        style: AppTextStyles.bodyMedium.copyWith(color: _textPrimary),
        decoration: InputDecoration(
          hintText: 'Filter downloaded tracks, artists, or albums...',
          hintStyle: AppTextStyles.bodySmall.copyWith(color: _textMuted),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: _textMuted,
            size: 20,
          ),
          suffixIcon: provider.searchQuery.isNotEmpty
              ? IconButton(
                  onPressed: () {
                    _searchController.clear();
                    provider.setSearchQuery('');
                  },
                  icon: const Icon(
                    Icons.clear_rounded,
                    color: _textMuted,
                    size: 18,
                  ),
                )
              : null,
          filled: true,
          fillColor: _surfaceContainer,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            borderSide: const BorderSide(color: _borderSubtle),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            borderSide: const BorderSide(color: _borderSubtle),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            borderSide: const BorderSide(color: _primaryViolet),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(DownloadProvider provider) {
    final activeCount = provider.activeTransferCount;
    final completedCount = provider.completedCount;

    final String badgeLabel;
    final Color badgeColor;
    final IconData badgeIcon;
    if (activeCount > 0) {
      badgeLabel = 'Downloading ($activeCount)';
      badgeColor = _primaryViolet;
      badgeIcon = Icons.downloading_rounded;
    } else if (completedCount > 0) {
      badgeLabel = 'Local Ready';
      badgeColor = _signalGreen;
      badgeIcon = Icons.offline_pin_rounded;
    } else {
      badgeLabel = 'Vault Empty';
      badgeColor = _textMuted;
      badgeIcon = Icons.folder_off_outlined;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            'Offline Vault',
            style: AppTextStyles.displayLarge.copyWith(
              color: _textPrimary,
              fontSize: 30,
            ),
          ),
        ),
        Container(
          key: const Key('vault_status_badge'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: badgeColor.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(badgeIcon, size: 14, color: badgeColor),
              const SizedBox(width: 5),
              Text(
                badgeLabel,
                style: AppTextStyles.labelSmall.copyWith(
                  color: badgeColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOfflineModeCard(
    DownloadProvider provider,
    AudioQualityTier downloadTier,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(
          color: provider.offlineOnlyMode
              ? _primaryViolet.withValues(alpha: 0.5)
              : _borderSubtle,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: provider.offlineOnlyMode
                      ? _primaryContainer.withValues(alpha: 0.22)
                      : _surfaceHigh,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  provider.offlineOnlyMode
                      ? Icons.cloud_off_rounded
                      : Icons.wifi_tethering_outlined,
                  color: provider.offlineOnlyMode
                      ? _primaryViolet
                      : _textSecondary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Offline-Only Mode',
                      style: AppTextStyles.titleSmall.copyWith(
                        color: _textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      provider.offlineOnlyMode
                          ? 'Network transfers paused. Playing verified local files only.'
                          : 'Restrict playback and vault sync to local device files.',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const Key('offline_only_mode_switch'),
                value: provider.offlineOnlyMode,
                activeThumbColor: _onPrimary,
                activeTrackColor: _primaryViolet,
                onChanged: provider.setOfflineOnlyMode,
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: _borderSubtle),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => provider.setWifiOnlyDownloads(
                    !provider.wifiOnlyDownloads,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        provider.wifiOnlyDownloads
                            ? Icons.wifi_rounded
                            : Icons.cell_tower_rounded,
                        size: 16,
                        color: _electricBlue,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          provider.wifiOnlyDownloads
                              ? 'Wi-Fi Only Downloads'
                              : 'Wi-Fi + Cellular Downloads',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.labelSmall.copyWith(
                            color: _textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                key: const Key('download_quality_link'),
                onTap: () =>
                    Navigator.of(context).pushNamed(RouteNames.audioSettings),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Quality: ${downloadTier.shortTag}',
                        style: AppTextStyles.labelSmall.copyWith(
                          color: _primaryViolet,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 15,
                        color: _primaryViolet,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChips(DownloadProvider provider) {
    final counts = provider.categoryCounts;
    final total = provider.downloads.length;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _CategoryChip(
            label: 'All ($total)',
            selected: provider.selectedCategory == null,
            onTap: () => provider.setSelectedCategory(null),
          ),
          const SizedBox(width: 8),
          ...DownloadCategory.values.map((category) {
            final count = counts[category] ?? 0;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _CategoryChip(
                key: Key('category_chip_${category.apiValue}'),
                label: count > 0
                    ? '${category.pluralLabel} ($count)'
                    : category.pluralLabel,
                selected: provider.selectedCategory == category,
                onTap: () => provider.setSelectedCategory(category),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildActionBar(DownloadProvider provider) {
    final hasPlayable = provider.completedCount > 0;
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            key: const Key('shuffle_vault_button'),
            onPressed: hasPlayable ? () => _shuffleVault(provider) : null,
            style: FilledButton.styleFrom(
              backgroundColor: _primaryViolet,
              foregroundColor: _onPrimary,
              disabledBackgroundColor: _surfaceHigh,
              disabledForegroundColor: _textMuted,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            icon: const Icon(Icons.shuffle_rounded, size: 18),
            label: Text(
              'Shuffle Vault',
              style: AppTextStyles.labelLarge.copyWith(
                color: hasPlayable ? _onPrimary : _textMuted,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        PopupMenuButton<DownloadSortOrder>(
          key: const Key('downloads_sort_button'),
          tooltip: 'Sort downloads',
          color: _surfaceHigh,
          initialValue: provider.sortOrder,
          onSelected: provider.setSortOrder,
          itemBuilder: (context) => DownloadSortOrder.values
              .map(
                (order) => PopupMenuItem<DownloadSortOrder>(
                  value: order,
                  child: Row(
                    children: [
                      Icon(
                        provider.sortOrder == order
                            ? Icons.check_rounded
                            : Icons.sort_rounded,
                        size: 16,
                        color: provider.sortOrder == order
                            ? _primaryViolet
                            : _textMuted,
                      ),
                      const SizedBox(width: 8),
                      Text(order.label),
                    ],
                  ),
                ),
              )
              .toList(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _borderSubtle),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.sort_rounded, size: 16, color: _textSecondary),
                const SizedBox(width: 6),
                Text(
                  provider.sortOrder.label,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyVaultCard(DownloadProvider provider) {
    final hasFilter =
        provider.selectedCategory != null ||
        provider.searchQuery.trim().isNotEmpty;

    if (hasFilter) {
      return AppEmptyState(
        key: const Key('downloads_empty_state'),
        framed: true,
        compact: true,
        icon: Icons.filter_list_off_rounded,
        title: 'No Matching Offline Files',
        subtitle: 'Try clearing your active category or search filter.',
        secondaryLabel: 'Reset Filters',
        secondaryIcon: Icons.refresh_rounded,
        onSecondaryAction: () {
          _searchController.clear();
          provider.setSearchQuery('');
          provider.setSelectedCategory(null);
        },
      );
    }

    final budgetLabel = provider.cacheLimitMb >= 1024
        ? '${(provider.cacheLimitMb / 1024).toStringAsFixed(1)} GB'
        : '${provider.cacheLimitMb} MB';

    return AppEmptyState(
      key: const Key('downloads_empty_state'),
      framed: true,
      icon: Icons.cloud_off_rounded,
      statusLabel: 'Offline Vault Ready',
      statusDetail: '0 Cached Files • $budgetLabel Budget',
      title: 'Your Offline Vault Is Empty',
      subtitle:
          'Download licensed tracks or AI Studio stems to listen anywhere '
          'without a network connection.',
      primaryLabel: 'Explore Discovery Radar',
      primaryIcon: Icons.auto_awesome_rounded,
      primaryButtonKey: const Key('downloads_empty_explore_button'),
      onPrimaryAction: () =>
          Navigator.of(context).pushNamed(RouteNames.discoveryRadar),
      secondaryLabel: 'Browse Library',
      secondaryIcon: Icons.library_music_outlined,
      onSecondaryAction: () =>
          Navigator.of(context).pushNamed(RouteNames.library),
      tipMessage:
          'Configure Wi-Fi-only downloads, offline audio quality, and local '
          'storage budgets in Storage Settings.',
      tipActionLabel: 'Adjust Storage & Download Limits',
      tipActionKey: const Key('downloads_empty_storage_settings_link'),
      onTipAction: () =>
          Navigator.of(context).pushNamed(RouteNames.storageSettings),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.trailing});

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: AppTextStyles.titleMedium.copyWith(
              color: const Color(0xFFE4E1EE),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF292933),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            trailing,
            style: AppTextStyles.labelSmall.copyWith(
              color: const Color(0xFFCBC3D7),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFD0BCFF) : const Color(0xFF1E1E28),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? const Color(0xFFD0BCFF) : const Color(0xFF2C2C3D),
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.labelMedium.copyWith(
            color: selected ? const Color(0xFF3C0091) : const Color(0xFFCBC3D7),
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final accent = isError ? const Color(0xFFFFB4AB) : const Color(0xFF4AE176);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            size: 18,
            color: accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.bodySmall.copyWith(
                color: const Color(0xFFE4E1EE),
              ),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: Icon(Icons.close_rounded, size: 16, color: accent),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _AvailableTrackTile extends StatelessWidget {
  const _AvailableTrackTile({required this.option, required this.onDownload});

  final DownloadableTrackOption option;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final duration = option.durationSeconds > 0
        ? ' • ${DurationUtils.formatTrackDuration(Duration(seconds: option.durationSeconds))}'
        : '';

    return Material(
      color: const Color(0xFF1B1B24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        side: const BorderSide(color: Color(0xFF2A2A3B)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF292933),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                option.isAiSynthesized
                    ? Icons.graphic_eq_rounded
                    : Icons.music_note_rounded,
                color: const Color(0xFFD0BCFF),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.titleSmall.copyWith(
                      color: const Color(0xFFE4E1EE),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${option.artistName}$duration',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: const Color(0xFFCBC3D7),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              key: Key('start_download_${option.trackId}'),
              onPressed: onDownload,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFA078FF).withValues(alpha: 0.2),
                foregroundColor: const Color(0xFFD0BCFF),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              icon: const Icon(Icons.download_rounded, size: 16),
              label: const Text('Download'),
            ),
          ],
        ),
      ),
    );
  }
}
