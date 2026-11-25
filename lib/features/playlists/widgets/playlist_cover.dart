import 'package:flutter/material.dart';

import '../../../core/widgets/app_network_image.dart';

/// Artwork cover display for a playlist.
class PlaylistCover extends StatelessWidget {
  const PlaylistCover({super.key, this.coverUrl, this.size = 160});

  final String? coverUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    return AppNetworkImage(
      imageUrl: coverUrl,
      width: size,
      height: size,
      borderRadius: 12,
    );
  }
}
