import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/search_result_model.dart';

/// Displays an individual track, artist, album, or playlist search result.
class SearchResultTile extends StatelessWidget {
  const SearchResultTile({super.key, required this.result, this.onTap});

  final SearchResultModel result;
  final VoidCallback? onTap;

  IconData get _typeIcon {
    switch (result.type.toLowerCase()) {
      case 'artist':
        return Icons.person_outline_rounded;
      case 'album':
        return Icons.album_outlined;
      case 'playlist':
        return Icons.queue_music_rounded;
      default:
        return Icons.music_note_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tileBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final isTrack = result.type.toLowerCase() == 'track';
    final isArtist = result.type.toLowerCase() == 'artist';

    return Material(
      color: tileBg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: isArtist ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: isArtist
                      ? null
                      : BorderRadius.circular(AppDimensions.radiusSm),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[Color(0xFF4C1D95), Color(0xFF1E1B4B)],
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: (result.imageUrl != null && result.imageUrl!.isNotEmpty)
                    ? Image.network(
                        result.imageUrl!,
                        cacheWidth: 144,
                        cacheHeight: 144,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            Icon(_typeIcon, color: const Color(0xFFE9DDFF)),
                      )
                    : Icon(_typeIcon, color: const Color(0xFFE9DDFF)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${result.type.toUpperCase()} • ${result.subtitle}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (result.formattedDuration.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  result.formattedDuration,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Icon(
                isTrack ? Icons.play_circle_fill_rounded : Icons.chevron_right,
                size: isTrack ? 28 : 20,
                color: isTrack
                    ? const Color(0xFFA078FF)
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
