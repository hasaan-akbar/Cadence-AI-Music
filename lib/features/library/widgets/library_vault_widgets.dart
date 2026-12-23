import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/library_item_model.dart';
import '../providers/library_provider.dart';
import 'library_empty_state.dart';
import 'library_song_tile.dart';

class LibraryVaultHeader extends StatelessWidget {
  const LibraryVaultHeader({
    super.key,
    required this.counts,
    required this.isSignedIn,
    required this.showSearchBar,
    required this.onToggleSearch,
    required this.onNewPlaylist,
  });

  final LibraryCountsModel counts;
  final bool isSignedIn;
  final bool showSearchBar;
  final VoidCallback onToggleSearch;
  final VoidCallback onNewPlaylist;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final pillBg = isDark ? const Color(0xFF292933) : AppColors.cardLight;
    final iconBg = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.sm,
        AppDimensions.md,
        AppDimensions.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'YOUR PERSONAL FREQUENCIES',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSignedIn
                            ? const Color(0xFF4AE176)
                            : const Color(0xFFADC6FF),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isSignedIn
                          ? '${counts.totalSaved} Saved'
                          : 'Private Vault',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isSignedIn
                            ? const Color(0xFF4AE176)
                            : const Color(0xFFADC6FF),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Library & Vault',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (isSignedIn) ...[
                Material(
                  color: showSearchBar ? const Color(0xFFA078FF) : iconBg,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Search within library',
                    onPressed: onToggleSearch,
                    icon: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: showSearchBar
                          ? const Color(0xFF3C0091)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Material(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                  child: InkWell(
                    onTap: onNewPlaylist,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.add_rounded,
                            size: 18,
                            color: Color(0xFFD0BCFF),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'New Playlist',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class PinnedVaultHubGrid extends StatelessWidget {
  const PinnedVaultHubGrid({
    super.key,
    required this.likedCount,
    required this.downloadsCount,
    required this.onOpenLiked,
    required this.onOpenDownloads,
  });

  final int likedCount;
  final int downloadsCount;
  final VoidCallback onOpenLiked;
  final VoidCallback onOpenDownloads;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF292933) : AppColors.cardLight;
    final iconBg = isDark ? const Color(0xFF34343E) : AppColors.surfaceLight;
    final badgeBg = isDark ? const Color(0xFF0D0D16) : AppColors.surfaceLight;

    return Row(
      children: [
        Expanded(
          child: _PinnedHubCard(
            cardBg: cardBg,
            iconBg: iconBg,
            badgeBg: badgeBg,
            icon: Icons.favorite_rounded,
            accent: const Color(0xFFD0BCFF),
            badgeLabel: 'Sync',
            title: 'Liked Songs',
            subtitle: '$likedCount ${likedCount == 1 ? 'Track' : 'Tracks'}',
            footer: 'Account synced',
            onTap: onOpenLiked,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _PinnedHubCard(
            cardBg: cardBg,
            iconBg: iconBg,
            badgeBg: badgeBg,
            icon: Icons.download_for_offline_rounded,
            accent: const Color(0xFF4AE176),
            badgeLabel: 'Offline',
            title: 'Downloaded',
            subtitle: downloadsCount > 0
                ? '$downloadsCount Tracks'
                : 'No offline files',
            footer: 'Manage Vault',
            onTap: onOpenDownloads,
          ),
        ),
      ],
    );
  }
}

class _PinnedHubCard extends StatelessWidget {
  const _PinnedHubCard({
    required this.cardBg,
    required this.iconBg,
    required this.badgeBg,
    required this.icon,
    required this.accent,
    required this.badgeLabel,
    required this.title,
    required this.subtitle,
    required this.footer,
    required this.onTap,
  });

  final Color cardBg;
  final Color iconBg;
  final Color badgeBg;
  final IconData icon;
  final Color accent;
  final String badgeLabel;
  final String title;
  final String subtitle;
  final String footer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 22, color: accent),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusFull,
                      ),
                    ),
                    child: Text(
                      badgeLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                footer,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: accent,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PersonalArchiveBentoCard extends StatelessWidget {
  const PersonalArchiveBentoCard({
    super.key,
    required this.counts,
    required this.onReviewInsights,
  });

  final LibraryCountsModel counts;
  final VoidCallback onReviewInsights;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final pillBg = isDark ? const Color(0xFF292933) : AppColors.surfaceLight;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: isDark ? const Color(0xFF28283F) : AppColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.insights_rounded,
                      size: 18,
                      color: Color(0xFFD0BCFF),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'LISTENING ARCHIVE',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFFD0BCFF),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: Text(
                  '${counts.recentActivity} Recent Plays',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Your Personal Sonic Vault',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${counts.playlists} playlists, ${counts.likedTracks} liked tracks, '
            '${counts.savedAlbums} albums, and ${counts.followedArtists} '
            'followed artists synchronized to your account.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 28,
            child: CustomPaint(painter: _VaultSparklinePainter()),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.graphic_eq_rounded,
                      size: 16,
                      color: Color(0xFFADC6FF),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${counts.aiSyntheses} AI Items Saved',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: const Color(0xFFADC6FF),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: onReviewInsights,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFA078FF),
                  foregroundColor: const Color(0xFF3C0091),
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                  ),
                ),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                label: Text(
                  'Review Insights',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF3C0091),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VaultSparklinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    final fillPath = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 6) {
      final t = x / size.width;
      final y =
          size.height * 0.52 +
          math.sin(t * math.pi * 4.5) * (size.height * 0.34);
      if (x == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      fillPath.lineTo(x, y);
    }
    fillPath
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()..color = const Color(0xFFD0BCFF).withValues(alpha: 0.14),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFD0BCFF),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class FollowedArtistsCarousel extends StatelessWidget {
  const FollowedArtistsCarousel({
    super.key,
    required this.artists,
    required this.onViewAll,
    required this.onArtistTap,
  });

  final List<LibraryItemModel> artists;
  final VoidCallback onViewAll;
  final ValueChanged<LibraryItemModel> onArtistTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Resonant Artists • ${artists.length} Followed',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(onPressed: onViewAll, child: const Text('View all')),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            itemCount: artists.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final artist = artists[index];
              return SizedBox(
                width: 78,
                child: InkWell(
                  onTap: () => onArtistTap(artist),
                  borderRadius: BorderRadius.circular(12),
                  child: Column(
                    children: [
                      Container(
                        width: 62,
                        height: 62,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              Color(0xFF4C1D95),
                              Color(0xFF0E7490),
                            ],
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child:
                            (artist.artworkUrl != null &&
                                artist.artworkUrl!.isNotEmpty)
                            ? Image.network(
                                artist.artworkUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.person_outline_rounded,
                                  color: Color(0xFFE9DDFF),
                                  size: 28,
                                ),
                              )
                            : const Icon(
                                Icons.person_outline_rounded,
                                color: Color(0xFFE9DDFF),
                                size: 28,
                              ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        artist.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        artist.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class LibraryCollectionView extends StatelessWidget {
  const LibraryCollectionView({
    super.key,
    required this.library,
    required this.onOpenItem,
    required this.onPlayAll,
    required this.onToggleLike,
    required this.onQueueItem,
    required this.onRemoveItem,
    required this.onOpenDownloads,
    required this.onResetFilter,
  });

  final LibraryProvider library;
  final void Function(LibraryItemModel item, List<LibraryItemModel> list)
  onOpenItem;
  final ValueChanged<List<LibraryItemModel>> onPlayAll;
  final ValueChanged<LibraryItemModel> onToggleLike;
  final ValueChanged<LibraryItemModel> onQueueItem;
  final ValueChanged<LibraryItemModel> onRemoveItem;
  final VoidCallback onOpenDownloads;
  final VoidCallback onResetFilter;

  @override
  Widget build(BuildContext context) {
    final items = library.items;
    if (items.isEmpty) {
      if (library.selectedTab == 'downloads') {
        return Padding(
          padding: const EdgeInsets.all(AppDimensions.lg),
          child: LibraryEmptyState(
            icon: Icons.download_for_offline_outlined,
            title: 'No Offline Downloads Yet',
            subtitle:
                'Downloaded tracks appear here when offline storage is '
                'permitted by your content provider.',
            primaryLabel: 'Open Offline Vault',
            onPrimaryAction: onOpenDownloads,
            secondaryLabel: 'Show All Library Items',
            onSecondaryAction: onResetFilter,
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.all(AppDimensions.lg),
        child: LibraryEmptyState(
          icon: Icons.filter_none_rounded,
          title: library.searchQuery.isNotEmpty
              ? 'No library matches for "${library.searchQuery}"'
              : 'Nothing saved in this category yet',
          subtitle:
              'Switch tabs or clear your search filter to view your full '
              'personal library.',
          primaryLabel: 'Show All Library Items',
          onPrimaryAction: onResetFilter,
        ),
      );
    }

    final useGrid =
        library.isGridView &&
        (library.selectedTab == 'all' ||
            library.selectedTab == 'playlists' ||
            library.selectedTab == 'albums');

    if (useGrid) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (library.selectedTab == 'albums') ...[
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () =>
                      Navigator.of(context).pushNamed(RouteNames.savedAlbums),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('Open Saved Albums'),
                ),
              ),
              const SizedBox(height: 4),
            ],
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              itemBuilder: (context, index) {
                final item = items[index];
                return _LibraryGridCard(
                  item: item,
                  index: index,
                  onTap: () => onOpenItem(item, items),
                );
              },
            ),
          ],
        ),
      );
    }

    final playableItems = items
        .where((e) => e.isPlayableTrack)
        .toList(growable: false);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if ((library.selectedTab == 'liked' ||
                  library.selectedTab == 'recent') &&
              playableItems.isNotEmpty) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => onPlayAll(playableItems),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFD0BCFF),
                  foregroundColor: const Color(0xFF3C0091),
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: Text(
                  'Play All (${playableItems.length})',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: const Color(0xFF3C0091),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            LibrarySongTile(
              item: items[i],
              onTap: () => onOpenItem(items[i], items),
              onToggleLike: items[i].isPlayableTrack
                  ? () => onToggleLike(items[i])
                  : null,
              onQueueTap: items[i].isPlayableTrack
                  ? () => onQueueItem(items[i])
                  : null,
              onRemoveTap:
                  (items[i].category == 'album' ||
                      items[i].category == 'artist')
                  ? () => onRemoveItem(items[i])
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _LibraryGridCard extends StatelessWidget {
  const _LibraryGridCard({
    required this.item,
    required this.index,
    required this.onTap,
  });

  final LibraryItemModel item;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final badgeBg = isDark
        ? const Color(0xFF0D0D16).withValues(alpha: 0.85)
        : theme.colorScheme.surface.withValues(alpha: 0.90);

    final badgeText = _badgeLabel(item);
    final badgeColor = _badgeColor(item);

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (item.artworkUrl != null && item.artworkUrl!.isNotEmpty)
                    Image.network(
                      item.artworkUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _GridCoverFallback(
                        index: index,
                        category: item.category,
                      ),
                    )
                  else
                    _GridCoverFallback(index: index, category: item.category),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        badgeText,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: badgeColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFD0BCFF),
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        size: 20,
                        color: Color(0xFF3C0091),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle.isNotEmpty
                        ? item.subtitle
                        : '${item.trackCount} tracks',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: badgeColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          item.formattedDuration.isNotEmpty
                              ? item.formattedDuration
                              : item.category.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: badgeColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _badgeLabel(LibraryItemModel item) {
    if (item.isAiGenerated || item.isAiSynthesized) return 'AI Curated';
    switch (item.category) {
      case 'playlist':
        return 'Playlist';
      case 'album':
        return 'Album';
      case 'artist':
        return 'Artist';
      default:
        return 'Liked';
    }
  }

  static Color _badgeColor(LibraryItemModel item) {
    if (item.isAiGenerated || item.isAiSynthesized) {
      return const Color(0xFFD0BCFF);
    }
    switch (item.category) {
      case 'album':
        return const Color(0xFFADC6FF);
      case 'artist':
        return const Color(0xFF4AE176);
      default:
        return const Color(0xFFD0BCFF);
    }
  }
}

class _GridCoverFallback extends StatelessWidget {
  const _GridCoverFallback({required this.index, required this.category});

  final int index;
  final String category;

  @override
  Widget build(BuildContext context) {
    const palettes = <List<Color>>[
      <Color>[Color(0xFF4C1D95), Color(0xFF13121C)],
      <Color>[Color(0xFF1E3A8A), Color(0xFF13121C)],
      <Color>[Color(0xFF065F46), Color(0xFF13121C)],
      <Color>[Color(0xFF581C87), Color(0xFF1E293B)],
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palettes[index % palettes.length],
        ),
      ),
      child: Center(
        child: Icon(
          category == 'album'
              ? Icons.album_outlined
              : (category == 'artist'
                    ? Icons.person_outline_rounded
                    : Icons.queue_music_rounded),
          size: 36,
          color: const Color(0xFFE9DDFF).withValues(alpha: 0.8),
        ),
      ),
    );
  }
}

class LibrarySyncSummaryCard extends StatelessWidget {
  const LibrarySyncSummaryCard({
    super.key,required this.counts});

  final LibraryCountsModel counts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final trackBg = isDark ? const Color(0xFF34343E) : AppColors.borderLight;

    final total = math.max(1, counts.totalSaved);
    final playlistFlex = math.max(
      1,
      ((counts.playlists / total) * 100).round(),
    );
    final likedFlex = math.max(1, ((counts.likedTracks / total) * 100).round());
    final otherFlex = math.max(
      1,
      (((counts.savedAlbums + counts.followedArtists) / total) * 100).round(),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_done_outlined,
                      size: 16,
                      color: Color(0xFF4AE176),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Personal Library Synchronized',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${counts.totalSaved} Items',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
            child: SizedBox(
              height: 6,
              child: counts.totalSaved == 0
                  ? ColoredBox(color: trackBg)
                  : Row(
                      children: [
                        Expanded(
                          flex: playlistFlex,
                          child: const ColoredBox(color: Color(0xFFD0BCFF)),
                        ),
                        Expanded(
                          flex: likedFlex,
                          child: const ColoredBox(color: Color(0xFFADC6FF)),
                        ),
                        Expanded(
                          flex: otherFlex,
                          child: const ColoredBox(color: Color(0xFF4AE176)),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _LegendDot(
                color: const Color(0xFFD0BCFF),
                label: 'Playlists (${counts.playlists})',
              ),
              _LegendDot(
                color: const Color(0xFFADC6FF),
                label: 'Liked (${counts.likedTracks})',
              ),
              _LegendDot(
                color: const Color(0xFF4AE176),
                label:
                    'Albums & Artists (${counts.savedAlbums + counts.followedArtists})',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: 10,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class LibraryViewToggleButton extends StatelessWidget {
  const LibraryViewToggleButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: active
          ? (isDark ? const Color(0xFF292933) : AppColors.surfaceLight)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        padding: EdgeInsets.zero,
        icon: Icon(
          icon,
          size: 18,
          color: active
              ? const Color(0xFFD0BCFF)
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class LibraryLoadingSkeleton extends StatelessWidget {
  const LibraryLoadingSkeleton({
    super.key,required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    return Padding(
      padding: const EdgeInsets.all(AppDimensions.md),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 124,
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  height: 124,
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.md),
          Container(
            height: 150,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
          ),
        ],
      ),
    );
  }
}

class LocalMusicEntryCard extends StatelessWidget {
  const LocalMusicEntryCard({
    super.key,
    required this.localCount,
    required this.isDark,
    required this.onOpenLocalMusic,
  });

  final int localCount;
  final bool isDark;
  final VoidCallback onOpenLocalMusic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    final borderColor = isDark ? const Color(0xFF28283F) : AppColors.borderLight;

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        key: const Key('library_local_music_card'),
        onTap: onOpenLocalMusic,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFADC6FF).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.smartphone_rounded,
                  size: 22,
                  color: Color(0xFFADC6FF),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Local Music',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFADC6FF).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusFull,
                            ),
                          ),
                          child: Text(
                            'ON DEVICE',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFFADC6FF),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      localCount == 0
                          ? 'Import MP3, M4A, WAV, FLAC, OGG & OPUS files'
                          : '$localCount imported ${localCount == 1 ? 'song' : 'songs'} • Stored on device',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
