import 'package:flutter/material.dart';

import '../../../shared/widgets/track_tile.dart';

/// Popular track row displayed on an artist profile.
class ArtistTrackTile extends StatelessWidget {
  const ArtistTrackTile({
    super.key,
    required this.rank,
    required this.title,
    required this.artistName,
    this.onTap,
  });

  final int rank;
  final String title;
  final String artistName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return TrackTile(
      title: '$rank. $title',
      artistName: artistName,
      onTap: onTap,
    );
  }
}
