import 'package:flutter/material.dart';

import '../../core/theme/app_dimensions.dart';
import '../../core/widgets/app_network_image.dart';

/// Card widget displaying album cover art, title, and release year or artist.
class AlbumCard extends StatelessWidget {
  const AlbumCard({
    super.key,
    required this.title,
    required this.artistName,
    this.coverUrl,
    this.onTap,
  });

  final String title;
  final String artistName;
  final String? coverUrl;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: SizedBox(
        width: 148,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppNetworkImage(
              imageUrl: coverUrl,
              width: 148,
              height: 148,
              borderRadius: AppDimensions.radiusMd,
            ),
            const SizedBox(height: AppDimensions.xs),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              artistName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
