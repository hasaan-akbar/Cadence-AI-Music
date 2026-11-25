import 'package:flutter/material.dart';

import '../../../shared/widgets/track_tile.dart';
import '../models/library_item_model.dart';

/// List tile displaying a saved song in the user's library.
class LibrarySongTile extends StatelessWidget {
  const LibrarySongTile({super.key, required this.item, this.onTap});

  final LibraryItemModel item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return TrackTile(
      title: item.title,
      artistName: item.subtitle,
      artworkUrl: item.artworkUrl,
      onTap: onTap,
    );
  }
}
