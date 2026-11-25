import 'package:flutter/material.dart';

import '../../../shared/widgets/track_tile.dart';

/// Track row inside a playlist view.
class PlaylistTrackTile extends StatelessWidget {
  const PlaylistTrackTile({
    super.key,
    required this.title,
    required this.artistName,
    this.onTap,
    this.onRemove,
  });

  final String title;
  final String artistName;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return TrackTile(
      title: title,
      artistName: artistName,
      onTap: onTap,
      trailing: IconButton(
        onPressed: onRemove,
        icon: const Icon(Icons.remove_circle_outline),
      ),
    );
  }
}
