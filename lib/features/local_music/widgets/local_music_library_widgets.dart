import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/local_track_model.dart';

/// Compact horizontal card for a recently added local audio track.
class RecentlyAddedLocalCard extends StatelessWidget {
  const RecentlyAddedLocalCard({
    super.key,
    required this.track,
    required this.isDark,
    required this.onTap,
  });

  final LocalTrackModel track;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trimmedArt = track.artworkPath?.trim();
    final hasFileArt = !kIsWeb && trimmedArt != null && trimmedArt.isNotEmpty;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 124,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1F1F28) : AppColors.cardLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? const Color(0xFF28283F) : AppColors.borderLight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 108,
                height: 86,
                child: hasFileArt
                    ? Image.file(
                        File(trimmedArt),
                        cacheWidth: 260,
                        cacheHeight: 220,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _placeholder(),
                      )
                    : _placeholder(),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              track.artist,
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

  Widget _placeholder() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF39286A), Color(0xFF17182B)],
        ),
      ),
      child: const Icon(
        Icons.music_note_rounded,
        size: 28,
        color: Color(0xFFD0BCFF),
      ),
    );
  }
}

/// Banner displaying active local audio scan progress and import counts.
class LocalMusicScanProgressBanner extends StatelessWidget {
  const LocalMusicScanProgressBanner({
    super.key,
    required this.progress,
    required this.isDark,
  });

  final LocalScanProgress? progress;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = progress ?? const LocalScanProgress();
    final details = <String>[
      if (current.totalDiscovered > 0)
        '${current.processedCount}/${current.totalDiscovered} processed',
      if (current.importedCount > 0) '${current.importedCount} imported',
      if (current.skippedCount > 0) '${current.skippedCount} skipped',
      if (current.failedCount > 0) '${current.failedCount} failed',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.sm,
        AppDimensions.md,
        AppDimensions.sm,
      ),
      color: isDark ? const Color(0xFF1B1B28) : AppColors.cardLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFFA078FF),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  current.phaseMessage,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (current.totalDiscovered > 0)
                Text(
                  '${current.totalDiscovered} found',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: current.fraction,
            minHeight: 3,
            color: const Color(0xFFA078FF),
            backgroundColor: const Color(0xFF292933),
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              details.join(' • '),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
