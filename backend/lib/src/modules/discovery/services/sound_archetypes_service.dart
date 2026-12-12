import '../../home/models/home_feed_model.dart';
import '../dto/sound_archetypes_query_dto.dart';
import '../models/discovery_radar_model.dart';
import '../models/sound_archetype_model.dart';
import '../repositories/discovery_radar_repository.dart';

/// Business logic for Sound Archetypes browsing, live tag filtering, and
/// honest catalog enrichment (SRS Screen 35, FR-DISC-01, FR-DISC-02, BR-014).
class SoundArchetypesService {
  const SoundArchetypesService(this._repository);

  final DiscoveryRadarRepository _repository;

  /// Documented archetype categories aligned with SRS Screen 35 (`synthwave`,
  /// `binaural focus`, `lo-fi`, `acoustic soul`), Stitch `social_sonic_sync`,
  /// and `SearchService.soundArchetypes`.
  static const List<SoundArchetypeDefinition> documentedArchetypes =
      <SoundArchetypeDefinition>[
        SoundArchetypeDefinition(
          id: 'synthwave',
          name: 'Synthwave',
          archetypeTitle: 'Nocturnal Architect',
          genreKey: 'Synthwave',
          eyebrow: 'SYNAPTIC PROFILE',
          description:
              'Midnight analog arpeggios, shimmering synth pads, and kinetic '
              'neon pulse tailored for late-night listening.',
          tags: <String>['Synthwave', 'Late Night', 'Analog Synth'],
          matchKeywords: <String>['synthwave', 'synth', 'cyber', 'neon'],
          accent: 'primary',
          iconKey: 'waves',
        ),
        SoundArchetypeDefinition(
          id: 'binaural_focus',
          name: 'Binaural Focus',
          archetypeTitle: 'Neural Electronic',
          genreKey: 'Electronic',
          eyebrow: 'ALPHA FOCUS',
          description:
              'Steady modular electronics, textured harmonic pulses, and '
              'distraction-free soundscapes for deep work.',
          tags: <String>['Binaural Focus', 'Focus & Flow', 'Electronic'],
          matchKeywords: <String>[
            'electronic',
            'focus',
            'binaural',
            'modular',
            'glitch',
          ],
          accent: 'secondary',
          iconKey: 'psychology',
        ),
        SoundArchetypeDefinition(
          id: 'lofi_ambient',
          name: 'Lo-Fi & Ambient',
          archetypeTitle: 'Atmospheric Drift',
          genreKey: 'Tape Lo-Fi',
          eyebrow: 'ANALOG WARMTH',
          description:
              'Warm tape saturation, muted Rhodes keys, and slow ambient '
              'reverberations for calm nocturnal sessions.',
          tags: <String>['Lo-Fi', 'Tape Lo-Fi', 'Ambient'],
          matchKeywords: <String>['lo-fi', 'lofi', 'ambient', 'chill', 'drone'],
          accent: 'tertiary',
          iconKey: 'spa',
        ),
        SoundArchetypeDefinition(
          id: 'acoustic_soul',
          name: 'Acoustic Soul',
          archetypeTitle: 'Organic Resonance',
          genreKey: 'Acoustic Soul',
          eyebrow: 'RAW ACOUSTIC',
          description:
              'Intimate strings, expressive organic instrumentation, and warm '
              'unplugged vocal phrasing.',
          tags: <String>['Acoustic Soul', 'Acoustic', 'Soul'],
          matchKeywords: <String>['acoustic', 'soul', 'indie', 'unplugged'],
          accent: 'tertiary',
          iconKey: 'music_note',
        ),
        SoundArchetypeDefinition(
          id: 'high_octane_cardio',
          name: 'High-Octane Cardio',
          archetypeTitle: 'Kinetic Surge',
          genreKey: 'Energetic Cardio',
          eyebrow: 'HIGH TEMPO',
          description:
              'Peak-tempo electronic percussion, driving basslines, and '
              'high-velocity rhythmic energy.',
          tags: <String>['High Tempo', 'Cardio', 'Energy & Focus'],
          matchKeywords: <String>['cardio', 'techno', 'energy', 'drum', 'bass'],
          accent: 'secondary',
          iconKey: 'bolt',
        ),
        SoundArchetypeDefinition(
          id: 'neo_classical',
          name: 'Neo-Classical',
          archetypeTitle: 'Cinematic Horizon',
          genreKey: 'Classical',
          eyebrow: 'CINEMATIC',
          description:
              'Felt piano motifs, lush string arrangements, and ethereal '
              'dream-pop textures with wide dynamic range.',
          tags: <String>['Neo-Classical', 'Classical', 'Dream Pop'],
          matchKeywords: <String>[
            'classical',
            'cinematic',
            'dream pop',
            'piano',
            'cello',
          ],
          accent: 'primary',
          iconKey: 'auto_awesome',
        ),
      ];

  static const List<String> liveFilterTags = <String>[
    'All',
    'Synthwave',
    'Binaural Focus',
    'Lo-Fi',
    'Acoustic Soul',
    'High Tempo',
    'Neo-Classical',
  ];

  Future<SoundArchetypesResponseModel> getSoundArchetypes({
    String? userId,
    required SoundArchetypesQueryDto query,
  }) async {
    final catalogTracks = await _repository.fetchRadarCatalogTracks(limit: 80);
    final prefSnapshot = userId != null
        ? await _repository.fetchUserPreferenceSnapshot(userId)
        : const RadarUserPreferenceSnapshot();
    final likedIds = userId != null
        ? await _repository.fetchLikedTrackIds(userId)
        : const <String>{};
    final recentTracks = userId != null
        ? await _repository.fetchRecentlyPlayedTracks(userId, limit: 12)
        : const <CatalogTrackRecord>[];

    final favoriteGenres = prefSnapshot.favoriteGenres;
    final normalizedPrefs = favoriteGenres.map((g) => g.toLowerCase()).toSet();
    final recentIds = recentTracks.map((t) => t.trackId).toSet();

    final tagNeedle = query.tag?.toLowerCase();
    final selectedIds = <String>[];
    final items = <SoundArchetypeItemModel>[];

    for (final def in documentedArchetypes) {
      final isSelected = _matchesPreference(def, normalizedPrefs);
      if (isSelected) {
        selectedIds.add(def.id);
      }

      if (tagNeedle != null && !_matchesTagFilter(def, tagNeedle)) {
        continue;
      }

      final matchedTracks = catalogTracks
          .where((track) => _trackMatchesDefinition(track, def))
          .toList(growable: false);
      final bpms = matchedTracks
          .map((t) => t.bpm)
          .whereType<int>()
          .where((b) => b > 0)
          .toList(growable: false);
      final avgBpm = bpms.isEmpty
          ? null
          : (bpms.reduce((a, b) => a + b) / bpms.length).round();
      final aiCount = matchedTracks.where((t) => t.isAiSynthesized).length;
      final hasRecentOverlap = matchedTracks.any(
        (t) => recentIds.contains(t.trackId) || likedIds.contains(t.trackId),
      );

      final String reason;
      if (isSelected) {
        reason = 'Saved in your taste preferences';
      } else if (hasRecentOverlap) {
        reason = 'Matches your recent plays & likes';
      } else if (matchedTracks.isNotEmpty) {
        reason =
            '${matchedTracks.length} catalog '
            '${matchedTracks.length == 1 ? 'track' : 'tracks'} ready to explore';
      } else {
        reason = 'Documented archetype profile';
      }

      final previews = matchedTracks
          .take(4)
          .map(
            (t) => t.toApiJson(
              isLiked: likedIds.contains(t.trackId),
              recommendationReason: reason,
            ),
          )
          .toList(growable: false);

      items.add(
        SoundArchetypeItemModel(
          id: def.id,
          name: def.name,
          archetypeTitle: def.archetypeTitle,
          genreKey: def.genreKey,
          eyebrow: def.eyebrow,
          description: def.description,
          tags: def.tags,
          accent: def.accent,
          iconKey: def.iconKey,
          isSelected: isSelected,
          trackCount: matchedTracks.length,
          aiTrackCount: aiCount,
          matchReason: reason,
          averageBpm: avgBpm,
          previewTracks: previews,
        ),
      );
    }

    // Sort selected archetypes first, then by real catalog track count.
    items.sort((a, b) {
      if (a.isSelected != b.isSelected) {
        return a.isSelected ? -1 : 1;
      }
      return b.trackCount.compareTo(a.trackCount);
    });

    final capped = items.take(query.limit).toList(growable: false);

    // Compute honest equilibrium profile metrics strictly from actual matched
    // catalog tracks (zero fabricated scores).
    final selectedTracks = <String, CatalogTrackRecord>{};
    for (final def in documentedArchetypes) {
      if (!selectedIds.contains(def.id)) continue;
      for (final track in catalogTracks) {
        if (_trackMatchesDefinition(track, def)) {
          selectedTracks[track.trackId] = track;
        }
      }
    }
    final activePool = selectedTracks.isNotEmpty
        ? selectedTracks.values.toList(growable: false)
        : catalogTracks;
    final poolBpms = activePool
        .map((t) => t.bpm)
        .whereType<int>()
        .where((b) => b > 0)
        .toList(growable: false);
    final minPoolBpm = poolBpms.isEmpty
        ? null
        : poolBpms.reduce((a, b) => a < b ? a : b);
    final maxPoolBpm = poolBpms.isEmpty
        ? null
        : poolBpms.reduce((a, b) => a > b ? a : b);
    final avgPoolBpm = poolBpms.isEmpty
        ? null
        : (poolBpms.reduce((a, b) => a + b) / poolBpms.length).round();
    final aiShare = activePool.isEmpty
        ? 0.0
        : activePool.where((t) => t.isAiSynthesized).length / activePool.length;
    final catalogCoverage = catalogTracks.isEmpty
        ? 0.0
        : activePool.length / catalogTracks.length;

    final equilibrium = <String, Object?>{
      'selectedCount': selectedIds.length,
      'matchedTrackCount': activePool.length,
      'averageBpm': ?avgPoolBpm,
      'minBpm': ?minPoolBpm,
      'maxBpm': ?maxPoolBpm,
      'aiSynthesizedRatio': double.parse(aiShare.toStringAsFixed(2)),
      'catalogCoverageRatio': double.parse(catalogCoverage.toStringAsFixed(2)),
    };

    return SoundArchetypesResponseModel(
      activeTag: query.tag ?? 'All',
      availableTags: liveFilterTags,
      isPersonalized:
          userId != null &&
          (favoriteGenres.isNotEmpty ||
              likedIds.isNotEmpty ||
              recentTracks.isNotEmpty),
      favoriteGenres: favoriteGenres,
      selectedArchetypeIds: selectedIds,
      totalCatalogTracks: catalogTracks.length,
      archetypes: capped,
      equilibrium: equilibrium,
    );
  }

  static bool _matchesPreference(
    SoundArchetypeDefinition def,
    Set<String> normalizedPrefs,
  ) {
    if (normalizedPrefs.isEmpty) return false;
    if (normalizedPrefs.contains(def.genreKey.toLowerCase()) ||
        normalizedPrefs.contains(def.name.toLowerCase()) ||
        normalizedPrefs.contains(def.archetypeTitle.toLowerCase())) {
      return true;
    }
    for (final tag in def.tags) {
      if (normalizedPrefs.contains(tag.toLowerCase())) return true;
    }
    return false;
  }

  static bool _matchesTagFilter(SoundArchetypeDefinition def, String needle) {
    if (def.name.toLowerCase().contains(needle) ||
        def.archetypeTitle.toLowerCase().contains(needle) ||
        def.genreKey.toLowerCase().contains(needle)) {
      return true;
    }
    return def.tags.any((t) => t.toLowerCase().contains(needle));
  }

  static bool _trackMatchesDefinition(
    CatalogTrackRecord track,
    SoundArchetypeDefinition def,
  ) {
    final tokens = <String>[
      ...track.genres,
      ...track.categories,
      ...track.tags,
    ].map((s) => s.toLowerCase());
    for (final token in tokens) {
      if (token == def.genreKey.toLowerCase() ||
          token == def.name.toLowerCase()) {
        return true;
      }
      for (final keyword in def.matchKeywords) {
        if (token.contains(keyword)) return true;
      }
    }
    return false;
  }
}
