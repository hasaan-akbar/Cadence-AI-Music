import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Displays the active track's editorial serif title and tappable artist/album
/// metadata matching Stitch `cadence_ai_now_playing_player` and `DESIGN.md`.
class PlayerTrackInfo extends StatelessWidget {
  const PlayerTrackInfo({
    super.key,
    required this.title,
    required this.artistName,
    this.albumTitle,
    this.attributionLabel,
    this.onArtistTap,
    this.onAttributionTap,
  });

  final String title;
  final String artistName;
  final String? albumTitle;
  final String? attributionLabel;
  final VoidCallback? onArtistTap;
  final VoidCallback? onAttributionTap;

  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);
  static const Color _primaryViolet = Color(0xFFD0BCFF);

  @override
  Widget build(BuildContext context) {
    final trimmedAlbum = albumTitle?.trim();
    final hasAlbum = trimmedAlbum != null && trimmedAlbum.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: AppFonts.display,
            color: _textPrimary,
            fontSize: 24,
            fontWeight: FontWeight.w700,
            height: 1.25,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        InkWell(
          key: const Key('player_track_artist_link'),
          borderRadius: BorderRadius.circular(6),
          onTap: onArtistTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: hasAlbum
                ? Text.rich(
                    TextSpan(
                      children: <InlineSpan>[
                        TextSpan(
                          text: artistName,
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        const TextSpan(
                          text: ' • ',
                          style: TextStyle(
                            color: _outline,
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        TextSpan(
                          text: trimmedAlbum,
                          style: const TextStyle(
                            color: _primaryViolet,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : Text(
                    artistName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _textSecondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ),
        ),
        if (attributionLabel != null && attributionLabel!.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          InkWell(
            key: const Key('player_track_attribution_badge'),
            borderRadius: BorderRadius.circular(6),
            onTap: onAttributionTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.verified_outlined,
                    size: 12,
                    color: _outline,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      attributionLabel!.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _outline,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
