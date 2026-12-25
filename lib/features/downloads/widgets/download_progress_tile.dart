import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../../../core/utils/formatters.dart';
import '../models/download_model.dart';

/// Tile rendering an active, queued, failed, or verified offline download item
/// matching Stitch `cadence_ai_downloads_offline_vault` and SRS FR-DL-02.
class DownloadProgressTile extends StatelessWidget {
  const DownloadProgressTile({
    super.key,
    required this.download,
    this.isCurrentlyPlaying = false,
    this.onTap,
    this.onCancel,
    this.onRetry,
    this.onRemove,
    this.onVerify,
  });

  final DownloadModel download;
  final bool isCurrentlyPlaying;
  final VoidCallback? onTap;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onRemove;
  final VoidCallback? onVerify;

  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderSubtle = Color(0xFF2A2A3B);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _electricBlue = Color(0xFF4B8EFF);
  static const Color _signalGreen = Color(0xFF4AE176);
  static const Color _errorRose = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _textMuted = Color(0xFF958E9F);

  @override
  Widget build(BuildContext context) {
    final progressPercent = (download.progress * 100).round().clamp(0, 100);
    final isStem = download.category == DownloadCategory.stem;
    final canPlay = download.canPlayOffline && onTap != null;

    return Material(
      color: isCurrentlyPlaying
          ? _primaryContainer.withValues(alpha: 0.14)
          : _surfaceLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        side: BorderSide(
          color: isCurrentlyPlaying
              ? _primaryViolet.withValues(alpha: 0.55)
              : _borderSubtle,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canPlay ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _ArtworkThumbnail(
                    artworkUrl: download.artworkUrl,
                    isStem: isStem,
                    isPlaying: isCurrentlyPlaying,
                    canPlayOffline: download.canPlayOffline,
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
                                download.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.titleSmall.copyWith(
                                  color: isCurrentlyPlaying
                                      ? _primaryViolet
                                      : _textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _QualityPill(
                              label: download.qualityBadgeLabel,
                              accent: isStem ? _electricBlue : _primaryViolet,
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _buildSubtitle(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: _textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _StatusMetadataRow(
                          download: download,
                          progressPercent: progressPercent,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  _buildTrailingActions(context),
                ],
              ),
              if (download.isActive) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    key: Key('download_progress_bar_${download.trackId}'),
                    value: download.status == DownloadStatus.queued
                        ? null
                        : (download.sizeBytes > 0 || download.progress > 0
                              ? download.progress.clamp(0.0, 1.0)
                              : null),
                    minHeight: 5,
                    backgroundColor: _surfaceHigh,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      _primaryContainer,
                    ),
                  ),
                ),
              ],
              if ((download.isFailed || download.isCancelled) &&
                  download.errorMessage != null &&
                  download.errorMessage!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  download.errorMessage!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: download.isFailed ? _errorRose : _textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _buildSubtitle() {
    final parts = <String>[];
    if (download.artistName.trim().isNotEmpty) {
      parts.add(download.artistName.trim());
    }
    if (download.albumTitle != null && download.albumTitle!.trim().isNotEmpty) {
      parts.add(download.albumTitle!.trim());
    }
    if (download.durationSeconds > 0) {
      parts.add(
        DurationUtils.formatTrackDuration(
          Duration(seconds: download.durationSeconds),
        ),
      );
    }
    if (parts.isEmpty) {
      return download.category.label;
    }
    return parts.join(' • ');
  }

  Widget _buildTrailingActions(BuildContext context) {
    if (download.isActive) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onCancel != null)
            IconButton(
              key: Key('cancel_download_${download.trackId}'),
              tooltip: 'Cancel download',
              onPressed: onCancel,
              icon: const Icon(
                Icons.close_rounded,
                color: _errorRose,
                size: 20,
              ),
              visualDensity: VisualDensity.compact,
            ),
        ],
      );
    }

    if (download.isFailed || download.isCancelled) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onRetry != null)
            IconButton(
              key: Key('retry_download_${download.trackId}'),
              tooltip: 'Retry download',
              onPressed: onRetry,
              icon: const Icon(
                Icons.refresh_rounded,
                color: _primaryViolet,
                size: 20,
              ),
              visualDensity: VisualDensity.compact,
            ),
          if (onRemove != null)
            IconButton(
              key: Key('remove_download_${download.trackId}'),
              tooltip: 'Remove entry',
              onPressed: onRemove,
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: _textMuted,
                size: 20,
              ),
              visualDensity: VisualDensity.compact,
            ),
        ],
      );
    }

    return PopupMenuButton<String>(
      key: Key('download_menu_${download.trackId}'),
      tooltip: 'Download options',
      icon: const Icon(
        Icons.more_vert_rounded,
        color: _textSecondary,
        size: 20,
      ),
      color: _surfaceHigh,
      onSelected: (action) {
        switch (action) {
          case 'play':
            onTap?.call();
          case 'verify':
            onVerify?.call();
          case 'retry':
            onRetry?.call();
          case 'remove':
            onRemove?.call();
        }
      },
      itemBuilder: (context) => <PopupMenuEntry<String>>[
        if (download.canPlayOffline && onTap != null)
          const PopupMenuItem<String>(
            value: 'play',
            child: Row(
              children: [
                Icon(Icons.play_arrow_rounded, size: 18),
                SizedBox(width: 8),
                Text('Play Offline'),
              ],
            ),
          ),
        if (onVerify != null)
          const PopupMenuItem<String>(
            value: 'verify',
            child: Row(
              children: [
                Icon(Icons.verified_outlined, size: 18),
                SizedBox(width: 8),
                Text('Verify Local File'),
              ],
            ),
          ),
        if (!download.canPlayOffline && onRetry != null)
          const PopupMenuItem<String>(
            value: 'retry',
            child: Row(
              children: [
                Icon(Icons.download_rounded, size: 18),
                SizedBox(width: 8),
                Text('Download to Device'),
              ],
            ),
          ),
        if (onRemove != null)
          const PopupMenuItem<String>(
            value: 'remove',
            child: Row(
              children: [
                Icon(Icons.delete_outline_rounded, size: 18, color: _errorRose),
                SizedBox(width: 8),
                Text('Remove Download', style: TextStyle(color: _errorRose)),
              ],
            ),
          ),
      ],
    );
  }
}

class _ArtworkThumbnail extends StatelessWidget {
  const _ArtworkThumbnail({
    required this.artworkUrl,
    required this.isStem,
    required this.isPlaying,
    required this.canPlayOffline,
  });

  final String? artworkUrl;
  final bool isStem;
  final bool isPlaying;
  final bool canPlayOffline;

  @override
  Widget build(BuildContext context) {
    final hasUrl = artworkUrl != null && artworkUrl!.trim().startsWith('http');
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm + 2),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isStem
              ? const [Color(0xFF1F3B73), Color(0xFF3E63DD)]
              : const [Color(0xFF361F66), Color(0xFF6D28D9)],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasUrl)
            Image.network(
              artworkUrl!,
              cacheWidth: 144,
              cacheHeight: 144,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _fallbackIcon(),
            )
          else
            _fallbackIcon(),
          if (isPlaying)
            Container(
              color: Colors.black.withValues(alpha: 0.45),
              alignment: Alignment.center,
              child: const Icon(
                Icons.equalizer_rounded,
                color: Color(0xFFD0BCFF),
                size: 24,
              ),
            ),
        ],
      ),
    );
  }

  Widget _fallbackIcon() {
    return Center(
      child: Icon(
        isStem
            ? Icons.graphic_eq_rounded
            : (canPlayOffline
                  ? Icons.music_note_rounded
                  : Icons.cloud_download_outlined),
        color: Colors.white.withValues(alpha: 0.9),
        size: 24,
      ),
    );
  }
}

class _QualityPill extends StatelessWidget {
  const _QualityPill({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: AppTextStyles.labelSmall.copyWith(
          color: accent,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _StatusMetadataRow extends StatelessWidget {
  const _StatusMetadataRow({
    required this.download,
    required this.progressPercent,
  });

  final DownloadModel download;
  final int progressPercent;

  @override
  Widget build(BuildContext context) {
    if (download.canPlayOffline) {
      return Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.offline_pin_rounded,
                size: 14,
                color: DownloadProgressTile._signalGreen,
              ),
              SizedBox(width: 4),
              Text(
                'On Device',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: DownloadProgressTile._signalGreen,
                ),
              ),
            ],
          ),
          Text(
            '• ${Formatters.formatBytes(download.sizeBytes)}',
            style: AppTextStyles.labelSmall.copyWith(
              color: DownloadProgressTile._textMuted,
            ),
          ),
          Text(
            '• ${download.category.label}',
            style: AppTextStyles.labelSmall.copyWith(
              color: DownloadProgressTile._textMuted,
            ),
          ),
        ],
      );
    }

    if (download.isActive) {
      final sizeDetail = download.sizeBytes > 0
          ? '${Formatters.formatBytes(download.downloadedBytes)} / ${Formatters.formatBytes(download.sizeBytes)}'
          : (download.downloadedBytes > 0
                ? Formatters.formatBytes(download.downloadedBytes)
                : 'Connecting...');
      return Row(
        children: [
          Text(
            download.status == DownloadStatus.queued
                ? 'Queued'
                : 'Downloading • $progressPercent%',
            style: AppTextStyles.labelSmall.copyWith(
              color: DownloadProgressTile._primaryViolet,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              sizeDetail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.labelSmall.copyWith(
                color: DownloadProgressTile._textMuted,
              ),
            ),
          ),
        ],
      );
    }

    final statusColor = download.isFailed
        ? DownloadProgressTile._errorRose
        : DownloadProgressTile._textMuted;
    return Row(
      children: [
        Icon(
          download.isFailed
              ? Icons.error_outline_rounded
              : Icons.cancel_outlined,
          size: 14,
          color: statusColor,
        ),
        const SizedBox(width: 4),
        Text(
          download.status.label,
          style: AppTextStyles.labelSmall.copyWith(
            color: statusColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
