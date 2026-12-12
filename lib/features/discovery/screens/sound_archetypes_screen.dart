import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_widget.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../music_player/models/track_model.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../music_player/widgets/mini_player.dart';
import '../models/sound_archetype_model.dart';
import '../providers/discovery_provider.dart';
import '../widgets/archetype_card.dart';

/// Cadence AI Sound Archetypes screen (SRS Screen 35, FR-DISC-01, FR-DISC-02,
/// BR-014, US-12) styled after Stitch `cadence_ai_social_sonic_sync` and backed
/// by `GET /api/v1/discovery/archetypes` + `PATCH /api/v1/users/me/preferences`.
class SoundArchetypesScreen extends StatefulWidget {
  const SoundArchetypesScreen({super.key, this.provider});

  /// Optional provider override for tests or custom route-level injection.
  final DiscoveryProvider? provider;

  @override
  State<SoundArchetypesScreen> createState() => _SoundArchetypesScreenState();
}

class _SoundArchetypesScreenState extends State<SoundArchetypesScreen> {
  DiscoveryProvider? _ownedProvider;
  DiscoveryProvider? _activeProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_activeProvider != null) return;

    final inherited = _maybeRead<DiscoveryProvider>(context);
    if (widget.provider != null) {
      _activeProvider = widget.provider;
    } else if (inherited != null) {
      _activeProvider = inherited;
    } else {
      final auth = _maybeRead<AuthProvider>(context);
      _ownedProvider = DiscoveryProvider(readAccessToken: auth?.getAccessToken);
      _activeProvider = _ownedProvider;
    }

    final provider = _activeProvider!;
    if (!provider.hasLoadedArchetypes && !provider.isLoadingArchetypes) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          provider.loadSoundArchetypes();
        }
      });
    }
  }

  @override
  void dispose() {
    _ownedProvider?.dispose();
    super.dispose();
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _playArchetypeTracks(
    DiscoveryProvider discovery,
    SoundArchetypeItem archetype,
  ) async {
    final tracks = archetype.previewTracks;
    if (tracks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No playable catalog tracks found yet for ${archetype.name}.',
          ),
        ),
      );
      return;
    }
    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);
    if (queue != null) {
      queue.setQueue(tracks, initialIndex: 0);
    }
    if (player != null) {
      await player.playTrack(tracks.first);
    }
    discovery.recordTrackPlay(tracks.first.id);
  }

  Future<void> _playSelectedMix(DiscoveryProvider discovery) async {
    final pool = <TrackModel>[];
    final seen = <String>{};
    final selectedItems = discovery.archetypes
        .where((a) => discovery.selectedArchetypeIds.contains(a.id))
        .toList(growable: false);
    final source = selectedItems.isNotEmpty
        ? selectedItems
        : (discovery.focusedArchetype != null
              ? <SoundArchetypeItem>[discovery.focusedArchetype!]
              : discovery.archetypes);

    for (final item in source) {
      for (final track in item.previewTracks) {
        if (seen.add(track.id)) {
          pool.add(track);
        }
      }
    }

    if (pool.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No catalog tracks available to play for this mix yet.',
          ),
        ),
      );
      return;
    }

    final player = _maybeRead<PlayerProvider>(context);
    final queue = _maybeRead<QueueProvider>(context);
    if (queue != null) {
      queue.setQueue(pool, initialIndex: 0);
    }
    if (player != null) {
      await player.playTrack(pool.first);
    }
    discovery.recordTrackPlay(pool.first.id);
  }

  Future<void> _handleSavePreferences(DiscoveryProvider discovery) async {
    final token = await discovery.readAccessToken?.call();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Sign in to save your Sound Archetypes to your profile.',
          ),
          action: SnackBarAction(
            label: 'Sign In',
            onPressed: () => Navigator.of(context).pushNamed(RouteNames.signIn),
          ),
        ),
      );
      return;
    }

    final saved = await discovery.saveSelectedArchetypes();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Sound Archetype preferences saved to your profile.'
              : 'Unable to save Sound Archetypes right now.',
        ),
      ),
    );
  }

  void _openRecommendationsForArchetype(SoundArchetypeItem item) {
    Navigator.of(context)
        .pushNamed(RouteNames.recommendations, arguments: item.genreKey);
  }

  @override
  Widget build(BuildContext context) {
    final provider = _activeProvider!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasColor = isDark
        ? const Color(0xFF13121C)
        : theme.scaffoldBackgroundColor;
    final barColor = isDark
        ? const Color(0xFF13121C)
        : theme.colorScheme.surface;
    final player = _maybeRead<PlayerProvider>(context);

    return ChangeNotifierProvider<DiscoveryProvider>.value(
      value: provider,
      child: Scaffold(
        backgroundColor: canvasColor,
        appBar: AppBar(
          backgroundColor: barColor,
          title: Text(
            'Sound Archetypes',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'More Options',
              onSelected: (value) {
                switch (value) {
                  case 'radar':
                    Navigator.of(context).pushNamed(RouteNames.discoveryRadar);
                    return;
                  case 'recommendations':
                    Navigator.of(context).pushNamed(RouteNames.recommendations);
                    return;
                  case 'reset':
                    provider.resetArchetypeSelection();
                    return;
                  case 'refresh':
                    provider.loadSoundArchetypes();
                    return;
                }
              },
              itemBuilder: (_) => const <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'radar',
                  child: Text('Open Discovery Radar'),
                ),
                PopupMenuItem<String>(
                  value: 'recommendations',
                  child: Text('Personalized Recommendations'),
                ),
                PopupMenuItem<String>(
                  value: 'reset',
                  child: Text('Reset Unsaved Selection'),
                ),
                PopupMenuItem<String>(
                  value: 'refresh',
                  child: Text('Refresh Catalog'),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: AppDimensions.md),
              child: InkWell(
                onTap: () =>
                    Navigator.of(context).pushNamed(RouteNames.profile),
                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFD0BCFF),
                  ),
                  child: const Icon(
                    Icons.person_outline_rounded,
                    size: 18,
                    color: Color(0xFF3C0091),
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: player == null
            ? null
            : Consumer<PlayerProvider>(
                builder: (context, activePlayer, _) {
                  final track = activePlayer.state.currentTrack;
                  if (track == null) return const SizedBox.shrink();
                  return SafeArea(
                    top: false,
                    child: MiniPlayer(
                      title: track.title,
                      artistName: track.artistName,
                      onTap: () =>
                          Navigator.of(context)
                              .pushNamed(RouteNames.fullPlayer),
                      onPlayPause: () {
                        if (activePlayer.state.status.isActive) {
                          activePlayer.pause();
                        } else {
                          activePlayer.playTrack(track);
                        }
                      },
                    ),
                  );
                },
              ),
        body: SafeArea(
          child: Consumer<DiscoveryProvider>(
            builder: (context, discovery, _) {
              return RefreshIndicator(
                color: const Color(0xFFA078FF),
                onRefresh: () => discovery.loadSoundArchetypes(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    AppDimensions.md,
                    AppDimensions.sm,
                    AppDimensions.md,
                    120,
                  ),
                  children: [
                    // Loading / Error / Empty / Full Stitch Archetypes Flow
                    if (discovery.isLoadingArchetypes &&
                        discovery.archetypes.isEmpty)
                      _ArchetypesLoadingSkeleton(isDark: isDark)
                    else if (discovery.archetypesFailure != null &&
                        discovery.archetypes.isEmpty)
                      AppErrorWidget(
                        message: discovery.archetypesSessionExpired
                            ? 'Your session expired. Sign in again to manage '
                                  'your Sound Archetypes.'
                            : discovery.archetypesFailure!.message,
                        onRetry: discovery.archetypesSessionExpired
                            ? () =>
                                  Navigator.of(context)
                                      .pushNamed(RouteNames.signIn)
                            : () => discovery.loadSoundArchetypes(),
                      )
                    else if (discovery.archetypes.isEmpty)
                      AppEmptyState(
                        icon: Icons.radar_outlined,
                        title:
                            'No sound archetypes match "${discovery.selectedArchetypeTag}"',
                        subtitle:
                            'Switch to All tags to browse every documented '
                            'Cadence AI sound archetype.',
                        action: ElevatedButton(
                          onPressed: () => discovery.selectArchetypeTag('All'),
                          child: const Text('Show All Archetypes'),
                        ),
                      )
                    else ...[
                      // 1. Hero Active Archetype Profile Card
                      if (discovery.focusedArchetype != null) ...[
                        _ActiveArchetypeHeroCard(
                          archetype: discovery.focusedArchetype!,
                          selectedCount: discovery.selectedArchetypeIds.length,
                          totalCatalogTracks: discovery.archetypeCatalogTotal,
                          hasUnsavedChanges:
                              discovery.hasUnsavedArchetypeChanges,
                          isSaving: discovery.isSavingArchetypes,
                          onPlayMix: () => _playSelectedMix(discovery),
                          onPlayPreviewTrack: () => _playArchetypeTracks(
                            discovery,
                            discovery.focusedArchetype!,
                          ),
                          onSavePreferences: () =>
                              _handleSavePreferences(discovery),
                          onOpenRadar: () =>
                              Navigator.of(context)
                                  .pushNamed(RouteNames.discoveryRadar),
                          onReset: discovery.hasUnsavedArchetypeChanges
                              ? discovery.resetArchetypeSelection
                              : null,
                        ),
                        const SizedBox(height: AppDimensions.lg),
                      ],

                      // 2. Horizontal Sonic Archetype DNA Cards Tray
                      _SonicArchetypeDnaTray(
                        archetypes: discovery.archetypes,
                        focusedId: discovery.focusedArchetype?.id,
                        selectedIds: discovery.selectedArchetypeIds,
                        onFocus: (item) => discovery.focusArchetype(item.id),
                        onToggleSelect: (item) =>
                            discovery.toggleArchetypeSelection(item.id),
                        onPlay: (item) => _playArchetypeTracks(discovery, item),
                        onOpenRecommendations: () =>
                            Navigator.of(context)
                                .pushNamed(RouteNames.recommendations),
                      ),
                      const SizedBox(height: AppDimensions.md),

                      // 3. Live Archetype Tag Filter Strip
                      _ArchetypeTagFilterStrip(
                        tags: discovery.archetypeTags,
                        selectedTag: discovery.selectedArchetypeTag,
                        onSelectTag: discovery.selectArchetypeTag,
                      ),
                      const SizedBox(height: AppDimensions.lg),

                      // 4. Browse & Select Sound Archetypes List
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Explore Sound Archetypes',
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Select archetypes to shape recommendations '
                                  '& radar clusters',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (discovery.hasUnsavedArchetypeChanges)
                            TextButton(
                              onPressed: discovery.isSavingArchetypes
                                  ? null
                                  : () => _handleSavePreferences(discovery),
                              child: const Text('Save'),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppDimensions.sm + 4),
                      for (var i = 0; i < discovery.archetypes.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        Builder(
                          builder: (context) {
                            final item = discovery.archetypes[i];
                            final isSelected = discovery.selectedArchetypeIds
                                .contains(item.id);
                            return ArchetypeCard(
                              key: ValueKey<String>(
                                'archetype_card_${item.id}',
                              ),
                              title: item.name,
                              subtitle: item.archetypeTitle,
                              eyebrow: item.eyebrow,
                              description: item.description,
                              tags: item.tags,
                              accent: item.accent,
                              iconKey: item.iconKey,
                              trackCount: item.trackCount,
                              averageBpm: item.averageBpm,
                              matchReason: item.matchReason,
                              isSelected: isSelected,
                              isFocused:
                                  discovery.focusedArchetype?.id == item.id,
                              onTap: () => discovery.focusArchetype(item.id),
                              onToggleSelect: () =>
                                  discovery.toggleArchetypeSelection(item.id),
                              onPreview: item.previewTracks.isNotEmpty
                                  ? () => _playArchetypeTracks(discovery, item)
                                  : null,
                              onExplore: () =>
                                  _openRecommendationsForArchetype(item),
                            );
                          },
                        ),
                      ],
                      const SizedBox(height: AppDimensions.lg),

                      // 5. Acoustic Equilibrium & Preference Profile Card
                      _ArchetypeEquilibriumCard(
                        equilibrium: discovery.archetypeEquilibrium,
                        selectedArchetypes: discovery.archetypes
                            .where(
                              (a) =>
                                  discovery.selectedArchetypeIds.contains(a.id),
                            )
                            .toList(growable: false),
                        hasUnsavedChanges: discovery.hasUnsavedArchetypeChanges,
                        isSaving: discovery.isSavingArchetypes,
                        onSavePreferences: () =>
                            _handleSavePreferences(discovery),
                        onOpenRadar: () =>
                            Navigator.of(context)
                                .pushNamed(RouteNames.discoveryRadar),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ActiveArchetypeHeroCard extends StatelessWidget {
  const _ActiveArchetypeHeroCard({
    required this.archetype,
    required this.selectedCount,
    required this.totalCatalogTracks,
    required this.hasUnsavedChanges,
    required this.isSaving,
    required this.onPlayMix,
    required this.onPlayPreviewTrack,
    required this.onSavePreferences,
    required this.onOpenRadar,
    this.onReset,
  });

  final SoundArchetypeItem archetype;
  final int selectedCount;
  final int totalCatalogTracks;
  final bool hasUnsavedChanges;
  final bool isSaving;
  final VoidCallback onPlayMix;
  final VoidCallback onPlayPreviewTrack;
  final VoidCallback onSavePreferences;
  final VoidCallback onOpenRadar;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF292933) : AppColors.cardLight;
    final innerBg = isDark ? const Color(0xFF1B1B24) : AppColors.surfaceLight;
    final pillBg = isDark
        ? const Color(0xFF0D0D16).withValues(alpha: 0.85)
        : theme.colorScheme.surface;
    final btnBg = isDark ? const Color(0xFF1F1F28) : AppColors.surfaceLight;
    final borderColor = isDark
        ? const Color(0xFF28283F)
        : AppColors.borderLight;

    final previewTrack = archetype.previewTracks.isNotEmpty
        ? archetype.previewTracks.first
        : null;

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Status Pill & Catalog Metric
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF4AE176),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          selectedCount > 0
                              ? '$selectedCount ARCHETYPES SELECTED'
                              : 'ARCHETYPE EXPLORER',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFF4AE176),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.sensors_rounded,
                    size: 14,
                    color: Color(0xFF4AE176),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$totalCatalogTracks Catalog Tracks',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Active Archetype Headline & Eyebrow
          Text(
            archetype.archetypeTitle,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${archetype.name} • ${archetype.matchReason}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: const Color(0xFFD0BCFF),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),

          // Embedded Catalog Track Preview Tile
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: innerBg,
              borderRadius: BorderRadius.circular(AppDimensions.radiusSm + 2),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusSm,
                        ),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: <Color>[Color(0xFF4C1D95), Color(0xFF0E7490)],
                        ),
                      ),
                      child: const Icon(
                        Icons.graphic_eq_rounded,
                        color: Color(0xFFE9DDFF),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            previewTrack?.title ??
                                '${archetype.name} Curated Profile',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            previewTrack != null
                                ? '${previewTrack.artistName} • '
                                      '${archetype.trackCount} matched'
                                : archetype.description,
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
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: Material(
                        color: const Color(0xFFD0BCFF),
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: 'Play ${archetype.name} preview',
                          onPressed: onPlayPreviewTrack,
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.equalizer_rounded,
                            color: Color(0xFF3C0091),
                            size: 21,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (archetype.tags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final tag in archetype.tags.take(3))
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  tag,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (archetype.averageBpm != null)
                        Text(
                          '${archetype.averageBpm} BPM avg',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFF4AE176),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Action Controls Row (matching Stitch 2-column grid feel)
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: onPlayMix,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD0BCFF),
                      foregroundColor: const Color(0xFF3C0091),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 20),
                    label: Text(
                      'Play Archetype Mix',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: const Color(0xFF3C0091),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 46,
                height: 46,
                child: Material(
                  color: hasUnsavedChanges ? const Color(0xFFA078FF) : btnBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  child: IconButton(
                    tooltip: 'Save Archetype Preferences',
                    onPressed: isSaving ? null : onSavePreferences,
                    icon: isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            hasUnsavedChanges
                                ? Icons.bookmark_add_rounded
                                : Icons.bookmark_added_outlined,
                            size: 20,
                            color: hasUnsavedChanges
                                ? const Color(0xFF3C0091)
                                : theme.colorScheme.onSurface,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 46,
                height: 46,
                child: Material(
                  color: btnBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  child: IconButton(
                    tooltip: 'Open Discovery Radar',
                    onPressed: onOpenRadar,
                    icon: const Icon(Icons.radar_rounded, size: 20),
                  ),
                ),
              ),
              if (onReset != null) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 46,
                  height: 46,
                  child: Material(
                    color: const Color(0xFF93000A).withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: IconButton(
                      tooltip: 'Reset Unsaved Selection',
                      onPressed: onReset,
                      icon: const Icon(
                        Icons.restart_alt_rounded,
                        size: 20,
                        color: Color(0xFFFFB4AB),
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

class _SonicArchetypeDnaTray extends StatelessWidget {
  const _SonicArchetypeDnaTray({
    required this.archetypes,
    required this.focusedId,
    required this.selectedIds,
    required this.onFocus,
    required this.onToggleSelect,
    required this.onPlay,
    required this.onOpenRecommendations,
  });

  final List<SoundArchetypeItem> archetypes;
  final String? focusedId;
  final Set<String> selectedIds;
  final ValueChanged<SoundArchetypeItem> onFocus;
  final ValueChanged<SoundArchetypeItem> onToggleSelect;
  final ValueChanged<SoundArchetypeItem> onPlay;
  final VoidCallback onOpenRecommendations;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sonic Archetype Cards',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tap a DNA card to inspect or add to your taste profile',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: onOpenRecommendations,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.chevron_right_rounded, size: 16),
              label: const Text('For You'),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.sm + 2),
        SizedBox(
          height: 266,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: archetypes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final item = archetypes[index];
              final isSelected = selectedIds.contains(item.id);
              final isFocused = focusedId == item.id;
              final accent = _accentColor(item.accent);
              final topBg = isDark
                  ? const Color(0xFF292933)
                  : AppColors.cardLight;
              final botBg = isDark
                  ? const Color(0xFF1B1B24)
                  : AppColors.surfaceLight;

              return SizedBox(
                width: 272,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onFocus(item),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[topBg, botBg],
                        ),
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                        border: Border.all(
                          color: isSelected
                              ? accent.withValues(alpha: 0.8)
                              : (isFocused
                                    ? const Color(0xFFD0BCFF)
                                          .withValues(alpha: 0.45)
                                    : (isDark
                                          ? const Color(0xFF28283F)
                                          : AppColors.borderLight)),
                          width: isSelected ? 1.5 : 1.0,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.psychology_outlined,
                                        size: 16,
                                        color: accent,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          item.eyebrow.isNotEmpty
                                              ? item.eyebrow
                                              : item.name.toUpperCase(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: accent,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: 0.9,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? accent.withValues(alpha: 0.22)
                                        : (isDark
                                              ? const Color(0xFF34343E)
                                              : AppColors.cardLight),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    isSelected ? 'SELECTED' : 'CATALOG',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      color: isSelected
                                          ? accent
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Synaptic Acoustic Wave Visual Banner
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Container(
                              height: 112,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0D0D16),
                                borderRadius: BorderRadius.circular(
                                  AppDimensions.radiusSm + 2,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CustomPaint(
                                    painter: _ArchetypeWavePainter(
                                      accent: accent,
                                      phaseSeed: index * 0.9,
                                    ),
                                  ),
                                  Positioned(
                                    left: 10,
                                    right: 10,
                                    bottom: 10,
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                item.name.toUpperCase(),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: const Color(
                                                        0xFFE9DDFF,
                                                      ),
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: 0.8,
                                                    ),
                                              ),
                                              Text(
                                                item.archetypeTitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .titleMedium
                                                    ?.copyWith(
                                                      color: Colors.white,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              item.averageBpm != null
                                                  ? 'Tempo'
                                                  : 'Catalog',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: const Color(
                                                      0xFFCBC3D7,
                                                    ),
                                                    fontSize: 9,
                                                  ),
                                            ),
                                            Text(
                                              item.averageBpm != null
                                                  ? '${item.averageBpm} BPM'
                                                  : '${item.trackCount} tracks',
                                              style: theme.textTheme.labelLarge
                                                  ?.copyWith(
                                                    color: const Color(
                                                      0xFF4AE176,
                                                    ),
                                                    fontWeight: FontWeight.w700,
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
                          const SizedBox(height: 10),

                          // Key Archetype Details
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Primary Genre',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        item.genreKey,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.end,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Catalog Tracks',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        '${item.trackCount} matched',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.end,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: accent,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),

                          // Bottom Strip matching Stitch DNA Card footer
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            color: isDark
                                ? const Color(0xFF0D0D16).withValues(alpha: 0.7)
                                : AppColors.cardLight,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton.icon(
                                  onPressed: () => onToggleSelect(item),
                                  style: TextButton.styleFrom(
                                    foregroundColor: accent,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    minimumSize: const Size(0, 32),
                                  ),
                                  icon: Icon(
                                    isSelected
                                        ? Icons.check_circle_rounded
                                        : Icons.add_circle_outline_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    isSelected ? 'Selected' : 'Select',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: accent,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Play ${item.name}',
                                  onPressed: item.previewTracks.isNotEmpty
                                      ? () => onPlay(item)
                                      : null,
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.play_circle_fill_rounded,
                                    size: 24,
                                    color: item.previewTracks.isNotEmpty
                                        ? accent
                                        : theme.disabledColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  static Color _accentColor(String accent) {
    switch (accent) {
      case 'tertiary':
        return const Color(0xFF4AE176);
      case 'secondary':
        return const Color(0xFFADC6FF);
      default:
        return const Color(0xFFD0BCFF);
    }
  }
}

class _ArchetypeTagFilterStrip extends StatelessWidget {
  const _ArchetypeTagFilterStrip({
    required this.tags,
    required this.selectedTag,
    required this.onSelectTag,
  });

  final List<String> tags;
  final String selectedTag;
  final ValueChanged<String> onSelectTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final chipBg = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < tags.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Builder(
              builder: (context) {
                final tag = tags[i];
                final selected = tag.toLowerCase() == selectedTag.toLowerCase();
                return Material(
                  color: selected ? const Color(0xFFD0BCFF) : chipBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                  child: InkWell(
                    onTap: () => onSelectTag(tag),
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            selected ? Icons.auto_awesome : Icons.tag_rounded,
                            size: 14,
                            color: selected
                                ? const Color(0xFF3C0091)
                                : const Color(0xFFD0BCFF),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            tag,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: selected
                                  ? const Color(0xFF3C0091)
                                  : theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _ArchetypeEquilibriumCard extends StatelessWidget {
  const _ArchetypeEquilibriumCard({
    required this.equilibrium,
    required this.selectedArchetypes,
    required this.hasUnsavedChanges,
    required this.isSaving,
    required this.onSavePreferences,
    required this.onOpenRadar,
  });

  final ArchetypeEquilibriumSummary equilibrium;
  final List<SoundArchetypeItem> selectedArchetypes;
  final bool hasUnsavedChanges;
  final bool isSaving;
  final VoidCallback onSavePreferences;
  final VoidCallback onOpenRadar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF292933) : AppColors.cardLight;
    final innerBg = isDark ? const Color(0xFF1B1B24) : AppColors.surfaceLight;
    final barTrack = isDark ? const Color(0xFF34343E) : AppColors.borderLight;
    final borderColor = isDark
        ? const Color(0xFF28283F)
        : AppColors.borderLight;

    final selectedNames = selectedArchetypes.isNotEmpty
        ? selectedArchetypes.map((a) => a.name).join(', ')
        : 'All documented archetypes';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Acoustic Taste Profile',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Computed from your selected archetypes and available catalog tracks',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppDimensions.sm + 4),
        Container(
          padding: const EdgeInsets.all(AppDimensions.md),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: innerBg,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusSm,
                      ),
                    ),
                    child: const Icon(
                      Icons.hub_outlined,
                      color: Color(0xFFD0BCFF),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sonic Equilibrium',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          selectedNames,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (equilibrium.averageBpm != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD0BCFF).withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${equilibrium.averageBpm} BPM AVG',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFFD0BCFF),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // Honest Equilibrium Metric Bars
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: innerBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.tune_rounded,
                                size: 14,
                                color: Color(0xFF4AE176),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Catalog Balance',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${equilibrium.matchedTrackCount} Tracks Matched',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFF4AE176),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _EquilibriumBar(
                      label: 'Coverage',
                      value: equilibrium.catalogCoverageRatio,
                      valueLabel:
                          '${(equilibrium.catalogCoverageRatio * 100).round()}%',
                      fillColor: const Color(0xFFD0BCFF),
                      trackColor: barTrack,
                    ),
                    const SizedBox(height: 8),
                    _EquilibriumBar(
                      label: 'BPM Range',
                      value: equilibrium.averageBpm != null
                          ? ((equilibrium.averageBpm! - 40) / 160).clamp(
                              0.15,
                              1.0,
                            )
                          : 0.5,
                      valueLabel: equilibrium.formattedBpmRange,
                      fillColor: const Color(0xFFADC6FF),
                      trackColor: barTrack,
                    ),
                    const SizedBox(height: 8),
                    _EquilibriumBar(
                      label: 'AI Catalog',
                      value: equilibrium.aiSynthesizedRatio,
                      valueLabel:
                          '${(equilibrium.aiSynthesizedRatio * 100).round()}%',
                      fillColor: const Color(0xFF4AE176),
                      trackColor: barTrack,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Primary Save Preferences & Open Radar CTA
              SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: isSaving ? null : onSavePreferences,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: hasUnsavedChanges
                        ? const Color(0xFFD0BCFF)
                        : (isDark
                              ? const Color(0xFF1F1F28)
                              : AppColors.surfaceLight),
                    foregroundColor: hasUnsavedChanges
                        ? const Color(0xFF3C0091)
                        : theme.colorScheme.onSurface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusMd,
                      ),
                    ),
                  ),
                  icon: Icon(
                    hasUnsavedChanges
                        ? Icons.save_outlined
                        : Icons.check_circle_outline_rounded,
                    size: 19,
                  ),
                  label: Text(
                    hasUnsavedChanges
                        ? 'Save Archetype Preferences'
                        : 'Preferences Synced • Save Again',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: hasUnsavedChanges
                          ? const Color(0xFF3C0091)
                          : theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onOpenRadar,
                icon: const Icon(Icons.radar_rounded, size: 18),
                label: const Text('Explore in Sonic Discovery Radar'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EquilibriumBar extends StatelessWidget {
  const _EquilibriumBar({
    required this.label,
    required this.value,
    required this.valueLabel,
    required this.fillColor,
    required this.trackColor,
  });

  final String label;
  final double value;
  final String valueLabel;
  final Color fillColor;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 70,
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: trackColor,
              valueColor: AlwaysStoppedAnimation<Color>(fillColor),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 56,
          child: Text(
            valueLabel,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _ArchetypeWavePainter extends CustomPainter {
  const _ArchetypeWavePainter({required this.accent, required this.phaseSeed});

  final Color accent;
  final double phaseSeed;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          accent.withValues(alpha: 0.22),
          const Color(0xFF0D0D16),
          const Color(0xFF0566D9).withValues(alpha: 0.16),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bgPaint);

    for (var layer = 0; layer < 3; layer++) {
      final path = Path();
      final baseY = size.height * (0.38 + layer * 0.12);
      final amp = 14.0 - layer * 3.0;
      for (double x = 0; x <= size.width; x += 6) {
        final t = (x / size.width) * math.pi * 3 + phaseSeed + layer * 1.1;
        final y = baseY + math.sin(t) * amp;
        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = layer == 0 ? 1.8 : 1.1
        ..color = (layer == 1 ? const Color(0xFFADC6FF) : accent).withValues(
          alpha: 0.65 - layer * 0.16,
        );
      canvas.drawPath(path, strokePaint);
    }

    final scrim = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: <Color>[
          const Color(0xFF0D0D16).withValues(alpha: 0.92),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, scrim);
  }

  @override
  bool shouldRepaint(covariant _ArchetypeWavePainter oldDelegate) {
    return oldDelegate.accent != accent || oldDelegate.phaseSeed != phaseSeed;
  }
}

class _ArchetypesLoadingSkeleton extends StatelessWidget {
  const _ArchetypesLoadingSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1F1F28) : AppColors.cardLight;
    return Column(
      children: [
        Container(
          height: 210,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          ),
        ),
        const SizedBox(height: AppDimensions.lg),
        Container(
          height: 220,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          ),
        ),
        const SizedBox(height: AppDimensions.lg),
        for (var i = 0; i < 2; i++) ...[
          Container(
            height: 112,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}
