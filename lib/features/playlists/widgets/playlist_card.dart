import 'package:flutter/material.dart';

import '../models/playlist_model.dart';
import 'playlist_cover.dart';

/// Card widget displaying a playlist summary.
class PlaylistCard extends StatelessWidget {
  const PlaylistCard({super.key, required this.playlist, this.onTap});

  final PlaylistModel playlist;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PlaylistCover(coverUrl: playlist.coverUrl, size: 140),
          const SizedBox(height: 8),
          Text(playlist.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
