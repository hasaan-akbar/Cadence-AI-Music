import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/utils/formatters.dart';

/// Immersive editorial banner header for the Artist Profile screen
/// (SRS FR-ART-01, Stitch `cadence_ai_artist_profile`).
class ArtistHeader extends StatelessWidget {
  const ArtistHeader({
    super.key,
    required this.name,
    this.monthlyListeners = 0,
    this.imageUrl,
    this.bannerUrl,
    this.verified = false,
    this.totalAlbums = 0,
    this.totalTracks = 0,
  });

  final String name;
  final int monthlyListeners;
  final String? imageUrl;
  final String? bannerUrl;
  final bool verified;
  final int totalAlbums;
  final int totalTracks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final resolvedImage = (bannerUrl != null && bannerUrl!.isNotEmpty)
        ? bannerUrl
        : imageUrl;

    final statsParts = <String>[
      if (monthlyListeners > 0)
        '${Formatters.compactNumber(monthlyListeners)} Monthly Listeners',
      if (totalAlbums > 0)
        '$totalAlbums ${totalAlbums == 1 ? 'Release' : 'Releases'}',
      if (totalTracks > 0)
        '$totalTracks ${totalTracks == 1 ? 'Track' : 'Tracks'}',
    ];

    return SizedBox(
      height: 290,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Atmospheric Portrait / Banner Artwork with Graceful Fallback
          _BannerImage(imageUrl: resolvedImage),

          // Editorial Nocturnal Scrim Gradients
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const <double>[0.0, 0.45, 1.0],
                colors: <Color>[
                  canvasColor.withValues(alpha: 0.15),
                  canvasColor.withValues(alpha: 0.58),
                  canvasColor,
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: <Color>[
                  canvasColor.withValues(alpha: 0.65),
                  Colors.transparent,
                ],
              ),
            ),
          ),

          // Floating Identity Stack
          Positioned(
            left: AppDimensions.md,
            right: AppDimensions.md,
            bottom: AppDimensions.md,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (verified) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFA078FF).withValues(alpha: 0.24),
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusFull,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.verified_rounded,
                          size: 14,
                          color: Color(0xFFD0BCFF),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'VERIFIED ARTIST',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFD0BCFF),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
                if (statsParts.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    statsParts.join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerImage extends StatelessWidget {
  const _BannerImage({this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    const fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF311B69),
            Color(0xFF1A2342),
            Color(0xFF0E3B49),
          ],
        ),
      ),
      child: Center(
        child: Icon(Icons.person_rounded, size: 96, color: Color(0x33E9DDFF)),
      ),
    );

    if (imageUrl == null || imageUrl!.isEmpty) {
      return fallback;
    }

    return Image.network(
      imageUrl!,
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
