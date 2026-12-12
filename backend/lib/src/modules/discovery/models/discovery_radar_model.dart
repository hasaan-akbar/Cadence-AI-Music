import '../dto/discovery_radar_query_dto.dart';

/// Artist profile record optionally enriched from MongoDB `artists`.
class RadarArtistProfileRecord {
  const RadarArtistProfileRecord({
    required this.artistId,
    required this.name,
    this.bio,
    this.imageUrl,
    this.genres = const <String>[],
  });

  final String artistId;
  final String name;
  final String? bio;
  final String? imageUrl;
  final List<String> genres;

  factory RadarArtistProfileRecord.fromDocument(Map<String, dynamic> doc) {
    final rawGenres = doc['genres'];
    return RadarArtistProfileRecord(
      artistId: (doc['artistId'] as String?) ?? '',
      name: (doc['name'] as String?) ?? '',
      bio: (doc['bio'] as String?) ?? (doc['biography'] as String?),
      imageUrl: (doc['imageUrl'] as String?) ?? (doc['imageRef'] as String?),
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }
}

/// User preference snapshot read from MongoDB `users` for radar calibration.
class RadarUserPreferenceSnapshot {
  const RadarUserPreferenceSnapshot({
    this.favoriteGenres = const <String>[],
    this.preferredLanguage = 'en',
  });

  final List<String> favoriteGenres;
  final String preferredLanguage;
}

/// Honest backend catalog telemetry for the Discovery Radar header (SRS §7.1).
class DiscoveryRadarTelemetryModel {
  const DiscoveryRadarTelemetryModel({
    required this.catalogTrackCount,
    required this.clusterCount,
    required this.matchedPreferenceCount,
    required this.aiSynthesizedCount,
    required this.calibrationLabel,
  });

  final int catalogTrackCount;
  final int clusterCount;
  final int matchedPreferenceCount;
  final int aiSynthesizedCount;
  final String calibrationLabel;

  Map<String, Object?> toJson() => <String, Object?>{
    'catalogTrackCount': catalogTrackCount,
    'clusterCount': clusterCount,
    'matchedPreferenceCount': matchedPreferenceCount,
    'aiSynthesizedCount': aiSynthesizedCount,
    'calibrationLabel': calibrationLabel,
  };
}

/// Single genre/category cluster plotted on the 2D Sonic Topology Radar Map.
class RadarTopologyNodeModel {
  const RadarTopologyNodeModel({
    required this.id,
    required this.label,
    required this.trackCount,
    required this.isPreferred,
    required this.affinityBand,
    required this.angleDegrees,
    required this.radiusRatio,
    required this.accent,
    required this.iconKey,
    required this.reason,
    this.averageBpm,
    this.sampleTrackIds = const <String>[],
  });

  final String id;
  final String label;
  final int trackCount;
  final bool isPreferred;

  /// `core` (user preferred), `near` (liked/recent overlap), or `outer` (catalog).
  final String affinityBand;
  final double angleDegrees;
  final double radiusRatio;
  final String accent;
  final String iconKey;
  final String reason;
  final int? averageBpm;
  final List<String> sampleTrackIds;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'trackCount': trackCount,
    'isPreferred': isPreferred,
    'affinityBand': affinityBand,
    'angleDegrees': double.parse(angleDegrees.toStringAsFixed(1)),
    'radiusRatio': double.parse(radiusRatio.toStringAsFixed(2)),
    'accent': accent,
    'iconKey': iconKey,
    'reason': reason,
    'averageBpm': ?averageBpm,
    'sampleTrackIds': sampleTrackIds,
  };
}

/// Edge connecting two related clusters on the Sonic Topology Map.
class RadarTopologyEdgeModel {
  const RadarTopologyEdgeModel({
    required this.fromId,
    required this.toId,
    required this.weight,
    this.dashed = false,
  });

  final String fromId;
  final String toId;
  final double weight;
  final bool dashed;

  Map<String, Object?> toJson() => <String, Object?>{
    'fromId': fromId,
    'toId': toId,
    'weight': double.parse(weight.toStringAsFixed(2)),
    'dashed': dashed,
  };
}

/// Complete response payload for `GET /api/v1/discovery/radar`.
class DiscoveryRadarResponseModel {
  const DiscoveryRadarResponseModel({
    required this.mode,
    required this.activeCluster,
    required this.isPersonalized,
    required this.favoriteGenres,
    required this.preferredLanguage,
    required this.availableGenres,
    required this.minBpm,
    required this.maxBpm,
    required this.telemetry,
    required this.featuredDrop,
    required this.nodes,
    required this.edges,
    required this.creators,
    required this.quickBites,
    required this.samplePrompts,
  });

  final DiscoveryRadarMode mode;
  final String? activeCluster;
  final bool isPersonalized;
  final List<String> favoriteGenres;
  final String preferredLanguage;
  final List<String> availableGenres;
  final int? minBpm;
  final int? maxBpm;
  final DiscoveryRadarTelemetryModel telemetry;
  final Map<String, Object?>? featuredDrop;
  final List<RadarTopologyNodeModel> nodes;
  final List<RadarTopologyEdgeModel> edges;
  final List<Map<String, Object?>> creators;
  final List<Map<String, Object?>> quickBites;
  final List<Map<String, Object?>> samplePrompts;

  Map<String, Object?> toJson() => <String, Object?>{
    'mode': mode.id,
    'availableModes': DiscoveryRadarMode.values
        .map((m) => m.toJson())
        .toList(growable: false),
    'activeCluster': activeCluster,
    'dataSource': 'catalog',
    'isPersonalized': isPersonalized,
    'favoriteGenres': favoriteGenres,
    'preferredLanguage': preferredLanguage,
    'availableGenres': availableGenres,
    'appliedFilters': <String, Object?>{'minBpm': minBpm, 'maxBpm': maxBpm},
    'telemetry': telemetry.toJson(),
    'featuredDrop': featuredDrop,
    'topology': <String, Object?>{
      'nodes': nodes.map((n) => n.toJson()).toList(growable: false),
      'edges': edges.map((e) => e.toJson()).toList(growable: false),
    },
    'creators': creators,
    'quickBites': quickBites,
    'samplePrompts': samplePrompts,
  };
}
