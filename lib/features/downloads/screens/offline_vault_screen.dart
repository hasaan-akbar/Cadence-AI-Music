import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../audio_settings/models/audio_settings_model.dart';
import '../../audio_settings/providers/audio_settings_provider.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/download_model.dart';
import '../providers/download_provider.dart';
import '../widgets/storage_usage_card.dart';

/// Cadence AI Offline Vault screen (SRS Screen 12, FR-DL-01, FR-DL-02,
/// NFR-REL-03) matching Stitch `cadence_ai_downloads_offline_vault` and
/// `DESIGN.md`.
///
/// Focused on verified locally stored offline audio playback, SHA-256 bit-level
/// integrity verification, app-private vault security confinement, real device
/// storage usage accounting, and confirmation-gated file cleanup.
class OfflineVaultScreen extends StatefulWidget {
  const OfflineVaultScreen({
    super.key,
    this.provider,
    this.playerProvider,
    this.queueProvider,
    this.audioSettingsProvider,
  });

  /// Optional provider overrides for route-level injection or widget testing.
  final DownloadProvider? provider;
  final PlayerProvider? playerProvider;
  final QueueProvider? queueProvider;
  final AudioSettingsProvider? audioSettingsProvider;

  @override
  State<OfflineVaultScreen> createState() => _OfflineVaultScreenState();
}

class _OfflineVaultScreenState extends State<OfflineVaultScreen> {
  static const Color _bgDark = Color(0xFF13121C);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderSubtle = Color(0xFF2E2E3F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _electricBlue = Color(0xFF4B8EFF);
  static const Color _signalGreen = Color(0xFF4AE176);
  static const Color _signalGreenContainer = Color(0xFF00A74B);
  static const Color _onSignalGreen = Color(0xFF003111);
  static const Color _errorRose = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _textMuted = Color(0xFF958EA0);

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

  PlayerProvider? _resolvePlayer(BuildContext context) =>
      widget.playerProvider ?? _maybeWatch<PlayerProvider>(context);

  QueueProvider? _resolveQueue(BuildContext context) =>
      widget.queueProvider ?? _maybeRead<QueueProvider>(context);

  AudioSettingsProvider? _resolveAudioSettings(BuildContext context) =>
      widget.audioSettingsProvider ??
      _maybeWatch<AudioSettingsProvider>(context);

  Future<void> _playOfflineTrack(
    DownloadProvider provider,
    DownloadModel item,
  ) async {
    if (!item.canPlayOffline) {
      _showSnack('File is not verified locally. Re-download to play offline.');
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

  Future<void> _playAllOffline(
    DownloadProvider provider, {
    required bool shuffle,
  }) async {
    final completed = provider.filteredCompletedDownloads
        .where((entry) => entry.canPlayOffline)
        .toList(growable: false);
    final source = completed.isNotEmpty
        ? completed
        : provider.completedDownloads;
    if (source.isEmpty) {
      _showSnack('No verified offline files available to play.');
      return;
    }
    final player = widget.playerProvider ?? _maybeRead<PlayerProvider>(context);
    if (player == null) {
      _showSnack('Audio player is unavailable in this view.');
      return;
    }
    final tracks = source.map((entry) => entry.toOfflineTrackModel()).toList();
    if (shuffle) {
      tracks.shuffle(math.Random());
    }
    await player.playTrack(
      tracks.first,
      queue: tracks,
      queueIndex: 0,
      contextLabel: shuffle ? 'Offline Vault (Shuffled)' : 'Offline Vault',
    );
  }

  void _addToQueue(DownloadModel item) {
    if (!item.canPlayOffline) {
      _showSnack('Only verified local files can be queued offline.');
      return;
    }
    final queue = _resolveQueue(context);
    if (queue == null) {
      _showSnack('Playback queue is unavailable.');
      return;
    }
    queue.addToQueue(item.toOfflineTrackModel());
    _showSnack('Added "${item.title}" to offline playback queue.');
  }

  Future<void> _showFileDetailsDialog(DownloadModel item) async {
    final hash = item.sha256Checksum ?? 'Pending verification';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
            side: const BorderSide(color: _borderSubtle),
          ),
          title: Text(
            'Local Vault File Details',
            style: AppTextStyles.titleLarge.copyWith(color: _textPrimary),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DetailRow(label: 'Title', value: item.title),
              _DetailRow(
                label: 'Artist',
                value: item.artistName.isNotEmpty
                    ? item.artistName
                    : 'Unknown Artist',
              ),
              _DetailRow(
                label: 'Size on Disk',
                value: Formatters.formatBytes(item.sizeBytes),
              ),
              _DetailRow(label: 'Quality Tier', value: item.qualityBadgeLabel),
              _DetailRow(
                label: 'Storage Zone',
                value: 'App-Private Local Vault',
              ),
              _DetailRow(
                label: 'Integrity Status',
                value: item.canPlayOffline
                    ? 'SHA-256 Verified Intact'
                    : 'Verification Required',
              ),
              const SizedBox(height: 8),
              Text(
                'SHA-256 Fingerprint',
                style: AppTextStyles.labelSmall.copyWith(color: _textMuted),
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _surfaceLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _borderSubtle),
                ),
                child: SelectableText(
                  hash,
                  key: Key('vault_file_sha256_${item.trackId}'),
                  style: AppTextStyles.bodySmall.copyWith(
                    color: _primaryViolet,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmRemoveItem(
    DownloadProvider provider,
    DownloadModel item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
            side: const BorderSide(color: _borderSubtle),
          ),
          title: Text(
            'Remove From Offline Vault?',
            style: AppTextStyles.titleLarge.copyWith(color: _textPrimary),
          ),
          content: Text(
            'Delete "${item.title}" (${Formatters.formatBytes(item.sizeBytes)}) '
            'from local device storage? You can re-download it whenever online.',
            style: AppTextStyles.bodyMedium.copyWith(color: _textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('vault_confirm_remove_button'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB91C1C),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Remove'),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
      await provider.removeDownload(item.trackId);
    }
  }

  Future<void> _confirmClearVault(DownloadProvider provider) async {
    if (provider.downloads.isEmpty && provider.orphanFileCount == 0) {
      _showSnack('Offline Vault is already empty.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
            side: const BorderSide(color: _borderSubtle),
          ),
          title: Text(
            'Clear Offline Vault?',
            style: AppTextStyles.titleLarge.copyWith(color: _textPrimary),
          ),
          content: Text(
            'This will permanently delete ${provider.completedCount} verified '
            'offline ${provider.completedCount == 1 ? 'file' : 'files'} '
            '(${Formatters.formatBytes(provider.totalStorageBytes)}) from local device storage.',
            style: AppTextStyles.bodyMedium.copyWith(color: _textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('vault_confirm_clear_all_button'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB91C1C),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Clear Vault'),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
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
                  'Offline Vault Storage & Integrity',
                  style: AppTextStyles.titleLarge.copyWith(color: _textPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  '${Formatters.formatBytes(provider.totalStorageBytes)} verified media • '
                  '${Formatters.formatBytes(provider.tempOrOrphanBytes)} temporary/orphaned cache',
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
                        key: const Key('vault_sheet_verify_integrity'),
                        leading: const Icon(
                          Icons.verified_user_outlined,
                          color: _signalGreen,
                        ),
                        title: Text(
                          'Verify SHA-256 Integrity',
                          style: AppTextStyles.titleSmall.copyWith(
                            color: _textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'Recompute hashes for all local vault files and confirm path safety.',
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
                        key: const Key('vault_sheet_purge_temp'),
                        leading: const Icon(
                          Icons.cleaning_services_outlined,
                          color: _electricBlue,
                        ),
                        title: Text(
                          'Clean Stale Temp Files',
                          style: AppTextStyles.titleSmall.copyWith(
                            color: _textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          provider.orphanFileCount > 0
                              ? 'Reclaim ${Formatters.formatBytes(provider.tempOrOrphanBytes)} across ${provider.orphanFileCount} untracked file(s).'
                              : 'No stale partial or orphaned files detected.',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: _textSecondary,
                          ),
                        ),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          provider.purgeTempAndOrphanedFiles();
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
                          'Configure FLAC, Hi-Res, or High Fidelity offline quality.',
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
                        key: const Key('vault_sheet_clear_all'),
                        leading: const Icon(
                          Icons.delete_sweep_outlined,
                          color: _errorRose,
                        ),
                        title: Text(
                          'Clear Offline Vault',
                          style: AppTextStyles.titleSmall.copyWith(
                            color: _errorRose,
                          ),
                        ),
                        subtitle: Text(
                          'Remove all offline audio files from local device storage.',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: _textSecondary,
                          ),
                        ),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _confirmClearVault(provider);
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
        final offlineItems = provider.filteredCompletedDownloads;
        final corruptedItems = provider.downloads
            .where((item) => item.isFailed && item.localPath.isNotEmpty)
            .toList(growable: false);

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
                    onRefresh: provider.verifyLocalVault,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate([
                              _buildHeroHeader(provider),
                              const SizedBox(height: 16),
                              StorageUsageCard(
                                usedBytes: provider.totalStorageBytes,
                                audioBytes: provider.audioStorageBytes,
                                stemBytes: provider.stemStorageBytes,
                                tempOrOrphanBytes: provider.tempOrOrphanBytes,
                                fileCount: provider.completedCount,
                                qualityLabel: downloadTier.shortTag,
                                isVerifying: provider.isVerifying,
                                onManageTap: () =>
                                    _openStorageManagementSheet(provider),
                              ),
                              const SizedBox(height: 14),
                              _buildOfflineMasterSwitchCard(provider),
                              if (provider.errorMessage != null) ...[
                                const SizedBox(height: 12),
                                _VaultBanner(
                                  message: provider.errorMessage!,
                                  isError: true,
                                  onDismiss: provider.clearMessages,
                                ),
                              ] else if (provider.statusMessage != null) ...[
                                const SizedBox(height: 12),
                                _VaultBanner(
                                  message: provider.statusMessage!,
                                  isError: false,
                                  onDismiss: provider.clearMessages,
                                ),
                              ],
                              if (corruptedItems.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                _IntegrityAlertCard(
                                  corruptedItems: corruptedItems,
                                  offlineOnlyMode: provider.offlineOnlyMode,
                                  onRetry: (item) =>
                                      provider.retryDownload(item.trackId),
                                  onRemove: (item) =>
                                      _confirmRemoveItem(provider, item),
                                ),
                              ],
                              const SizedBox(height: 16),
                              _buildCategoryChips(provider),
                              const SizedBox(height: 14),
                              _buildQuickActionBar(provider),
                              const SizedBox(height: 18),
                              _buildSectionHeader(provider),
                              const SizedBox(height: 10),
                              if (provider.isLoading && !provider.hasLoadedOnce)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 48),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      color: _primaryViolet,
                                    ),
                                  ),
                                )
                              else if (offlineItems.isEmpty)
                                _buildEmptyVaultCard(provider)
                              else
                                ...offlineItems.map(
                                  (item) => Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: _VaultItemCard(
                                      item: item,
                                      isPlaying:
                                          activeTrackId == item.trackId &&
                                          isPlaying,
                                      onPlay: () =>
                                          _playOfflineTrack(provider, item),
                                      onAddToQueue: () => _addToQueue(item),
                                      onInspect: () =>
                                          _showFileDetailsDialog(item),
                                      onVerify: provider.verifyLocalVault,
                                      onRemove: () =>
                                          _confirmRemoveItem(provider, item),
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 16),
                              _buildIntegrityFooter(provider),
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
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      child: Row(
        children: [
          if (canPop)
            IconButton(
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(
                Icons.arrow_back_rounded,
                color: _textPrimary,
                size: 22,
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
                  'LIBRARY',
                  style: AppTextStyles.labelSmall.copyWith(
                    color: _primaryViolet,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                Text(
                  'Offline Vault',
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
            key: const Key('vault_search_toggle'),
            tooltip: _showSearchBar ? 'Close search' : 'Search offline vault',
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
              color: _textSecondary,
            ),
          ),
          PopupMenuButton<String>(
            key: const Key('vault_overflow_menu'),
            tooltip: 'Vault options',
            icon: const Icon(Icons.more_vert_rounded, color: _textSecondary),
            color: _surfaceHigh,
            onSelected: (value) {
              switch (value) {
                case 'verify':
                  provider.verifyLocalVault();
                case 'purge':
                  provider.purgeTempAndOrphanedFiles();
                case 'downloads':
                  Navigator.of(context).pushNamed(RouteNames.downloads);
                case 'quality':
                  Navigator.of(context).pushNamed(RouteNames.audioSettings);
                case 'clear':
                  _confirmClearVault(provider);
              }
            },
            itemBuilder: (context) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'verify',
                child: Row(
                  children: [
                    Icon(Icons.verified_user_outlined, size: 18),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Verify SHA-256 Integrity',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'purge',
                child: Row(
                  children: [
                    Icon(Icons.cleaning_services_outlined, size: 18),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Clean Stale Temp Files',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'downloads',
                child: Row(
                  children: [
                    Icon(Icons.download_for_offline_outlined, size: 18),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Downloads Manager',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'quality',
                child: Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 18),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Download Quality Settings',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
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
                    Flexible(
                      child: Text(
                        'Clear Offline Vault',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _errorRose),
                      ),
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
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
      child: TextField(
        key: const Key('vault_search_input'),
        controller: _searchController,
        onChanged: provider.setSearchQuery,
        style: AppTextStyles.bodyMedium.copyWith(color: _textPrimary),
        decoration: InputDecoration(
          hintText: 'Search local tracks, stems, artists, or albums...',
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
    final hasOfflineReady = provider.completedCount > 0;
    final badgeLabel = provider.offlineOnlyMode
        ? 'OFFLINE ONLY'
        : (hasOfflineReady ? 'LOCAL READY' : 'VAULT EMPTY');
    final badgeColor = provider.offlineOnlyMode
        ? _primaryViolet
        : (hasOfflineReady ? _signalGreen : _textMuted);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Offline Vault',
                style: AppTextStyles.displayLarge.copyWith(
                  color: _textPrimary,
                  fontSize: 28,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'App-Private Lossless & Local Audio Vault',
                style: AppTextStyles.bodySmall.copyWith(color: _textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          key: const Key('vault_ready_badge'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _surfaceHigh,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: badgeColor.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: badgeColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                badgeLabel,
                style: AppTextStyles.labelSmall.copyWith(
                  color: badgeColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOfflineMasterSwitchCard(DownloadProvider provider) {
    final isOfflineOnly = provider.offlineOnlyMode;
    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(
          color: isOfflineOnly
              ? _signalGreen.withValues(alpha: 0.45)
              : _borderSubtle,
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: _surfaceHigh,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isOfflineOnly
                  ? Icons.signal_cellular_connected_no_internet_0_bar_rounded
                  : Icons.offline_pin_outlined,
              color: isOfflineOnly ? _signalGreen : _textSecondary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Offline Only Mode',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.titleSmall.copyWith(
                          color: _textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isOfflineOnly) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _signalGreenContainer,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'SAVED',
                          style: AppTextStyles.labelSmall.copyWith(
                            color: _onSignalGreen,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Stream exclusively verified local files to conserve mobile data and power.',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            key: const Key('vault_offline_only_switch'),
            value: isOfflineOnly,
            activeThumbColor: _onSignalGreen,
            activeTrackColor: _signalGreen,
            onChanged: provider.setOfflineOnlyMode,
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChips(DownloadProvider provider) {
    final completed = provider.completedDownloads;
    final counts = <DownloadCategory, int>{
      for (final category in DownloadCategory.values)
        category: completed.where((item) => item.category == category).length,
    };

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _VaultFilterChip(
            key: const Key('vault_chip_all'),
            icon: Icons.folder_copy_outlined,
            label: 'All (${completed.length})',
            selected: provider.selectedCategory == null,
            onTap: () => provider.setSelectedCategory(null),
          ),
          const SizedBox(width: 8),
          _VaultFilterChip(
            key: const Key('vault_chip_track'),
            icon: Icons.library_music_outlined,
            label: 'Tracks (${counts[DownloadCategory.track]})',
            selected: provider.selectedCategory == DownloadCategory.track,
            onTap: () => provider.setSelectedCategory(DownloadCategory.track),
          ),
          const SizedBox(width: 8),
          _VaultFilterChip(
            key: const Key('vault_chip_playlist'),
            icon: Icons.queue_music_rounded,
            label: 'Playlists (${counts[DownloadCategory.playlist]})',
            selected: provider.selectedCategory == DownloadCategory.playlist,
            onTap: () =>
                provider.setSelectedCategory(DownloadCategory.playlist),
          ),
          const SizedBox(width: 8),
          _VaultFilterChip(
            key: const Key('vault_chip_album'),
            icon: Icons.album_outlined,
            label: 'Albums (${counts[DownloadCategory.album]})',
            selected: provider.selectedCategory == DownloadCategory.album,
            onTap: () => provider.setSelectedCategory(DownloadCategory.album),
          ),
          const SizedBox(width: 8),
          _VaultFilterChip(
            key: const Key('vault_chip_stem'),
            icon: Icons.tune_rounded,
            label: 'Stems (${counts[DownloadCategory.stem]})',
            selected: provider.selectedCategory == DownloadCategory.stem,
            iconColor: _electricBlue,
            onTap: () => provider.setSelectedCategory(DownloadCategory.stem),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionBar(DownloadProvider provider) {
    final hasPlayable = provider.completedCount > 0;
    return Row(
      children: [
        Flexible(
          child: FilledButton.icon(
            key: const Key('vault_shuffle_button'),
            onPressed: hasPlayable
                ? () => _playAllOffline(provider, shuffle: true)
                : null,
            style: FilledButton.styleFrom(
              backgroundColor: _primaryContainer,
              foregroundColor: _onPrimary,
              disabledBackgroundColor: _surfaceHigh,
              disabledForegroundColor: _textMuted,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            icon: const Icon(Icons.shuffle_rounded, size: 18),
            label: Text(
              'Shuffle Vault',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.labelMedium.copyWith(
                color: hasPlayable ? _onPrimary : _textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (hasPlayable) ...[
          IconButton.filledTonal(
            key: const Key('vault_play_all_button'),
            tooltip: 'Play all offline',
            onPressed: () => _playAllOffline(provider, shuffle: false),
            style: IconButton.styleFrom(
              backgroundColor: _surfaceContainer,
              foregroundColor: _primaryViolet,
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 22),
          ),
          const SizedBox(width: 8),
        ],
        PopupMenuButton<DownloadSortOrder>(
          key: const Key('vault_sort_button'),
          tooltip: 'Sort offline content',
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderSubtle),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  provider.sortOrder.label,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: _textSecondary,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.arrow_downward_rounded,
                  size: 15,
                  color: _textSecondary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(DownloadProvider provider) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'OFFLINE CONTENT',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.labelSmall.copyWith(
              color: _primaryViolet,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            'Sorted by ${provider.sortOrder.label}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: AppTextStyles.bodySmall.copyWith(color: _textMuted),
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
        key: const Key('vault_empty_state'),
        framed: true,
        compact: true,
        icon: Icons.filter_list_off_rounded,
        title: 'No Matching Offline Content',
        subtitle: 'Reset your category chip or search filter to view all verified local files.',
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
      key: const Key('vault_empty_state'),
      framed: true,
      icon: Icons.cloud_off_rounded,
      statusLabel: 'Offline Vault',
      statusDetail: '0 Verified Files • $budgetLabel Budget',
      title: 'Offline Vault is Empty',
      subtitle:
          'Download licensed tracks or AI stems to play music without an '
          'internet connection.',
      primaryLabel: 'Manage Downloads',
      primaryIcon: Icons.download_rounded,
      primaryButtonKey: const Key('vault_open_downloads_button'),
      onPrimaryAction: () =>
          Navigator.of(context).pushNamed(RouteNames.downloads),
      secondaryLabel: 'Browse Library',
      secondaryIcon: Icons.library_music_outlined,
      onSecondaryAction: () =>
          Navigator.of(context).pushNamed(RouteNames.library),
      tipMessage:
          'Adjust offline audio quality, Wi-Fi-only rules, and storage limits '
          'in Storage Settings.',
      tipActionLabel: 'Adjust Storage & Download Limits',
      tipActionKey: const Key('vault_empty_storage_settings_link'),
      onTipAction: () =>
          Navigator.of(context).pushNamed(RouteNames.storageSettings),
    );
  }

  Widget _buildIntegrityFooter(DownloadProvider provider) {
    final verifiedCount = provider.completedCount;
    final corruptedCount = provider.corruptedCount;

    final IconData icon;
    final Color color;
    final String label;

    if (corruptedCount > 0) {
      icon = Icons.gpp_maybe_outlined;
      color = _errorRose;
      label = '$corruptedCount INTEGRITY ISSUE(S) • TAP TO RE-VERIFY';
    } else if (verifiedCount > 0) {
      icon = Icons.verified_rounded;
      color = _signalGreen;
      label =
          'SHA-256 VERIFIED • $verifiedCount LOCAL ${verifiedCount == 1 ? 'FILE' : 'FILES'} INTACT';
    } else {
      icon = Icons.lock_outline_rounded;
      color = _textMuted;
      label = 'APP-PRIVATE LOCAL VAULT • NO FILES STORED';
    }

    return Center(
      child: InkWell(
        key: const Key('vault_integrity_footer'),
        onTap: provider.isVerifying ? null : provider.verifyLocalVault,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  provider.isVerifying ? 'VERIFYING SHA-256 HASHES...' : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: _textSecondary.withValues(alpha: 0.8),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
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

class _VaultFilterChip extends StatelessWidget {
  const _VaultFilterChip({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? const Color(0xFF3C0091) : const Color(0xFFE4E1EE);
    final resolvedIconColor = selected
        ? const Color(0xFF3C0091)
        : (iconColor ?? const Color(0xFFCBC3D7));

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFD0BCFF) : const Color(0xFF1F1F28),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? const Color(0xFFD0BCFF) : const Color(0xFF2E2E3F),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: resolvedIconColor),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTextStyles.labelMedium.copyWith(
                color: fg,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VaultItemCard extends StatelessWidget {
  const _VaultItemCard({
    required this.item,
    required this.isPlaying,
    required this.onPlay,
    required this.onAddToQueue,
    required this.onInspect,
    required this.onVerify,
    required this.onRemove,
  });

  final DownloadModel item;
  final bool isPlaying;
  final VoidCallback onPlay;
  final VoidCallback onAddToQueue;
  final VoidCallback onInspect;
  final VoidCallback onVerify;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isStem = item.category == DownloadCategory.stem;
    final hasArt =
        item.artworkUrl != null && item.artworkUrl!.trim().startsWith('http');
    final subtitleParts = <String>[
      if (item.artistName.trim().isNotEmpty) item.artistName.trim(),
      Formatters.formatBytes(item.sizeBytes),
      if (item.durationSeconds > 0)
        DurationUtils.formatTrackDuration(
          Duration(seconds: item.durationSeconds),
        ),
    ];

    return Material(
      color: isPlaying
          ? const Color(0xFFA078FF).withValues(alpha: 0.14)
          : const Color(0xFF1F1F28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        side: BorderSide(
          color: isPlaying
              ? const Color(0xFFD0BCFF).withValues(alpha: 0.55)
              : const Color(0xFF2E2E3F),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('vault_item_${item.trackId}'),
        onTap: onPlay,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isStem
                        ? const [Color(0xFF1A3A72), Color(0xFF0566D9)]
                        : const [Color(0xFF341C68), Color(0xFF6D28D9)],
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasArt)
                      Image.network(
                        item.artworkUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _fallbackArt(isStem),
                      )
                    else
                      _fallbackArt(isStem),
                    if (isPlaying)
                      Container(
                        color: Colors.black.withValues(alpha: 0.45),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.equalizer_rounded,
                          color: Color(0xFFD0BCFF),
                          size: 22,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.titleSmall.copyWith(
                              color: isPlaying
                                  ? const Color(0xFFD0BCFF)
                                  : const Color(0xFFE4E1EE),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isStem
                                ? const Color(0xFF0566D9)
                                      .withValues(alpha: 0.25)
                                : const Color(0xFF34343E),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            isStem ? 'AI STEM' : item.qualityBadgeLabel,
                            style: AppTextStyles.labelSmall.copyWith(
                              color: isStem
                                  ? const Color(0xFFADC6FF)
                                  : const Color(0xFFD0BCFF),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitleParts.join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: const Color(0xFFCBC3D7),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Tooltip(
                message: 'Verified on device',
                child: Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF4AE176),
                  size: 19,
                ),
              ),
              PopupMenuButton<String>(
                key: Key('vault_item_menu_${item.trackId}'),
                tooltip: 'Item options',
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: Color(0xFFCBC3D7),
                  size: 20,
                ),
                color: const Color(0xFF292933),
                onSelected: (value) {
                  switch (value) {
                    case 'play':
                      onPlay();
                    case 'queue':
                      onAddToQueue();
                    case 'inspect':
                      onInspect();
                    case 'verify':
                      onVerify();
                    case 'remove':
                      onRemove();
                  }
                },
                itemBuilder: (context) => const <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(
                    value: 'play',
                    child: Row(
                      children: [
                        Icon(Icons.play_arrow_rounded, size: 18),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Play Offline',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'queue',
                    child: Row(
                      children: [
                        Icon(Icons.queue_music_rounded, size: 18),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Add to Queue',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'inspect',
                    child: Row(
                      children: [
                        Icon(Icons.fingerprint_rounded, size: 18),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'File & SHA-256 Details',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'verify',
                    child: Row(
                      children: [
                        Icon(Icons.verified_outlined, size: 18),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Re-verify Local File',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'remove',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: Color(0xFFFFB4AB),
                        ),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Remove from Device',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Color(0xFFFFB4AB)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fallbackArt(bool isStem) {
    return Center(
      child: Icon(
        isStem ? Icons.graphic_eq_rounded : Icons.music_note_rounded,
        color: Colors.white.withValues(alpha: 0.9),
        size: 22,
      ),
    );
  }
}

class _IntegrityAlertCard extends StatelessWidget {
  const _IntegrityAlertCard({
    required this.corruptedItems,
    required this.offlineOnlyMode,
    required this.onRetry,
    required this.onRemove,
  });

  final List<DownloadModel> corruptedItems;
  final bool offlineOnlyMode;
  final ValueChanged<DownloadModel> onRetry;
  final ValueChanged<DownloadModel> onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('vault_integrity_alert_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF93000A).withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: const Color(0xFFFFB4AB).withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.gpp_maybe_rounded,
                color: Color(0xFFFFB4AB),
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${corruptedItems.length} Local File Integrity ${corruptedItems.length == 1 ? 'Issue' : 'Issues'}',
                  style: AppTextStyles.titleSmall.copyWith(
                    color: const Color(0xFFFFDAD6),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...corruptedItems.map(
            (item) => Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: const Color(0xFFE4E1EE),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (item.errorMessage != null)
                          Text(
                            item.errorMessage!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.labelSmall.copyWith(
                              color: const Color(0xFFFFB4AB),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!offlineOnlyMode)
                    IconButton(
                      tooltip: 'Re-download',
                      onPressed: () => onRetry(item),
                      icon: const Icon(
                        Icons.refresh_rounded,
                        color: Color(0xFFD0BCFF),
                        size: 20,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Remove entry',
                    onPressed: () => onRemove(item),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Color(0xFFFFB4AB),
                      size: 20,
                    ),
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

class _VaultBanner extends StatelessWidget {
  const _VaultBanner({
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

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: AppTextStyles.labelSmall.copyWith(
                color: const Color(0xFF958EA0),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTextStyles.bodySmall.copyWith(
                color: const Color(0xFFE4E1EE),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
