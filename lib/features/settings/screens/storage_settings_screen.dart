import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../audio_settings/models/audio_settings_model.dart';
import '../../audio_settings/providers/audio_settings_provider.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../downloads/providers/download_provider.dart';
import '../../downloads/services/download_service.dart';
import '../../music_player/widgets/mini_player.dart';

/// Cadence AI Offline & Storage Settings screen (SRS FR-SET-01, FR-DL-01,
/// FR-DL-02, BR-017, NFR-REL-03) matching Stitch
/// `cadence_ai_offline_storage_settings` and `DESIGN.md`.
///
/// Displays strictly real local device storage metrics from [DownloadProvider]
/// and [DownloadService] (zero fabricated OS/NVMe totals), syncs offline
/// download audio quality via [AudioSettingsProvider] (`/api/v1/users/me/preferences`),
/// and guards all destructive purge/clear actions with explicit confirmation.
class StorageSettingsScreen extends StatefulWidget {
  const StorageSettingsScreen({
    super.key,
    this.downloadProvider,
    this.audioSettingsProvider,
  });

  /// Optional provider overrides for route-level injection or widget testing.
  final DownloadProvider? downloadProvider;
  final AudioSettingsProvider? audioSettingsProvider;

  @override
  State<StorageSettingsScreen> createState() => _StorageSettingsScreenState();
}

class _StorageSettingsScreenState extends State<StorageSettingsScreen> {
  static const Color _bgDark = Color(0xFF13121C);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _borderSubtle = Color(0xFF2E2E3F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _primaryFixed = Color(0xFFE9DDFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _onPrimaryFixed = Color(0xFF23005C);
  static const Color _electricBlue = Color(0xFFADC6FF);
  static const Color _signalGreen = Color(0xFF4AE176);
  static const Color _warningAmber = Color(0xFFF59E0B);
  static const Color _errorContainer = Color(0xFF93000A);
  static const Color _errorRose = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _textMuted = Color(0xFF958EA0);

  DownloadProvider? _ownedDownloads;
  DownloadProvider? _activeDownloads;
  AudioSettingsProvider? _ownedAudioSettings;
  AudioSettingsProvider? _activeAudioSettings;
  double? _pendingLimitSliderMb;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = _maybeRead<AuthProvider>(context);

    if (_activeAudioSettings == null) {
      final inheritedAudio = _maybeRead<AudioSettingsProvider>(context);
      if (widget.audioSettingsProvider != null) {
        _activeAudioSettings = widget.audioSettingsProvider;
      } else if (inheritedAudio != null) {
        _activeAudioSettings = inheritedAudio;
      } else {
        _ownedAudioSettings = AudioSettingsProvider(
          readAccessToken: auth?.getAccessToken,
        );
        _activeAudioSettings = _ownedAudioSettings;
      }
      final audio = _activeAudioSettings!;
      if (!audio.hasLoaded && !audio.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) audio.load();
        });
      }
    }

    if (_activeDownloads == null) {
      final inheritedDownloads = _maybeRead<DownloadProvider>(context);
      if (widget.downloadProvider != null) {
        _activeDownloads = widget.downloadProvider;
      } else if (inheritedDownloads != null) {
        _activeDownloads = inheritedDownloads;
      } else {
        _ownedDownloads = DownloadProvider(
          readAccessToken: auth?.getAccessToken,
          readDefaultQuality: () =>
              _activeAudioSettings?.settings.downloadQuality ?? 'lossless',
        );
        _activeDownloads = _ownedDownloads;
      }
      final downloads = _activeDownloads!;
      if (!downloads.hasLoadedOnce && !downloads.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) downloads.loadDownloads();
        });
      }
    }
  }

  @override
  void dispose() {
    _ownedDownloads?.dispose();
    _ownedAudioSettings?.dispose();
    super.dispose();
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<bool> _showConfirmationDialog({
    required String title,
    required String content,
    required String confirmLabel,
    required Key confirmButtonKey,
    bool isDestructive = true,
    List<AppDialogImpactItem> impactItems = const <AppDialogImpactItem>[],
  }) {
    return AppDialog.showConfirmation(
      context,
      title: title,
      message: content,
      confirmLabel: confirmLabel,
      confirmButtonKey: confirmButtonKey,
      isDestructive: isDestructive,
      impactItems: impactItems,
    );
  }

  Future<void> _confirmResetDefaults(
    DownloadProvider downloads,
    AudioSettingsProvider audio,
  ) async {
    final confirmed = await _showConfirmationDialog(
      title: 'Reset Storage Settings?',
      content:
          'Reset download audio quality to Lossless CD Master, enable Wi-Fi-only downloads, '
          'disable Offline-Only Mode, and restore the 2.0 GB storage budget? '
          'Your downloaded files will not be deleted.',
      confirmLabel: 'Reset Defaults',
      confirmButtonKey: const Key('storage_confirm_reset_button'),
      isDestructive: false,
    );
    if (!confirmed || !mounted) return;
    await downloads.resetStoragePreferences();
    await audio.setDownloadQuality(AudioQualityTier.lossless);
    if (mounted) {
      setState(() => _pendingLimitSliderMb = null);
      _showSnack('Offline & storage settings restored to defaults.');
    }
  }

  Future<void> _confirmClearStems(DownloadProvider downloads) async {
    if (downloads.verifiedStemCount == 0 &&
        !downloads.downloads.any((d) => d.category.apiValue == 'stem')) {
      _showSnack('No downloaded AI stems to clear.');
      return;
    }
    final stemCount = downloads.verifiedStemCount;
    final stemBytesLabel = Formatters.formatBytes(downloads.stemStorageBytes);
    final confirmed = await _showConfirmationDialog(
      title: 'Clear Downloaded AI Stems?',
      content:
          'Permanently delete $stemCount AI multitrack '
          '${stemCount == 1 ? 'stem' : 'stems'} '
          '($stemBytesLabel) from local device storage? '
          'Your downloaded music tracks will remain intact.',
      confirmLabel: 'Clear Stems',
      confirmButtonKey: const Key('storage_confirm_clear_stems_button'),
      impactItems: <AppDialogImpactItem>[
        AppDialogImpactItem(
          icon: Icons.delete_sweep_rounded,
          title:
              '$stemCount Downloaded AI ${stemCount == 1 ? 'Stem' : 'Stems'}',
          subtitle: 'Removed permanently from local app storage',
          metric: '-$stemBytesLabel',
          tone: AppDialogImpactTone.destructive,
        ),
        AppDialogImpactItem(
          icon: Icons.verified_user_rounded,
          title: 'Downloaded Music Tracks Safe',
          subtitle:
              '${downloads.verifiedAudioCount} verified audio '
              '${downloads.verifiedAudioCount == 1 ? 'track' : 'tracks'} will remain intact',
          metric: 'Intact',
          tone: AppDialogImpactTone.safe,
        ),
      ],
    );
    if (!confirmed || !mounted) return;
    await downloads.clearStemsOnly();
  }

  Future<void> _confirmPurgeCache(DownloadProvider downloads) async {
    final cacheLabel = Formatters.formatBytes(downloads.totalCacheBytes);
    final confirmed = await _showConfirmationDialog(
      title: 'Purge Temporary & App Cache?',
      content:
          'Clear $cacheLabel of temporary/orphaned '
          'transfer files and in-memory artwork cache? Verified offline downloads will not be affected.',
      confirmLabel: 'Purge Cache',
      confirmButtonKey: const Key('storage_confirm_purge_cache_button'),
      impactItems: <AppDialogImpactItem>[
        AppDialogImpactItem(
          icon: Icons.cleaning_services_rounded,
          title: 'Temporary & Artwork Cache',
          subtitle: 'Orphaned transfer files and in-memory artwork',
          metric: '-$cacheLabel',
          tone: AppDialogImpactTone.destructive,
        ),
        const AppDialogImpactItem(
          icon: Icons.verified_user_rounded,
          title: 'Verified Offline Vault Safe',
          subtitle: 'Downloaded tracks and stems stay on device',
          metric: 'Intact',
          tone: AppDialogImpactTone.safe,
        ),
      ],
    );
    if (!confirmed || !mounted) return;
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    final reclaimed = await downloads.purgeTempAndOrphanedFiles();
    if (mounted) {
      _showSnack(
        reclaimed > 0
            ? 'Purged ${Formatters.formatBytes(reclaimed)} of temporary cache.'
            : 'Temporary and image caches cleared.',
      );
    }
  }

  Future<void> _confirmClearAllDownloads(DownloadProvider downloads) async {
    if (downloads.downloads.isEmpty && downloads.totalVaultDiskBytes == 0) {
      _showSnack('No downloaded content stored on this device.');
      return;
    }
    final fileCount = downloads.completedCount;
    final bytesLabel = Formatters.formatBytes(downloads.totalVaultDiskBytes);
    final confirmed = await _showConfirmationDialog(
      title: 'Clear All Downloaded Content?',
      content:
          'This will permanently delete all $fileCount verified offline '
          '${fileCount == 1 ? 'file' : 'files'} '
          '($bytesLabel) from local device storage. '
          'You will need an internet connection to re-download them.',
      confirmLabel: 'Clear All',
      confirmButtonKey: const Key('storage_confirm_clear_all_button'),
      impactItems: <AppDialogImpactItem>[
        AppDialogImpactItem(
          icon: Icons.delete_forever_rounded,
          title:
              '$fileCount Verified Offline ${fileCount == 1 ? 'File' : 'Files'}',
          subtitle: 'Tracks and stems deleted from this device',
          metric: '-$bytesLabel',
          tone: AppDialogImpactTone.destructive,
        ),
        const AppDialogImpactItem(
          icon: Icons.cloud_done_outlined,
          title: 'Account Library Safe',
          subtitle: 'Playlists and liked tracks remain synced in MongoDB',
          metric: 'Synced',
          tone: AppDialogImpactTone.safe,
        ),
      ],
    );
    if (!confirmed || !mounted) return;
    await downloads.clearAllDownloads();
  }

  Future<void> _resyncVault(DownloadProvider downloads) async {
    await downloads.loadDownloads();
    await downloads.verifyLocalVault();
  }

  String _formatLimitLabel(int mb) {
    if (mb >= 1024) {
      final gb = mb / 1024.0;
      return '${gb.toStringAsFixed(gb == gb.roundToDouble() ? 0 : 1)} GB';
    }
    return '$mb MB';
  }

  @override
  Widget build(BuildContext context) {
    final downloads = _activeDownloads!;
    final audio = _activeAudioSettings!;

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[downloads, audio]),
      builder: (context, _) {
        final selectedTier = AudioQualityTier.fromRaw(
          audio.settings.downloadQuality,
          fallback: AudioQualityTier.lossless,
        );
        final sliderLimitMb =
            (_pendingLimitSliderMb?.round() ?? downloads.cacheLimitMb).clamp(
              LocalVaultManifest.minCacheLimitMb,
              LocalVaultManifest.maxCacheLimitMb,
            );

        return Scaffold(
          backgroundColor: _bgDark,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildTopBar(downloads, audio),
                Expanded(
                  child: RefreshIndicator(
                    color: _primaryViolet,
                    backgroundColor: _surfaceContainer,
                    onRefresh: () => _resyncVault(downloads),
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate([
                              _buildIntegrityStatusCard(downloads),
                              if (downloads.errorMessage != null) ...[
                                const SizedBox(height: 12),
                                _StatusBanner(
                                  message: downloads.errorMessage!,
                                  isError: true,
                                  onDismiss: downloads.clearMessages,
                                ),
                              ] else if (audio.errorMessage != null) ...[
                                const SizedBox(height: 12),
                                _StatusBanner(
                                  message: audio.errorMessage!,
                                  isError: true,
                                  onDismiss: audio.retrySync,
                                ),
                              ] else if (downloads.statusMessage != null) ...[
                                const SizedBox(height: 12),
                                _StatusBanner(
                                  message: downloads.statusMessage!,
                                  isError: false,
                                  onDismiss: downloads.clearMessages,
                                ),
                              ],
                              const SizedBox(height: 16),
                              _buildStorageEngineCard(downloads),
                              const SizedBox(height: 22),
                              _buildDownloadFormatSection(audio, selectedTier),
                              const SizedBox(height: 22),
                              _buildDownloadControlsCard(
                                downloads,
                                sliderLimitMb,
                              ),
                              const SizedBox(height: 22),
                              _buildStorageTargetSection(downloads),
                              const SizedBox(height: 22),
                              _buildDataBreakdownCard(downloads),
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

  Widget _buildTopBar(DownloadProvider downloads, AudioSettingsProvider audio) {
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
                Icons.storage_rounded,
                color: _primaryViolet,
                size: 22,
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SETTINGS & ENGINE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: _primaryViolet,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
                Text(
                  'Offline & Storage Settings',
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
            key: const Key('storage_reset_defaults_button'),
            tooltip: 'Reset to defaults',
            onPressed: () => _confirmResetDefaults(downloads, audio),
            icon: const Icon(
              Icons.restart_alt_rounded,
              color: _textSecondary,
              size: 22,
            ),
          ),
          PopupMenuButton<String>(
            key: const Key('storage_overflow_menu'),
            tooltip: 'More options',
            icon: const Icon(Icons.more_vert_rounded, color: _textSecondary),
            color: _surfaceHigh,
            onSelected: (value) {
              switch (value) {
                case 'verify':
                  downloads.verifyLocalVault();
                case 'vault':
                  Navigator.of(context).pushNamed(RouteNames.offlineVault);
                case 'downloads':
                  Navigator.of(context).pushNamed(RouteNames.downloads);
                case 'audio':
                  Navigator.of(context).pushNamed(RouteNames.audioSettings);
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
                value: 'vault',
                child: Row(
                  children: [
                    Icon(Icons.offline_pin_outlined, size: 18),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Open Offline Vault',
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
                value: 'audio',
                child: Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 18),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Audio Engine Settings',
                        overflow: TextOverflow.ellipsis,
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

  Widget _buildIntegrityStatusCard(DownloadProvider downloads) {
    final completed = downloads.completedCount;
    final corrupted = downloads.corruptedCount;

    final Color dotColor;
    final IconData icon;
    final String text;
    if (downloads.isVerifying) {
      dotColor = _primaryViolet;
      icon = Icons.sync_rounded;
      text = 'Verifying local vault SHA-256 checksums...';
    } else if (corrupted > 0) {
      dotColor = _errorRose;
      icon = Icons.gpp_maybe_rounded;
      text =
          '$corrupted Offline ${corrupted == 1 ? 'File Needs' : 'Files Need'} Re-Verification';
    } else if (completed > 0) {
      dotColor = _signalGreen;
      icon = Icons.verified_rounded;
      text =
          'All $completed Offline ${completed == 1 ? 'File' : 'Files'} Verified (SHA-256)';
    } else {
      dotColor = _textMuted;
      icon = Icons.lock_outline_rounded;
      text = 'No Offline Files Stored Yet • App-Private Vault Ready';
    }

    return Material(
      color: _surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        side: const BorderSide(color: _borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('storage_integrity_banner'),
        onTap: downloads.isVerifying ? null : downloads.verifyLocalVault,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: _textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(icon, size: 18, color: dotColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStorageEngineCard(DownloadProvider downloads) {
    final totalUsedBytes = downloads.totalVaultDiskBytes;
    final audioBytes = downloads.audioStorageBytes;
    final stemBytes = downloads.stemStorageBytes;
    final cacheAndMetaBytes =
        downloads.totalCacheBytes + downloads.manifestBytes;
    final limitBytes = downloads.cacheLimitBytes;
    final isOverLimit = totalUsedBytes > limitBytes && limitBytes > 0;
    final remainingBytes = (limitBytes - totalUsedBytes).clamp(0, limitBytes);
    final denominator = mathMax(limitBytes, totalUsedBytes);

    final audioFraction = denominator > 0
        ? (audioBytes / denominator).clamp(0.0, 1.0)
        : 0.0;
    final stemFraction = denominator > 0
        ? (stemBytes / denominator).clamp(0.0, 1.0 - audioFraction)
        : 0.0;
    final cacheFraction = denominator > 0
        ? (cacheAndMetaBytes / denominator).clamp(
            0.0,
            1.0 - audioFraction - stemFraction,
          )
        : 0.0;

    return Container(
      key: const Key('storage_engine_card'),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Storage Engine',
                      style: AppTextStyles.headlineSmall.copyWith(
                        fontFamily: AppFonts.display,
                        color: _textPrimary,
                        fontSize: 22,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Local Budget: ${_formatLimitLabel(downloads.cacheLimitMb)} App-Private Vault',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Formatters.formatBytes(totalUsedBytes),
                    key: const Key('storage_engine_total_bytes'),
                    style: AppTextStyles.headlineSmall.copyWith(
                      color: _primaryViolet,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'CADENCE ASSETS',
                    style: AppTextStyles.labelSmall.copyWith(
                      color: _textMuted,
                      fontSize: 10,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 14,
              padding: const EdgeInsets.all(2),
              color: _surfaceLowest,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final audioW = width * audioFraction;
                  final stemW = width * stemFraction;
                  final cacheW = width * cacheFraction;
                  return Row(
                    children: [
                      if (audioW > 0)
                        Container(
                          width: audioW,
                          decoration: const BoxDecoration(
                            color: _primaryViolet,
                            borderRadius: BorderRadius.horizontal(
                              left: Radius.circular(999),
                            ),
                          ),
                        ),
                      if (stemW > 0)
                        Container(width: stemW, color: _electricBlue),
                      if (cacheW > 0)
                        Container(width: cacheW, color: _primaryContainer),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${Formatters.formatBytes(totalUsedBytes)} Used',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: _textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  isOverLimit
                      ? 'Over Configured Limit'
                      : '${Formatters.formatBytes(remainingBytes)} Remaining',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: isOverLimit ? _warningAmber : _signalGreen,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _TelemetryTile(
                  color: _primaryViolet,
                  title: 'Audio Files',
                  subtitle:
                      '${Formatters.formatBytes(audioBytes)} • ${downloads.verifiedAudioCount} ${downloads.verifiedAudioCount == 1 ? 'track' : 'tracks'}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TelemetryTile(
                  color: _electricBlue,
                  title: 'AI Stems',
                  subtitle:
                      '${Formatters.formatBytes(stemBytes)} • ${downloads.verifiedStemCount} ${downloads.verifiedStemCount == 1 ? 'stem' : 'stems'}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _TelemetryTile(
                  color: _primaryContainer,
                  title: 'Temp & Cache',
                  subtitle:
                      '${Formatters.formatBytes(downloads.totalCacheBytes)} local cache',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TelemetryTile(
                  color: _surfaceVariant,
                  title: 'Vault Index',
                  subtitle:
                      '${Formatters.formatBytes(downloads.manifestBytes)} metadata',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadFormatSection(
    AudioSettingsProvider audio,
    AudioQualityTier selectedTier,
  ) {
    final syncBadgeText = audio.isSaving
        ? 'Saving...'
        : (audio.isSyncedWithAccount ? 'Account Synced' : 'Device Default');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Offline Download Format',
                style: AppTextStyles.headlineSmall.copyWith(
                  fontFamily: AppFonts.display,
                  color: _textPrimary,
                  fontSize: 20,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: _surfaceContainer,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _borderSubtle),
              ),
              child: Text(
                syncBadgeText,
                style: AppTextStyles.labelSmall.copyWith(
                  color: audio.isSyncedWithAccount
                      ? _signalGreen
                      : _textSecondary,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Lossless and Hi-Res FLAC formats require more local storage and bandwidth.',
          style: AppTextStyles.bodySmall.copyWith(color: _textSecondary),
        ),
        const SizedBox(height: 12),
        _FormatRadioCard(
          key: const Key('download_format_standard'),
          title: 'Standard AAC (160 kbps)',
          subtitle: '~1.2 MB/min • Efficient local footprint',
          badge: 'ECON',
          selected: selectedTier == AudioQualityTier.standard,
          onTap: () => audio.setDownloadQuality(AudioQualityTier.standard),
        ),
        const SizedBox(height: 8),
        _FormatRadioCard(
          key: const Key('download_format_high'),
          title: 'High Quality (320 kbps)',
          subtitle: '~2.4 MB/min • Balanced fidelity & size',
          badge: 'BALANCED',
          selected: selectedTier == AudioQualityTier.high,
          onTap: () => audio.setDownloadQuality(AudioQualityTier.high),
        ),
        const SizedBox(height: 8),
        _FormatRadioCard(
          key: const Key('download_format_lossless'),
          title: 'Lossless CD Quality',
          subtitle: '16-bit / 44.1 kHz FLAC • Uncompressed bitstream',
          badge: 'LOSSLESS',
          badgeColor: _electricBlue,
          selected: selectedTier == AudioQualityTier.lossless,
          onTap: () => audio.setDownloadQuality(AudioQualityTier.lossless),
        ),
        const SizedBox(height: 8),
        _FormatRadioCard(
          key: const Key('download_format_hires'),
          title: 'Hi-Res Studio Master',
          subtitle: '24-bit / 96–192 kHz FLAC • Highest storage usage',
          badge: 'AUDIOPHILE',
          highlightAudiophile: true,
          selected: selectedTier == AudioQualityTier.hires,
          onTap: () => audio.setDownloadQuality(AudioQualityTier.hires),
        ),
      ],
    );
  }

  Widget _buildDownloadControlsCard(
    DownloadProvider downloads,
    int sliderLimitMb,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Download & Storage Policy',
            style: AppTextStyles.headlineSmall.copyWith(
              fontFamily: AppFonts.display,
              color: _textPrimary,
              fontSize: 20,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Control network usage, offline playback mode, and local vault allocation.',
            style: AppTextStyles.bodySmall.copyWith(color: _textSecondary),
          ),
          const SizedBox(height: 12),
          _PolicySwitchRow(
            switchKey: const Key('storage_wifi_only_switch'),
            title: 'Download Over Wi-Fi Only',
            subtitle: 'Prevents high-res audio from consuming cellular data',
            value: downloads.wifiOnlyDownloads,
            onChanged: downloads.setWifiOnlyDownloads,
          ),
          const Divider(height: 20, color: _borderSubtle),
          _PolicySwitchRow(
            switchKey: const Key('storage_offline_only_switch'),
            title: 'Offline-Only Mode',
            subtitle: 'Restrict playback and sync exclusively to verified local files',
            value: downloads.offlineOnlyMode,
            onChanged: downloads.setOfflineOnlyMode,
          ),
          const Divider(height: 20, color: _borderSubtle),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Offline Storage Limit',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: _textPrimary,
                  ),
                ),
              ),
              Text(
                _formatLimitLabel(sliderLimitMb),
                key: const Key('storage_limit_value_label'),
                style: AppTextStyles.labelMedium.copyWith(
                  color: _primaryViolet,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: _primaryViolet,
              inactiveTrackColor: _surfaceVariant,
              thumbColor: _primaryViolet,
              overlayColor: _primaryViolet.withValues(alpha: 0.18),
            ),
            child: Slider(
              key: const Key('storage_limit_slider'),
              min: LocalVaultManifest.minCacheLimitMb.toDouble(),
              max: LocalVaultManifest.maxCacheLimitMb.toDouble(),
              divisions: 79,
              value: sliderLimitMb.toDouble(),
              onChanged: (value) {
                setState(() => _pendingLimitSliderMb = value);
              },
              onChangeEnd: (value) async {
                final nextMb = value.round();
                setState(() => _pendingLimitSliderMb = null);
                await downloads.setCacheLimitMb(nextMb);
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '256 MB',
                style: AppTextStyles.labelSmall.copyWith(color: _textMuted),
              ),
              Text(
                '10 GB',
                style: AppTextStyles.labelSmall.copyWith(color: _textMuted),
              ),
              Text(
                '20 GB',
                style: AppTextStyles.labelSmall.copyWith(color: _textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStorageTargetSection(DownloadProvider downloads) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Storage Target',
          style: AppTextStyles.headlineSmall.copyWith(
            fontFamily: AppFonts.display,
            color: _textPrimary,
            fontSize: 20,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            border: Border.all(color: _primaryViolet.withValues(alpha: 0.45)),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _surfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.phone_android_rounded,
                  color: _primaryViolet,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Internal App-Private Storage',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleSmall.copyWith(
                        color: _textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${Formatters.formatBytes(downloads.totalVaultDiskBytes)} stored • Sandboxed Vault',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: _primaryViolet,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: _onPrimary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Opacity(
          opacity: 0.62,
          child: Container(
            decoration: BoxDecoration(
              color: _surfaceLow,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
              border: Border.all(color: _borderSubtle),
            ),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _surfaceContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.sd_card_outlined,
                    color: _textMuted,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'External Removable Storage',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.titleSmall.copyWith(
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'External Card Slot (Not Mounted)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: _textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Unavailable',
                  style: AppTextStyles.labelSmall.copyWith(color: _textMuted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDataBreakdownCard(DownloadProvider downloads) {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Data Breakdown & Purge',
            style: AppTextStyles.headlineSmall.copyWith(
              fontFamily: AppFonts.display,
              color: _textPrimary,
              fontSize: 20,
            ),
          ),
          const SizedBox(height: 14),
          _BreakdownActionRow(
            title: 'Master Audio Tracks',
            subtitle:
                '${downloads.verifiedAudioCount} ${downloads.verifiedAudioCount == 1 ? 'File' : 'Files'} • ${Formatters.formatBytes(downloads.audioStorageBytes)}',
            actionLabel: 'Manage',
            actionKey: const Key('storage_manage_vault_button'),
            trailingIcon: Icons.chevron_right_rounded,
            accentColor: _primaryViolet,
            onPressed: () =>
                Navigator.of(context).pushNamed(RouteNames.offlineVault),
          ),
          const Divider(height: 20, color: _borderSubtle),
          _BreakdownActionRow(
            title: 'AI Stems Multitracks',
            subtitle:
                '${downloads.verifiedStemCount} ${downloads.verifiedStemCount == 1 ? 'Stem' : 'Stems'} • ${Formatters.formatBytes(downloads.stemStorageBytes)}',
            actionLabel: 'Clear Stems',
            actionKey: const Key('storage_clear_stems_button'),
            accentColor: _errorRose,
            onPressed: () => _confirmClearStems(downloads),
          ),
          const Divider(height: 20, color: _borderSubtle),
          _BreakdownActionRow(
            title: 'Temporary & App Cache',
            subtitle:
                '${Formatters.formatBytes(downloads.totalCacheBytes)} Local Cache',
            actionLabel: 'Purge',
            actionKey: const Key('storage_purge_cache_button'),
            accentColor: _errorRose,
            onPressed: () => _confirmPurgeCache(downloads),
          ),
          const Divider(height: 20, color: _borderSubtle),
          _BreakdownActionRow(
            title: 'Offline Index & Sync',
            subtitle:
                '${Formatters.formatBytes(downloads.manifestBytes)} Local Manifest',
            actionLabel: 'Re-Sync',
            actionKey: const Key('storage_resync_button'),
            accentColor: _primaryViolet,
            onPressed: () => _resyncVault(downloads),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('storage_clear_all_button'),
              onPressed: () => _confirmClearAllDownloads(downloads),
              style: FilledButton.styleFrom(
                backgroundColor: _errorContainer.withValues(alpha: 0.32),
                foregroundColor: _errorRose,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  side: BorderSide(color: _errorRose.withValues(alpha: 0.35)),
                ),
              ),
              icon: const Icon(Icons.delete_sweep_rounded, size: 20),
              label: Text(
                'Clear All Downloaded Content (${Formatters.formatBytes(downloads.totalVaultDiskBytes)})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.labelMedium.copyWith(
                  color: _errorRose,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static int mathMax(int a, int b) => a > b ? a : b;
}

class _TelemetryTile extends StatelessWidget {
  const _TelemetryTile({
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B24),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: const Color(0xFFE4E1EE),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: const Color(0xFFCBC3D7),
                    fontSize: 11,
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

class _FormatRadioCard extends StatelessWidget {
  const _FormatRadioCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.selected,
    required this.onTap,
    this.badgeColor,
    this.highlightAudiophile = false,
  });

  final String title;
  final String subtitle;
  final String badge;
  final bool selected;
  final VoidCallback onTap;
  final Color? badgeColor;
  final bool highlightAudiophile;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF292933) : const Color(0xFF1F1F28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        side: BorderSide(
          color: selected
              ? const Color(0xFFD0BCFF).withValues(alpha: 0.65)
              : const Color(0xFF2E2E3F),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xFFD0BCFF)
                      : const Color(0xFF34343E),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: selected
                    ? Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF3C0091),
                          shape: BoxShape.circle,
                        ),
                      )
                    : null,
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
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.titleSmall.copyWith(
                              color: selected
                                  ? const Color(0xFFD0BCFF)
                                  : const Color(0xFFE4E1EE),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (highlightAudiophile) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: Color(0xFFD0BCFF),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: highlightAudiophile && selected
                      ? _StorageSettingsScreenState._primaryFixed
                      : const Color(0xFF0D0D16),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  badge,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: highlightAudiophile && selected
                        ? _StorageSettingsScreenState._onPrimaryFixed
                        : (badgeColor ?? const Color(0xFFCBC3D7)),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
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

class _PolicySwitchRow extends StatelessWidget {
  const _PolicySwitchRow({
    required this.switchKey,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final Key switchKey;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.titleSmall.copyWith(
                  color: const Color(0xFFE4E1EE),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTextStyles.bodySmall.copyWith(
                  color: const Color(0xFFCBC3D7),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Switch(
          key: switchKey,
          value: value,
          activeThumbColor: const Color(0xFF3C0091),
          activeTrackColor: const Color(0xFFD0BCFF),
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _BreakdownActionRow extends StatelessWidget {
  const _BreakdownActionRow({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.actionKey,
    required this.accentColor,
    required this.onPressed,
    this.trailingIcon,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final Key actionKey;
  final Color accentColor;
  final VoidCallback onPressed;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.titleSmall.copyWith(
                  color: const Color(0xFFE4E1EE),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodySmall.copyWith(
                  color: const Color(0xFFCBC3D7),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        TextButton(
          key: actionKey,
          onPressed: onPressed,
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xFF292933),
            foregroundColor: accentColor,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                actionLabel,
                style: AppTextStyles.labelMedium.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: 2),
                Icon(trailingIcon, size: 16, color: accentColor),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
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
