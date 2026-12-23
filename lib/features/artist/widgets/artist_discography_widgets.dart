import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/artist_model.dart';

class DiscographyArtistHeader extends StatelessWidget {
  const DiscographyArtistHeader({
    super.key,
    required this.payload,
    required this.isDark,
    required this.showSearchBar,
    required this.onToggleSearch,
  });

  final ArtistDiscographyPayload payload;
  final bool isDark;
  final bool showSearchBar;
  final VoidCallback onToggleSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final artist = payload.artist;
    final counts = payload.counts;
    final releaseWord = counts.all == 1 ? 'Release' : 'Releases';
    final trackWord = counts.totalTracks == 1 ? 'Track' : 'Tracks';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.md,
        AppDimensions.md,
        AppDimensions.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (artist.verified) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD0BCFF).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                  ),
                  child: Text(
                    'VERIFIED ARTIST',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFFD0BCFF),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  'CATALOG ARCHIVE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF4AE176),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              Material(
                color: showSearchBar
                    ? const Color(0xFFA078FF)
                    : (isDark ? const Color(0xFF1F1F28) : AppColors.cardLight),
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Search discography',
                  onPressed: onToggleSearch,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: showSearchBar
                        ? const Color(0xFF13121C)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  artist.name.isNotEmpty ? artist.name : 'Artist',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '/ Discography',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${counts.all} $releaseWord • ${counts.totalTracks} $trackWord',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class CatalogTimelineCard extends StatelessWidget {
  const CatalogTimelineCard({
    super.key,
    required this.eras,
    required this.isChronological,
    required this.isDark,
    required this.onBrowseChronologically,
  });

  final List<DiscographyEraSummary> eras;
  final bool isChronological;
  final bool isDark;
  final VoidCallback onBrowseChronologically;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayedEras = eras.length <= 3
        ? eras
        : <DiscographyEraSummary>[
            eras.first,
            eras[eras.length ~/ 2],
            eras.last,
          ];

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF34343E).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF34343E)
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.timeline_rounded,
                  size: 18,
                  color: Color(0xFFD0BCFF),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Catalog Progression',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'RELEASE TIMELINE',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 10,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF34343E)
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: Text(
                  '${eras.length} Years',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 44,
            child: CustomPaint(painter: _EraTimelinePainter(eras: eras)),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < displayedEras.length; i++)
                Expanded(
                  child: Column(
                    crossAxisAlignment: i == 0
                        ? CrossAxisAlignment.start
                        : (i == displayedEras.length - 1
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.center),
                    children: [
                      Text(
                        '${displayedEras[i].year}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: i == 0
                              ? const Color(0xFFADC6FF)
                              : (i == displayedEras.length - 1
                                    ? const Color(0xFFD0BCFF)
                                    : const Color(0xFF4AE176)),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        displayedEras[i].primaryGenre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: isChronological ? null : onBrowseChronologically,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD0BCFF),
              foregroundColor: const Color(0xFF3C0091),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
            ),
            icon: const Icon(Icons.history_rounded, size: 18),
            label: Text(
              isChronological
                  ? 'Viewing Chronologically'
                  : 'Browse Chronologically',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: const Color(0xFF3C0091),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EraTimelinePainter extends CustomPainter {
  const _EraTimelinePainter({required this.eras});

  final List<DiscographyEraSummary> eras;

  @override
  void paint(Canvas canvas, Size size) {
    if (eras.isEmpty) return;
    final maxCount = eras
        .map((e) => e.releaseCount)
        .fold<int>(1, math.max)
        .toDouble();
    final points = <Offset>[];
    final stepX = eras.length == 1
        ? size.width / 2
        : (size.width - 16) / (eras.length - 1);

    for (var i = 0; i < eras.length; i++) {
      final x = eras.length == 1 ? size.width / 2 : 8 + stepX * i;
      final normalized = (eras[i].releaseCount / maxCount).clamp(0.15, 1.0);
      final y = size.height - 8 - normalized * (size.height - 16);
      points.add(Offset(x, y));
    }

    if (points.length >= 2) {
      final strokePath = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        final prev = points[i - 1];
        final curr = points[i];
        final midX = (prev.dx + curr.dx) / 2;
        strokePath.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
      }

      final fillPath = Path.from(strokePath)
        ..lineTo(points.last.dx, size.height)
        ..lineTo(points.first.dx, size.height)
        ..close();

      canvas.drawPath(
        fillPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              const Color(0xFFD0BCFF).withValues(alpha: 0.25),
              const Color(0xFFD0BCFF).withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );

      canvas.drawPath(
        strokePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..shader = const LinearGradient(
            colors: <Color>[
              Color(0xFFADC6FF),
              Color(0xFF4AE176),
              Color(0xFFD0BCFF),
            ],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );
    }

    for (var i = 0; i < points.length; i++) {
      final dotColor = i == 0
          ? const Color(0xFFADC6FF)
          : (i == points.length - 1
                ? const Color(0xFFD0BCFF)
                : const Color(0xFF4AE176));
      canvas.drawCircle(points[i], 4, Paint()..color = dotColor);
    }
  }

  @override
  bool shouldRepaint(covariant _EraTimelinePainter oldDelegate) =>
      oldDelegate.eras != eras;
}

class DiscographyFilterRibbon extends StatelessWidget {
  const DiscographyFilterRibbon({
    super.key,
    required this.counts,
    required this.activeFilter,
    required this.onSelectFilter,
  });

  final DiscographyCounts counts;
  final String activeFilter;
  final ValueChanged<String> onSelectFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final items = <({String id, String label, int count})>[
      (id: 'all', label: 'All', count: counts.all),
      (id: 'albums', label: 'Albums', count: counts.albums),
      (id: 'singles_eps', label: 'EPs & Singles', count: counts.singlesEps),
      if (counts.compilations > 0)
        (id: 'compilations', label: 'Compilations', count: counts.compilations),
    ];

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final item = items[index];
          final selected = activeFilter == item.id;
          return InkWell(
            onTap: () => onSelectFilter(item.id),
            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFFD0BCFF)
                    : (isDark ? const Color(0xFF292933) : AppColors.cardLight),
                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
              ),
              child: Center(
                child: Text(
                  '${item.label} (${item.count})',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected
                        ? const Color(0xFF3C0091)
                        : theme.colorScheme.onSurface,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class YearGroupedReleasesFeed extends StatelessWidget {
  const YearGroupedReleasesFeed({
    super.key,
    required this.releases,
    required this.isGridView,
    required this.isDark,
    required this.highlightFirst,
    required this.onOpenRelease,
    required this.onToggleSave,
  });

  final List<DiscographyReleaseItem> releases;
  final bool isGridView;
  final bool isDark;
  final bool highlightFirst;
  final ValueChanged<DiscographyReleaseItem> onOpenRelease;
  final ValueChanged<DiscographyReleaseItem> onToggleSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = <({int? year, List<DiscographyReleaseItem> items})>[];
    for (final release in releases) {
      if (groups.isEmpty || groups.last.year != release.album.releaseYear) {
        groups.add((
          year: release.album.releaseYear,
          items: <DiscographyReleaseItem>[release],
        ));
      } else {
        groups.last.items.add(release);
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var g = 0; g < groups.length; g++) ...[
            if (g > 0) const SizedBox(height: AppDimensions.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      groups[g].year != null ? '${groups[g].year}' : 'Releases',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (g == 0 && highlightFirst) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFFD0BCFF),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  '${groups[g].items.length} '
                  '${groups[g].items.length == 1 ? 'WORK' : 'WORKS'}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.sm),
            if (!isGridView)
              Column(
                children: [
                  for (var i = 0; i < groups[g].items.length; i++) ...[
                    _ReleaseListTile(
                      release: groups[g].items[i],
                      isDark: isDark,
                      onTap: () => onOpenRelease(groups[g].items[i]),
                      onToggleSave: () => onToggleSave(groups[g].items[i]),
                    ),
                    if (i < groups[g].items.length - 1)
                      const SizedBox(height: 8),
                  ],
                ],
              )
            else ...[
              if (g == 0 && highlightFirst && groups[g].items.isNotEmpty) ...[
                _FeaturedReleaseCard(
                  release: groups[g].items.first,
                  isDark: isDark,
                  onTap: () => onOpenRelease(groups[g].items.first),
                  onToggleSave: () => onToggleSave(groups[g].items.first),
                ),
                if (groups[g].items.length > 1) ...[
                  const SizedBox(height: 12),
                  _ReleaseGridSection(
                    releases: groups[g].items.sublist(1),
                    isDark: isDark,
                    onOpenRelease: onOpenRelease,
                    onToggleSave: onToggleSave,
                  ),
                ],
              ] else
                _ReleaseGridSection(
                  releases: groups[g].items,
                  isDark: isDark,
                  onOpenRelease: onOpenRelease,
                  onToggleSave: onToggleSave,
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class FlatReleasesFeed extends StatelessWidget {
  const FlatReleasesFeed({
    super.key,
    required this.releases,
    required this.isGridView,
    required this.isDark,
    required this.onOpenRelease,
    required this.onToggleSave,
  });

  final List<DiscographyReleaseItem> releases;
  final bool isGridView;
  final bool isDark;
  final ValueChanged<DiscographyReleaseItem> onOpenRelease;
  final ValueChanged<DiscographyReleaseItem> onToggleSave;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: isGridView
          ? _ReleaseGridSection(
              releases: releases,
              isDark: isDark,
              onOpenRelease: onOpenRelease,
              onToggleSave: onToggleSave,
            )
          : Column(
              children: [
                for (var i = 0; i < releases.length; i++) ...[
                  _ReleaseListTile(
                    release: releases[i],
                    isDark: isDark,
                    onTap: () => onOpenRelease(releases[i]),
                    onToggleSave: () => onToggleSave(releases[i]),
                  ),
                  if (i < releases.length - 1) const SizedBox(height: 8),
                ],
              ],
            ),
    );
  }
}

class _ReleaseGridSection extends StatelessWidget {
  const _ReleaseGridSection({
    required this.releases,
    required this.isDark,
    required this.onOpenRelease,
    required this.onToggleSave,
  });

  final List<DiscographyReleaseItem> releases;
  final bool isDark;
  final ValueChanged<DiscographyReleaseItem> onOpenRelease;
  final ValueChanged<DiscographyReleaseItem> onToggleSave;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: releases.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.72,
      ),
      itemBuilder: (context, index) {
        final release = releases[index];
        return _ReleaseGridCard(
          release: release,
          isDark: isDark,
          onTap: () => onOpenRelease(release),
          onToggleSave: () => onToggleSave(release),
        );
      },
    );
  }
}

class _FeaturedReleaseCard extends StatelessWidget {
  const _FeaturedReleaseCard({
    required this.release,
    required this.isDark,
    required this.onTap,
    required this.onToggleSave,
  });

  final DiscographyReleaseItem release;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final album = release.album;
    final trackCount = release.resolvedTrackCount;
    final trackSummary = '$trackCount ${trackCount == 1 ? 'Track' : 'Tracks'}';

    return Material(
      color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 112,
                  height: 112,
                  child: _ReleaseCover(coverUrl: album.coverUrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFA078FF)
                                .withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusFull,
                            ),
                          ),
                          child: Text(
                            release.displayReleaseType,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFFD0BCFF),
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (album.releaseYear != null)
                          Text(
                            '${album.releaseYear}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      album.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      <String>[
                        trackSummary,
                        if (album.genres.isNotEmpty) album.genres.first,
                      ].join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        IconButton(
                          tooltip: release.isSaved
                              ? 'Remove from Saved Albums'
                              : 'Save album',
                          onPressed: onToggleSave,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: Icon(
                            release.isSaved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_add_outlined,
                            size: 20,
                            color: release.isSaved
                                ? const Color(0xFFD0BCFF)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: const BoxDecoration(
                            color: Color(0xFFD0BCFF),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            size: 20,
                            color: Color(0xFF3C0091),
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
      ),
    );
  }
}

class _ReleaseGridCard extends StatelessWidget {
  const _ReleaseGridCard({
    required this.release,
    required this.isDark,
    required this.onTap,
    required this.onToggleSave,
  });

  final DiscographyReleaseItem release;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final album = release.album;
    final trackCount = release.resolvedTrackCount;
    final eyebrow = <String>[
      release.displayReleaseType,
      if (album.releaseYear != null) '${album.releaseYear}',
    ].join(' • ');

    return Material(
      color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: _ReleaseCover(coverUrl: album.coverUrl),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Material(
                        color: const Color(0xFF0D0D16).withValues(alpha: 0.72),
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: release.isSaved
                              ? 'Remove from Saved Albums'
                              : 'Save album',
                          onPressed: onToggleSave,
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          icon: Icon(
                            release.isSaved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_add_outlined,
                            size: 16,
                            color: release.isSaved
                                ? const Color(0xFFD0BCFF)
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                eyebrow,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: const Color(0xFFD0BCFF),
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                album.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$trackCount ${trackCount == 1 ? 'Track' : 'Tracks'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReleaseListTile extends StatelessWidget {
  const _ReleaseListTile({
    required this.release,
    required this.isDark,
    required this.onTap,
    required this.onToggleSave,
  });

  final DiscographyReleaseItem release;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final album = release.album;
    final trackCount = release.resolvedTrackCount;
    final eyebrow = <String>[
      release.displayReleaseType,
      if (album.releaseYear != null) '${album.releaseYear}',
    ].join(' • ');

    return Material(
      color: isDark ? const Color(0xFF292933) : AppColors.cardLight,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 58,
                  height: 58,
                  child: _ReleaseCover(coverUrl: album.coverUrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      eyebrow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFFD0BCFF),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      album.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      <String>[
                        '$trackCount ${trackCount == 1 ? 'Track' : 'Tracks'}',
                        if (album.genres.isNotEmpty) album.genres.first,
                      ].join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: release.isSaved
                    ? 'Remove from Saved Albums'
                    : 'Save album',
                onPressed: onToggleSave,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  release.isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_add_outlined,
                  size: 19,
                  color: release.isSaved
                      ? const Color(0xFFD0BCFF)
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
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

class _ReleaseCover extends StatelessWidget {
  const _ReleaseCover({this.coverUrl});

  final String? coverUrl;

  @override
  Widget build(BuildContext context) {
    const fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF4C1D95), Color(0xFF0E7490)],
        ),
      ),
      child: Center(
        child: Icon(Icons.album_rounded, size: 32, color: Color(0xFFE9DDFF)),
      ),
    );

    if (coverUrl == null || coverUrl!.isEmpty) return fallback;
    return Image.network(
      coverUrl!,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class DiscographyLayoutToggleBtn extends StatelessWidget {
  const DiscographyLayoutToggleBtn({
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
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: active ? const Color(0xFF34343E) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(
            icon,
            size: 18,
            color: active
                ? const Color(0xFFD0BCFF)
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class DiscographyLoadingSkeleton extends StatelessWidget {
  const DiscographyLoadingSkeleton({
    super.key,required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    return ListView(
      padding: const EdgeInsets.all(AppDimensions.md),
      children: [
        Container(height: 14, width: 120, color: surface),
        const SizedBox(height: 10),
        Container(height: 28, width: 220, color: surface),
        const SizedBox(height: 18),
        Container(
          height: 140,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        const SizedBox(height: 18),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 4,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.72,
          ),
          itemBuilder: (_, _) => Container(
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }
}
