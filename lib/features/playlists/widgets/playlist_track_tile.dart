import 'package:flutter/material.dart';

import 'playlist_cover.dart';

/// Track row inside a playlist view matching Cadence AI `DESIGN.md` (64px row
/// hierarchy with 2-digit index, artwork thumbnail, title/artist, duration,
/// like state, and owner/contextual actions).
class PlaylistTrackTile extends StatelessWidget {
  const PlaylistTrackTile({
    super.key,
    required this.title,
    required this.artistName,
    this.trackNumber,
    this.artworkUrl,
    this.durationLabel,
    this.isPlaying = false,
    this.isLiked = false,
    this.isPending = false,
    this.onTap,
    this.onToggleLike,
    this.onRemove,
    this.onMorePressed,
    this.trackId,
  });

  final String title;
  final String artistName;
  final int? trackNumber;
  final String? artworkUrl;
  final String? durationLabel;
  final bool isPlaying;
  final bool isLiked;
  final bool isPending;
  final VoidCallback? onTap;
  final VoidCallback? onToggleLike;
  final VoidCallback? onRemove;
  final VoidCallback? onMorePressed;
  final String? trackId;

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _textPrimary = Color(0xFFE4E0EE);
  static const Color _textSecondary = Color(0xFFC9C4D6);

  @override
  Widget build(BuildContext context) {
    final indexLabel = trackNumber?.toString().padLeft(2, '0');

    return Material(
      color: isPlaying ? _surfaceHigh : _surfaceContainer,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isPending ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: isPlaying
                ? Border.all(color: _primaryViolet.withValues(alpha: 0.45))
                : null,
          ),
          child: Row(
            children: [
              if (indexLabel != null) ...[
                SizedBox(
                  width: 24,
                  child: isPlaying
                      ? const Icon(
                          Icons.graphic_eq_rounded,
                          size: 18,
                          color: _primaryViolet,
                        )
                      : Text(
                          indexLabel,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFeatures: <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                ),
                const SizedBox(width: 8),
              ],
              PlaylistCover(
                coverUrl: artworkUrl,
                size: 44,
                borderRadius: 10,
                seedKey: trackId ?? title,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isPlaying ? _primaryViolet : _textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      artistName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (durationLabel != null && durationLabel!.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  durationLabel!,
                  style: const TextStyle(
                    color: _textSecondary,
                    fontSize: 12,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
              ],
              if (isPending)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _primaryViolet,
                    ),
                  ),
                )
              else ...[
                if (onToggleLike != null)
                  IconButton(
                    key: trackId == null
                        ? null
                        : Key('playlist_track_like_$trackId'),
                    tooltip: isLiked ? 'Unlike track' : 'Like track',
                    visualDensity: VisualDensity.compact,
                    onPressed: onToggleLike,
                    icon: Icon(
                      isLiked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 19,
                      color: isLiked ? _primaryViolet : _textSecondary,
                    ),
                  ),
                if (onRemove != null && onMorePressed == null)
                  IconButton(
                    key: trackId == null
                        ? null
                        : Key('playlist_track_remove_$trackId'),
                    tooltip: 'Remove from playlist',
                    visualDensity: VisualDensity.compact,
                    onPressed: onRemove,
                    icon: const Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 19,
                      color: _textSecondary,
                    ),
                  ),
                if (onMorePressed != null)
                  IconButton(
                    key: trackId == null
                        ? null
                        : Key('playlist_track_more_$trackId'),
                    tooltip: 'Track options',
                    visualDensity: VisualDensity.compact,
                    onPressed: onMorePressed,
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      size: 20,
                      color: _textSecondary,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
