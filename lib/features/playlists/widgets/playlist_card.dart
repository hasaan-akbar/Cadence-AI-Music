import 'package:flutter/material.dart';

import '../models/playlist_model.dart';
import 'playlist_cover.dart';

/// Surface tokens aligned with Cadence AI `DESIGN.md` & Stitch `cadence_ai_playlists_hub`.
const Color _cardSurface = Color(0xFF1F1F28);
const Color _cardHighlight = Color(0xFF292933);
const Color _primaryViolet = Color(0xFFD0BCFF);
const Color _textPrimary = Color(0xFFE4E0EE);
const Color _textSecondary = Color(0xFFC9C4D6);

/// Grid card displaying a playlist summary with cover art, visibility/AI badge,
/// real track count, origin label, and options menu trigger.
class PlaylistCard extends StatelessWidget {
  const PlaylistCard({
    super.key,
    required this.playlist,
    this.onTap,
    this.onMorePressed,
    this.isDeleting = false,
  });

  final PlaylistModel playlist;
  final VoidCallback? onTap;
  final VoidCallback? onMorePressed;
  final bool isDeleting;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _cardSurface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isDeleting ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        PlaylistCover(
                          coverUrl: playlist.coverUrl,
                          size: constraints.maxWidth,
                          borderRadius: 12,
                          isAiGenerated: playlist.isAiGenerated,
                          seedKey: playlist.id.isNotEmpty
                              ? playlist.id
                              : playlist.title,
                        ),
                        Positioned(
                          top: 8,
                          left: 8,
                          child: _PlaylistBadge(playlist: playlist),
                        ),
                        if (isDeleting)
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: _primaryViolet,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      playlist.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                  if (onMorePressed != null)
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: IconButton(
                        key: Key('playlist_more_${playlist.id}'),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        tooltip: 'Playlist options',
                        onPressed: isDeleting ? null : onMorePressed,
                        icon: const Icon(
                          Icons.more_horiz_rounded,
                          size: 18,
                          color: _textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${playlist.originLabel} • ${playlist.trackCountLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact list row displaying a playlist in List View mode.
class PlaylistListTile extends StatelessWidget {
  const PlaylistListTile({
    super.key,
    required this.playlist,
    this.onTap,
    this.onMorePressed,
    this.isDeleting = false,
  });

  final PlaylistModel playlist;
  final VoidCallback? onTap;
  final VoidCallback? onMorePressed;
  final bool isDeleting;

  @override
  Widget build(BuildContext context) {
    final duration = playlist.formattedDuration;
    final meta = duration == null
        ? '${playlist.originLabel} • ${playlist.trackCountLabel}'
        : '${playlist.originLabel} • ${playlist.trackCountLabel} • $duration';

    return Material(
      color: _cardSurface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isDeleting ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              PlaylistCover(
                coverUrl: playlist.coverUrl,
                size: 56,
                borderRadius: 12,
                isAiGenerated: playlist.isAiGenerated,
                seedKey: playlist.id.isNotEmpty ? playlist.id : playlist.title,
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
                            playlist.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (playlist.isPrivate) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.lock_outline_rounded,
                            size: 14,
                            color: _textSecondary,
                          ),
                        ] else if (playlist.isAiGenerated) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: _primaryViolet,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (isDeleting)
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
              else if (onMorePressed != null)
                IconButton(
                  key: Key('playlist_more_${playlist.id}'),
                  tooltip: 'Playlist options',
                  onPressed: onMorePressed,
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    color: _textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistBadge extends StatelessWidget {
  const _PlaylistBadge({required this.playlist});

  final PlaylistModel playlist;

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final String label;
    final Color accent;

    if (playlist.isAiGenerated) {
      icon = Icons.auto_awesome_rounded;
      label = 'AI';
      accent = _primaryViolet;
    } else if (playlist.isPrivate) {
      icon = Icons.lock_outline_rounded;
      label = 'Private';
      accent = _textPrimary;
    } else {
      icon = Icons.public_rounded;
      label = 'Public';
      accent = const Color(0xFFADC7FF);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: _cardHighlight.withValues(alpha: 0.84),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: accent),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: accent,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}
