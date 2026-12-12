import '../../home/models/home_feed_model.dart';
import '../dto/discovery_radar_query_dto.dart';
import '../models/discovery_radar_model.dart';
import '../repositories/discovery_radar_repository.dart';

/// Business logic for composing the Cadence AI Sonic Discovery Radar payload
/// (`GET /api/v1/discovery/radar`, SRS Screen 42, FR-DISC-01, FR-DISC-02,
/// BR-014, §7.1, §8.1).
class DiscoveryRadarService {
  const DiscoveryRadarService(this._repository);

  final DiscoveryRadarRepository _repository;

  /// Editorial studio prompt recipes explicitly marked as sample inspirations
  /// (`isDemoSample: true`) so clients clearly distinguish studio preview
  /// prompts from genuine MongoDB catalog recommendations.
  static const List<Map<String, Object?>> editorialSamplePrompts =
      <Map<String, Object?>>[
        <String, Object?>{
          'id': 'sample_lofi_cinematic',
          'category': 'Lo-Fi Cinematic',
          'prompt':
              'Rain in Neo-Shinjuku 1997 with warm Rhodes, tape saturation, '
              'and Roland 808 sidechain pulse',
          'bpmHint': 78,
          'keyHint': 'Dm',
          'accent': 'primary',
          'source': 'editorial_sample',
          'isDemoSample': true,
        },
        <String, Object?>{
          'id': 'sample_binaural_acoustic',
          'category': 'Binaural Acoustic',
          'prompt':
              'Slow melancholic cello arpeggios layered with warm analog '
              'pads and rain-soaked forest acoustics',
          'bpmHint': 64,
          'keyHint': 'Am',
          'accent': 'tertiary',
          'source': 'editorial_sample',
          'isDemoSample': true,
        },
      ];

  Future<DiscoveryRadarResponseModel> getDiscoveryRadar({
    String? userId,
    required DiscoveryRadarQueryDto query,
  }) async {
    final onlyAi = query.mode == DiscoveryRadarMode.emergingSyntheses;
    final rawTracks = await _repository.fetchRadarCatalogTracks(
      onlyAiSynthesized: onlyAi,
      minBpm: query.minBpm,
      maxBpm: query.maxBpm,
      limit: 60,
    );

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
    final recentArtistIds = recentTracks
        .map((t) => t.artistId)
        .where((id) => id.isNotEmpty)
        .toSet();
    final likedArtistIds = rawTracks
        .where((t) => likedIds.contains(t.trackId) && t.artistId.isNotEmpty)
        .map((t) => t.artistId)
        .toSet();
    final recentOrLikedGenres = <String>{
      for (final track in recentTracks)
        for (final g in track.genres) g.toLowerCase(),
      for (final track in rawTracks)
        if (likedIds.contains(track.trackId))
          for (final g in track.genres) g.toLowerCase(),
    };

    // Collect all genres present in the loaded catalog for preference tuning.
    final availableGenres = _collectAvailableGenres(rawTracks, favoriteGenres);

    // Build topology nodes & edges from the full mode-filtered catalog before
    // applying single-cluster narrowing so the radar map stays navigable.
    final (nodes, edges) = _buildTopology(
      tracks: rawTracks,
      normalizedPrefs: normalizedPrefs,
      recentOrLikedGenres: recentOrLikedGenres,
    );

    // Apply optional cluster narrowing.
    final clusterNeedle = query.cluster?.toLowerCase();
    final filteredTracks = clusterNeedle == null
        ? rawTracks
        : rawTracks
              .where((track) {
                return track.genres.any(
                      (g) => g.toLowerCase() == clusterNeedle,
                    ) ||
                    track.categories.any(
                      (c) => c.toLowerCase() == clusterNeedle,
                    ) ||
                    track.tags.any((t) => t.toLowerCase() == clusterNeedle);
              })
              .toList(growable: false);

    // Score tracks honestly based on active mode & user signals.
    final scored = _scoreTracks(
      tracks: filteredTracks,
      mode: query.mode,
      normalizedPrefs: normalizedPrefs,
      likedIds: likedIds,
      likedArtistIds: likedArtistIds,
      recentIds: recentIds,
      recentArtistIds: recentArtistIds,
    );

    final topEntries = scored.take(query.limit).toList(growable: false);

    // Enrich top creators from MongoDB `artists` collection.
    final artistIds = topEntries
        .map((e) => e.track.artistId)
        .where((id) => id.isNotEmpty)
        .toSet();
    final artistProfiles = await _repository.fetchArtistsByIds(artistIds);

    final isPersonalized =
        userId != null &&
        (favoriteGenres.isNotEmpty ||
            likedIds.isNotEmpty ||
            recentTracks.isNotEmpty);

    final matchedPreferenceCount = rawTracks
        .where(
          (t) => t.genres.any((g) => normalizedPrefs.contains(g.toLowerCase())),
        )
        .length;
    final aiSynthesizedCount = rawTracks.where((t) => t.isAiSynthesized).length;

    final calibrationLabel = _buildCalibrationLabel(
      mode: query.mode,
      hasPreferences: favoriteGenres.isNotEmpty,
      hasHistory: recentTracks.isNotEmpty || likedIds.isNotEmpty,
    );

    final telemetry = DiscoveryRadarTelemetryModel(
      catalogTrackCount: rawTracks.length,
      clusterCount: nodes.length,
      matchedPreferenceCount: matchedPreferenceCount,
      aiSynthesizedCount: aiSynthesizedCount,
      calibrationLabel: calibrationLabel,
    );

    final featuredDrop = topEntries.isEmpty
        ? null
        : _buildFeaturedDrop(
            entry: topEntries.first,
            isLiked: likedIds.contains(topEntries.first.track.trackId),
            linkedCount: topEntries.length,
            favoriteGenres: favoriteGenres,
            mode: query.mode,
            activeCluster: query.cluster,
          );

    final creators = _buildCreators(
      scored: topEntries,
      profiles: artistProfiles,
      likedIds: likedIds,
    );

    final quickBites = topEntries
        .map(
          (entry) => _serializeRadarTrack(
            entry: entry,
            isLiked: likedIds.contains(entry.track.trackId),
          ),
        )
        .toList(growable: false);

    return DiscoveryRadarResponseModel(
      mode: query.mode,
      activeCluster: query.cluster,
      isPersonalized: isPersonalized,
      favoriteGenres: favoriteGenres,
      preferredLanguage: prefSnapshot.preferredLanguage,
      availableGenres: availableGenres,
      minBpm: query.minBpm,
      maxBpm: query.maxBpm,
      telemetry: telemetry,
      featuredDrop: featuredDrop,
      nodes: nodes,
      edges: edges,
      creators: creators,
      quickBites: quickBites,
      samplePrompts: editorialSamplePrompts,
    );
  }

  static List<String> _collectAvailableGenres(
    List<CatalogTrackRecord> tracks,
    List<String> favoriteGenres,
  ) {
    final seen = <String>{};
    final result = <String>[];
    for (final genre in favoriteGenres) {
      final trimmed = genre.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed.toLowerCase())) {
        result.add(trimmed);
      }
    }
    for (final track in tracks) {
      for (final genre in track.genres) {
        final trimmed = genre.trim();
        if (trimmed.isNotEmpty && seen.add(trimmed.toLowerCase())) {
          result.add(trimmed);
        }
      }
    }
    return result;
  }

  static List<
    ({CatalogTrackRecord track, double score, String reason, String matchLabel})
  >
  _scoreTracks({
    required List<CatalogTrackRecord> tracks,
    required DiscoveryRadarMode mode,
    required Set<String> normalizedPrefs,
    required Set<String> likedIds,
    required Set<String> likedArtistIds,
    required Set<String> recentIds,
    required Set<String> recentArtistIds,
  }) {
    final scored =
        <
          ({
            CatalogTrackRecord track,
            double score,
            String reason,
            String matchLabel,
          })
        >[];

    for (final track in tracks) {
      String? matchedGenre;
      for (final genre in track.genres) {
        if (normalizedPrefs.contains(genre.toLowerCase())) {
          matchedGenre = genre;
          break;
        }
      }

      final trendingNormalized = (track.trendingScore.clamp(0, 1000)) / 1000.0;
      final playNormalized = (track.playCount.clamp(0, 250000)) / 250000.0;

      if (mode == DiscoveryRadarMode.globalFrequencies) {
        final globalScore =
            (0.45 + playNormalized * 0.35 + trendingNormalized * 0.20).clamp(
              0.0,
              0.99,
            );
        final reason = track.genres.isNotEmpty
            ? 'Global trending in ${track.genres.first}'
            : 'Global catalog frequency';
        scored.add((
          track: track,
          score: globalScore,
          reason: reason,
          matchLabel: 'Global Frequency',
        ));
        continue;
      }

      final isLiked = likedIds.contains(track.trackId);
      final isLikedArtist = likedArtistIds.contains(track.artistId);
      final isRecent = recentIds.contains(track.trackId);
      final isRecentArtist = recentArtistIds.contains(track.artistId);

      final double score;
      final String reason;
      final String matchLabel;

      if (matchedGenre != null) {
        final aiBoost =
            (mode == DiscoveryRadarMode.emergingSyntheses &&
                track.isAiSynthesized)
            ? 0.04
            : 0.0;
        score = (0.76 + trendingNormalized * 0.20 + aiBoost).clamp(0.0, 0.99);
        reason = 'Because you like $matchedGenre';
        matchLabel = 'Preference Match';
      } else if (isLiked || isLikedArtist) {
        score = (0.68 + trendingNormalized * 0.22).clamp(0.0, 0.99);
        reason = 'Similar to tracks you liked';
        matchLabel = 'Liked Affinity';
      } else if (isRecent || isRecentArtist) {
        score = (0.62 + trendingNormalized * 0.22).clamp(0.0, 0.99);
        reason = 'Inspired by your recent plays';
        matchLabel = 'History Signal';
      } else if (mode == DiscoveryRadarMode.emergingSyntheses) {
        score = (0.55 + trendingNormalized * 0.32).clamp(0.0, 0.99);
        reason = track.genres.isNotEmpty
            ? 'Emerging ${track.genres.first} synthesis'
            : 'Emerging AI catalog track';
        matchLabel = 'Emerging Synthesis';
      } else {
        score = (0.46 + trendingNormalized * 0.36).clamp(0.0, 0.99);
        reason = track.genres.isNotEmpty
            ? 'Explore ${track.genres.first}'
            : 'Catalog discovery pick';
        matchLabel = 'Catalog Pick';
      }

      scored.add((
        track: track,
        score: score,
        reason: reason,
        matchLabel: matchLabel,
      ));
    }

    scored.sort((a, b) {
      final scoreCmp = b.score.compareTo(a.score);
      if (scoreCmp != 0) return scoreCmp;
      return b.track.trendingScore.compareTo(a.track.trendingScore);
    });
    return scored;
  }

  static (List<RadarTopologyNodeModel>, List<RadarTopologyEdgeModel>)
  _buildTopology({
    required List<CatalogTrackRecord> tracks,
    required Set<String> normalizedPrefs,
    required Set<String> recentOrLikedGenres,
  }) {
    if (tracks.isEmpty) {
      return (
        const <RadarTopologyNodeModel>[],
        const <RadarTopologyEdgeModel>[],
      );
    }

    // Group tracks by primary genre (falling back to primary category).
    final buckets = <String, List<CatalogTrackRecord>>{};
    for (final track in tracks) {
      final label = track.genres.isNotEmpty
          ? track.genres.first
          : (track.categories.isNotEmpty ? track.categories.first : 'Catalog');
      buckets.putIfAbsent(label, () => <CatalogTrackRecord>[]).add(track);
    }

    // Sort clusters: preferred first, then liked/recent overlap, then track count.
    final sortedBuckets = buckets.entries.toList()
      ..sort((a, b) {
        final aPref = normalizedPrefs.contains(a.key.toLowerCase()) ? 2 : 0;
        final bPref = normalizedPrefs.contains(b.key.toLowerCase()) ? 2 : 0;
        final aNear = recentOrLikedGenres.contains(a.key.toLowerCase()) ? 1 : 0;
        final bNear = recentOrLikedGenres.contains(b.key.toLowerCase()) ? 1 : 0;
        final affinityCmp = (bPref + bNear).compareTo(aPref + aNear);
        if (affinityCmp != 0) return affinityCmp;
        return b.value.length.compareTo(a.value.length);
      });

    final capped = sortedBuckets.take(6).toList(growable: false);
    final nodes = <RadarTopologyNodeModel>[];
    final clusterTrackSets = <String, Set<String>>{};
    final clusterArtistSets = <String, Set<String>>{};
    final clusterCategorySets = <String, Set<String>>{};

    for (var i = 0; i < capped.length; i++) {
      final entry = capped[i];
      final label = entry.key;
      final lower = label.toLowerCase();
      final bucketTracks = entry.value;
      final isPreferred = normalizedPrefs.contains(lower);
      final isNear = recentOrLikedGenres.contains(lower);

      final String affinityBand;
      final double radiusRatio;
      final String reason;
      if (isPreferred) {
        affinityBand = 'core';
        radiusRatio = 0.30 + (i % 3) * 0.06;
        reason = 'In your favorite genres';
      } else if (isNear) {
        affinityBand = 'near';
        radiusRatio = 0.56 + (i % 3) * 0.05;
        reason = 'Linked to your likes & plays';
      } else {
        affinityBand = 'outer';
        radiusRatio = 0.74 + (i % 3) * 0.06;
        reason = 'Unexplored catalog cluster';
      }

      // Distribute nodes cleanly around the 360-degree radar circle with an
      // editorial offset so labels do not collide vertically.
      final step = 360.0 / capped.length;
      final angleDegrees = (210.0 + i * step) % 360.0;

      final bpms = bucketTracks
          .map((t) => t.bpm)
          .whereType<int>()
          .where((b) => b > 0)
          .toList(growable: false);
      final avgBpm = bpms.isEmpty
          ? null
          : (bpms.reduce((a, b) => a + b) / bpms.length).round();

      final id = 'cluster_${_slugify(label)}';
      nodes.add(
        RadarTopologyNodeModel(
          id: id,
          label: label,
          trackCount: bucketTracks.length,
          isPreferred: isPreferred,
          affinityBand: affinityBand,
          angleDegrees: angleDegrees,
          radiusRatio: radiusRatio.clamp(0.24, 0.88),
          accent: _accentForCluster(label, isPreferred, i),
          iconKey: _iconKeyForCluster(label, i),
          reason: reason,
          averageBpm: avgBpm,
          sampleTrackIds: bucketTracks
              .take(4)
              .map((t) => t.trackId)
              .toList(growable: false),
        ),
      );

      clusterTrackSets[id] = bucketTracks.map((t) => t.trackId).toSet();
      clusterArtistSets[id] = bucketTracks
          .map((t) => t.artistId)
          .where((a) => a.isNotEmpty)
          .toSet();
      clusterCategorySets[id] = <String>{
        for (final t in bucketTracks)
          for (final c in t.categories) c.toLowerCase(),
      };
    }

    // Connect clusters that share artists, categories, or adjacent affinity.
    final edges = <RadarTopologyEdgeModel>[];
    for (var i = 0; i < nodes.length; i++) {
      for (var j = i + 1; j < nodes.length; j++) {
        final a = nodes[i];
        final b = nodes[j];
        final sharedArtists = clusterArtistSets[a.id]!
            .intersection(clusterArtistSets[b.id]!)
            .length;
        final sharedCategories = clusterCategorySets[a.id]!
            .intersection(clusterCategorySets[b.id]!)
            .length;

        if (sharedArtists > 0 || sharedCategories > 0) {
          final weight = (0.45 + sharedArtists * 0.25 + sharedCategories * 0.15)
              .clamp(0.4, 1.0);
          edges.add(
            RadarTopologyEdgeModel(
              fromId: a.id,
              toId: b.id,
              weight: weight,
              dashed: sharedArtists == 0,
            ),
          );
        }
      }
    }

    // Ensure the constellation forms a readable connected graph when catalog
    // clusters have disjoint categories.
    if (edges.isEmpty && nodes.length > 1) {
      for (var i = 0; i < nodes.length - 1; i++) {
        edges.add(
          RadarTopologyEdgeModel(
            fromId: nodes[i].id,
            toId: nodes[i + 1].id,
            weight: 0.45,
            dashed: i.isOdd,
          ),
        );
      }
    }

    return (nodes, edges);
  }

  static Map<String, Object?> _buildFeaturedDrop({
    required ({
      CatalogTrackRecord track,
      double score,
      String reason,
      String matchLabel,
    })
    entry,
    required bool isLiked,
    required int linkedCount,
    required List<String> favoriteGenres,
    required DiscoveryRadarMode mode,
    required String? activeCluster,
  }) {
    final track = entry.track;
    final eyebrowParts = <String>[
      if (activeCluster != null && activeCluster.isNotEmpty)
        activeCluster
      else if (track.categories.isNotEmpty)
        track.categories.first
      else if (track.genres.isNotEmpty)
        track.genres.first
      else
        mode.label,
      if (track.genres.isNotEmpty &&
          (activeCluster == null ||
              track.genres.first.toLowerCase() != activeCluster.toLowerCase()))
        track.genres.first,
    ];

    final summary = track.subtitle != null && track.subtitle!.trim().isNotEmpty
        ? track.subtitle!.trim()
        : (favoriteGenres.isNotEmpty
              ? '$linkedCount catalog tracks ranked around your '
                    '${favoriteGenres.take(2).join(' & ')} taste profile.'
              : '$linkedCount catalog tracks available in ${mode.label}.');

    return <String, Object?>{
      'trackId': track.trackId,
      'title': track.title,
      'artistId': track.artistId,
      'artistName': track.artistName,
      'albumId': track.albumId,
      'albumTitle': track.albumTitle,
      'audioUrl': track.audioUrl,
      'artworkUrl': track.artworkUrl,
      'durationSeconds': track.durationSeconds,
      'genres': track.genres,
      'categories': track.categories,
      'tags': track.tags,
      'bpm': ?track.bpm,
      'isAiSynthesized': track.isAiSynthesized,
      'isLiked': isLiked,
      'playCount': track.playCount,
      'matchLabel': entry.matchLabel,
      'reason': entry.reason,
      'headline': track.title,
      'eyebrow': eyebrowParts.join(' • ').toUpperCase(),
      'summary': summary,
    };
  }

  static List<Map<String, Object?>> _buildCreators({
    required List<
      ({
        CatalogTrackRecord track,
        double score,
        String reason,
        String matchLabel,
      })
    >
    scored,
    required Map<String, RadarArtistProfileRecord> profiles,
    required Set<String> likedIds,
  }) {
    final byArtist =
        <
          String,
          ({
            CatalogTrackRecord topTrack,
            String reason,
            int trackCount,
            int totalPlays,
            bool isAi,
          })
        >{};

    for (final entry in scored) {
      final track = entry.track;
      if (track.artistId.isEmpty) continue;
      final existing = byArtist[track.artistId];
      if (existing == null) {
        byArtist[track.artistId] = (
          topTrack: track,
          reason: entry.reason,
          trackCount: 1,
          totalPlays: track.playCount,
          isAi: track.isAiSynthesized,
        );
      } else {
        byArtist[track.artistId] = (
          topTrack: existing.topTrack,
          reason: existing.reason,
          trackCount: existing.trackCount + 1,
          totalPlays: existing.totalPlays + track.playCount,
          isAi: existing.isAi || track.isAiSynthesized,
        );
      }
    }

    return byArtist.entries
        .take(6)
        .map((kv) {
          final artistId = kv.key;
          final agg = kv.value;
          final profile = profiles[artistId];
          final top = agg.topTrack;
          final primaryGenre = (profile != null && profile.genres.isNotEmpty)
              ? profile.genres.first
              : (top.genres.isNotEmpty ? top.genres.first : 'Catalog Artist');
          final bio = (profile?.bio != null && profile!.bio!.trim().isNotEmpty)
              ? profile.bio!.trim()
              : (top.subtitle != null && top.subtitle!.trim().isNotEmpty
                    ? top.subtitle!.trim()
                    : 'Featured track "${top.title}" in $primaryGenre.');

          return <String, Object?>{
            'artistId': artistId,
            'name': (profile != null && profile.name.isNotEmpty)
                ? profile.name
                : top.artistName,
            'primaryGenre': primaryGenre,
            'bio': bio,
            'imageUrl': profile?.imageUrl ?? top.artworkUrl,
            'trackCount': agg.trackCount,
            'totalPlays': agg.totalPlays,
            'isAiCreator': agg.isAi,
            'matchReason': agg.reason,
            'topTrack': top.toApiJson(isLiked: likedIds.contains(top.trackId)),
          };
        })
        .toList(growable: false);
  }

  static Map<String, Object?> _serializeRadarTrack({
    required ({
      CatalogTrackRecord track,
      double score,
      String reason,
      String matchLabel,
    })
    entry,
    required bool isLiked,
  }) {
    final track = entry.track;
    return <String, Object?>{
      'id': 'radar_${track.trackId}',
      'trackId': track.trackId,
      'title': track.title,
      'artistId': track.artistId,
      'artistName': track.artistName,
      'albumId': track.albumId,
      'albumTitle': track.albumTitle,
      'audioUrl': track.audioUrl,
      'artworkUrl': track.artworkUrl,
      'durationSeconds': track.durationSeconds,
      'genres': track.genres,
      'categories': track.categories,
      'tags': track.tags,
      'bpm': ?track.bpm,
      'isAiSynthesized': track.isAiSynthesized,
      'playCount': track.playCount,
      'isLiked': isLiked,
      'reason': entry.reason,
      'matchLabel': entry.matchLabel,
      'matchScore': double.parse(entry.score.toStringAsFixed(2)),
    };
  }

  static String _buildCalibrationLabel({
    required DiscoveryRadarMode mode,
    required bool hasPreferences,
    required bool hasHistory,
  }) {
    if (mode == DiscoveryRadarMode.globalFrequencies) {
      return 'Global Catalog';
    }
    if (hasPreferences && hasHistory) {
      return 'Taste + History';
    }
    if (hasPreferences) {
      return 'Preference Tuned';
    }
    if (hasHistory) {
      return 'History Tuned';
    }
    return 'Catalog Live';
  }

  static String _accentForCluster(String label, bool isPreferred, int index) {
    if (isPreferred) return 'primary';
    final lower = label.toLowerCase();
    if (lower.contains('ambient') ||
        lower.contains('chill') ||
        lower.contains('drone') ||
        lower.contains('acoustic')) {
      return 'tertiary';
    }
    if (lower.contains('techno') ||
        lower.contains('synth') ||
        lower.contains('glitch') ||
        lower.contains('electronic')) {
      return 'secondary';
    }
    return const <String>['primary', 'secondary', 'tertiary'][index % 3];
  }

  static String _iconKeyForCluster(String label, int index) {
    final lower = label.toLowerCase();
    if (lower.contains('ambient') || lower.contains('lo-fi')) return 'waves';
    if (lower.contains('techno') || lower.contains('glitch')) return 'terminal';
    if (lower.contains('drone') ||
        lower.contains('chill') ||
        lower.contains('acoustic')) {
      return 'spa';
    }
    if (lower.contains('synth') || lower.contains('modular')) return 'tune';
    return const <String>['waves', 'terminal', 'spa', 'tune'][index % 4];
  }

  static String _slugify(String raw) {
    final lower = raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return lower.replaceAll(RegExp(r'^_+|_+$'), '');
  }
}
