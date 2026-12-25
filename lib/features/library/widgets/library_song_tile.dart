import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/library_item_model.dart';

/// List row displaying a saved track, playlist, album, or artist in the user's
/// personal library (SRS §18.4, 64px rhythm, graceful artwork fallback).
class LibrarySongTile extends StatelessWidget {
  const LibrarySongTile({
    super.key,
    required this.item,
    this.onTap,
    this.onToggleLike,
    this.onQueueTap,
    this.onRemoveTap,
  });

  final LibraryItemModel item;
  final VoidCallback? onTap;
  final VoidCallback? onToggleLike;
  final VoidCallback? onQueueTap;
  final VoidCallback? onRemoveTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final isArtist = item.category == 'artist';

    final metadata = <String>[
      if (item.subtitle.isNotEmpty) item.subtitle,
      if (item.bpm != null) '${item.bpm} BPM',
      if (item.formattedDuration.isNotEmpty) item.formattedDuration,
    ].join(' • ');

    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              // Artwork or Graceful Nocturnal Fallback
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
                    colors: <Color>[Color(0xFF4C1D95), Color(0xFF0E7490)],
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: (item.artworkUrl != null && item.artworkUrl!.isNotEmpty)
                    ? Image.network(
                        item.artworkUrl!,
                        cacheWidth: 144,
                        cacheHeight: 144,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Icon(
                          _fallbackIcon(item.category),
                          color: const Color(0xFFE9DDFF),
                          size: 22,
                        ),
                      )
                    : Icon(
                        _fallbackIcon(item.category),
                        color: const Color(0xFFE9DDFF),
                        size: 22,
                      ),
              ),
              const SizedBox(width: 12),

              // Title & Metadata
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (item.isAiSynthesized || item.isAiGenerated) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.auto_awesome,
                            size: 13,
                            color: Color(0xFFD0BCFF),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      metadata.isNotEmpty ? metadata : item.category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),

              // Contextual Actions
              if (onToggleLike != null)
                IconButton(
                  tooltip: item.isLiked ? 'Unlike track' : 'Like track',
                  onPressed: onToggleLike,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    item.isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 20,
                    color: item.isLiked
                        ? const Color(0xFFD0BCFF)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (onQueueTap != null)
                IconButton(
                  tooltip: 'Add to queue',
                  onPressed: onQueueTap,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.queue_music_rounded, size: 20),
                ),
              if (onRemoveTap != null)
                IconButton(
                  tooltip: item.category == 'artist'
                      ? 'Unfollow artist'
                      : 'Remove from library',
                  onPressed: onRemoveTap,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.bookmark_remove_outlined, size: 20),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _fallbackIcon(String category) {
    switch (category) {
      case 'playlist':
        return Icons.queue_music_rounded;
      case 'album':
        return Icons.album_outlined;
      case 'artist':
        return Icons.person_outline_rounded;
      case 'ai_synthesis':
        return Icons.auto_awesome;
      default:
        return Icons.music_note_rounded;
    }
  }
}
