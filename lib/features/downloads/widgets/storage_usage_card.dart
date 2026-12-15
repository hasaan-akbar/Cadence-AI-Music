import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/formatters.dart';

/// Card summarizing real local device storage occupied by Cadence AI offline
/// downloads (tracks/albums/playlists vs AI Studio stems vs temp/orphan cache),
/// matching Stitch `cadence_ai_downloads_offline_vault` and SRS §7.1 / §18.5.
class StorageUsageCard extends StatelessWidget {
  const StorageUsageCard({
    super.key,
    required this.usedBytes,
    this.audioBytes,
    this.stemBytes = 0,
    this.tempOrOrphanBytes = 0,
    this.fileCount = 0,
    this.qualityLabel,
    this.isVerifying = false,
    this.onManageTap,
  });

  final int usedBytes;
  final int? audioBytes;
  final int stemBytes;
  final int tempOrOrphanBytes;
  final int fileCount;
  final String? qualityLabel;
  final bool isVerifying;
  final VoidCallback? onManageTap;

  static const Color _surfaceContainer = Color(0xFF1E1E28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderSubtle = Color(0xFF2E2E3E);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _electricBlue = Color(0xFF4B8EFF);
  static const Color _cacheAmber = Color(0xFFF59E0B);
  static const Color _signalGreen = Color(0xFF4AE176);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _textMuted = Color(0xFF958E9F);

  @override
  Widget build(BuildContext context) {
    final effectiveStemBytes = stemBytes < 0 ? 0 : stemBytes;
    final effectiveTempBytes = tempOrOrphanBytes < 0 ? 0 : tempOrOrphanBytes;
    final effectiveAudioBytes = audioBytes != null
        ? (audioBytes! < 0 ? 0 : audioBytes!)
        : (usedBytes - effectiveStemBytes).clamp(
            0,
            usedBytes < 0 ? 0 : usedBytes,
          );
    final totalMediaBytes = usedBytes > 0
        ? usedBytes
        : effectiveAudioBytes + effectiveStemBytes;
    final barDenominator = totalMediaBytes + effectiveTempBytes;

    final audioFraction = barDenominator > 0
        ? (effectiveAudioBytes / barDenominator).clamp(0.0, 1.0)
        : 0.0;
    final stemFraction = barDenominator > 0
        ? (effectiveStemBytes / barDenominator).clamp(0.0, 1.0 - audioFraction)
        : 0.0;
    final tempFraction = barDenominator > 0
        ? (effectiveTempBytes / barDenominator).clamp(
            0.0,
            1.0 - audioFraction - stemFraction,
          )
        : 0.0;

    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: _borderSubtle),
      ),
      padding: const EdgeInsets.all(AppDimensions.md + 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.storage_rounded,
                size: 18,
                color: _primaryViolet,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'STORAGE ALLOCATION',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: _textMuted,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              if (onManageTap != null)
                InkWell(
                  key: const Key('storage_manage_button'),
                  onTap: onManageTap,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Manage',
                          style: AppTextStyles.labelMedium.copyWith(
                            color: _primaryViolet,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: _primaryViolet,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppDimensions.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${Formatters.formatBytes(totalMediaBytes)} Used',
                key: const Key('storage_total_used_label'),
                style: AppTextStyles.headlineSmall.copyWith(
                  color: _textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: AppDimensions.sm),
              Expanded(
                child: Text(
                  isVerifying
                      ? 'Verifying SHA-256 integrity...'
                      : '$fileCount Verified ${fileCount == 1 ? 'File' : 'Files'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: _textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 10,
              color: _surfaceHigh,
              child: barDenominator <= 0
                  ? const SizedBox.expand()
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final totalWidth = constraints.maxWidth;
                        final audioWidth = totalWidth * audioFraction;
                        final stemWidth = totalWidth * stemFraction;
                        final tempWidth = totalWidth * tempFraction;
                        return Row(
                          children: [
                            if (audioWidth > 0)
                              Container(
                                width: audioWidth,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [_primaryContainer, _primaryViolet],
                                  ),
                                ),
                              ),
                            if (stemWidth > 0)
                              Container(width: stemWidth, color: _electricBlue),
                            if (tempWidth > 0)
                              Container(width: tempWidth, color: _cacheAmber),
                          ],
                        );
                      },
                    ),
            ),
          ),
          const SizedBox(height: AppDimensions.md),
          Wrap(
            spacing: AppDimensions.md,
            runSpacing: AppDimensions.xs,
            children: [
              _LegendDot(
                color: _primaryContainer,
                label: 'Offline Audio',
                value: Formatters.formatBytes(effectiveAudioBytes),
              ),
              _LegendDot(
                color: _electricBlue,
                label: 'AI Stems',
                value: Formatters.formatBytes(effectiveStemBytes),
              ),
              if (effectiveTempBytes > 0)
                _LegendDot(
                  color: _cacheAmber,
                  label: 'Temp / Orphan',
                  value: Formatters.formatBytes(effectiveTempBytes),
                )
              else
                const _LegendDot(
                  color: _surfaceHigh,
                  label: 'Storage',
                  value: 'App-Private Vault',
                ),
            ],
          ),
          if (qualityLabel != null && qualityLabel!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: _borderSubtle),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 15,
                  color: _signalGreen,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${Formatters.formatBytes(barDenominator)} Local Vault • $fileCount ${fileCount == 1 ? 'File' : 'Files'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: _textSecondary,
                    ),
                  ),
                ),
                Text(
                  qualityLabel!,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: _primaryViolet,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: AppTextStyles.labelSmall.copyWith(
            color: const Color(0xFF958E9F),
          ),
        ),
        Text(
          value,
          style: AppTextStyles.labelSmall.copyWith(
            color: const Color(0xFFE4E1EE),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
