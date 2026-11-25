import 'package:flutter/material.dart';

import '../../core/theme/app_dimensions.dart';
import '../../core/widgets/app_network_image.dart';

/// Circular avatar card for an artist.
class ArtistCard extends StatelessWidget {
  const ArtistCard({super.key, required this.name, this.imageUrl, this.onTap});

  final String name;
  final String? imageUrl;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        width: 110,
        child: Column(
          children: [
            AppNetworkImage(
              imageUrl: imageUrl,
              width: 96,
              height: 96,
              borderRadius: AppDimensions.radiusFull,
            ),
            const SizedBox(height: AppDimensions.xs),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
