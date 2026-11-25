import 'package:flutter/material.dart';

import '../../core/widgets/app_network_image.dart';

/// Shared list tile for displaying a music track row.
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.title,
    required this.artistName,
    this.artworkUrl,
    this.durationLabel,
    this.onTap,
    this.trailing,
  });

  final String title;
  final String artistName;
  final String? artworkUrl;
  final String? durationLabel;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: AppNetworkImage(imageUrl: artworkUrl, width: 48, height: 48),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(artistName, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing:
          trailing ??
          (durationLabel != null
              ? Text(durationLabel!)
              : const Icon(Icons.more_vert)),
    );
  }
}
