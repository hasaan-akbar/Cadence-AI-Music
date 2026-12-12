import '../../music_player/models/track_model.dart';
import 'recommendation_model.dart';

/// Represents a selectable mode tab on the Sonic Discovery Radar.
class RadarModeOption {
  const RadarModeOption({required this.id, required this.label});

  final String id;
  final String label;

  static const List<RadarModeOption> defaults = <RadarModeOption>[
    RadarModeOption(id: 'radar_feed', label: 'Radar Feed'),
    RadarModeOption(id: 'acoustic_map', label: 'Acoustic Map'),
    RadarModeOption(id: 'emerging_syntheses', label: 'Emerging Syntheses'),
    RadarModeOption(id: 'global_frequencies', label: 'Global Frequencies'),
  ];

  factory RadarModeOption.fromMap(Map<String, dynamic> map) {
    return RadarModeOption(
      id: map['id'] as String? ?? 'radar_feed',
      label: map['label'] as String? ?? 'Radar Feed',
    );
  }
}

/// Real catalog telemetry metrics computed by the backend for the radar header.
class DiscoveryRadarTelemetry {
  const DiscoveryRadarTelemetry({
    this.catalogTrackCount = 0,
    this.clusterCount = 0,
    this.matchedPreferenceCount = 0,
    this.aiSynthesizedCount = 0,
    this.calibrationLabel = 'Catalog Live',
  });

  final int catalogTrackCount;
  final int clusterCount;
  final int matchedPreferenceCount;
  final int aiSynthesizedCount;
  final String calibrationLabel;

  factory DiscoveryRadarTelemetry.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const DiscoveryRadarTelemetry();
    return DiscoveryRadarTelemetry(
      catalogTrackCount: (map['catalogTrackCount'] as num?)?.toInt() ?? 0,
      clusterCount: (map['clusterCount'] as num?)?.toInt() ?? 0,
      matchedPreferenceCount:
          (map['matchedPreferenceCount'] as num?)?.toInt() ?? 0,
      aiSynthesizedCount: (map['aiSynthesizedCount'] as num?)?.toInt() ?? 0,
      calibrationLabel: map['calibrationLabel'] as String? ?? 'Catalog Live',
    );
  }
}

/// Featured hero drop card derived from the top-ranked catalog track.
class RadarFeaturedDrop {
  const RadarFeaturedDrop({
    required this.trackId,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumId,
    this.albumTitle,
    this.audioUrl = '',
    this.artworkUrl,
    this.durationSeconds = 0,
    this.genres = const <String>[],
    this.categories = const <String>[],
    this.tags = const <String>[],
    this.bpm,
    this.isAiSynthesized = false,
    this.isLiked = false,
    this.playCount = 0,
    this.matchLabel = 'Catalog Pick',
    this.reason = '',
    this.headline = '',
    this.eyebrow = '',
    this.summary = '',
  });

  final String trackId;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;
  final String audioUrl;
  final String? artworkUrl;
  final int durationSeconds;
  final List<String> genres;
  final List<String> categories;
  final List<String> tags;
  final int? bpm;
  final bool isAiSynthesized;
  final bool isLiked;
  final int playCount;
  final String matchLabel;
  final String reason;
  final String headline;
  final String eyebrow;
  final String summary;

  RadarFeaturedDrop copyWith({bool? isLiked}) {
    return RadarFeaturedDrop(
      trackId: trackId,
      title: title,
      artistId: artistId,
      artistName: artistName,
      albumId: albumId,
      albumTitle: albumTitle,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
      genres: genres,
      categories: categories,
      tags: tags,
      bpm: bpm,
      isAiSynthesized: isAiSynthesized,
      isLiked: isLiked ?? this.isLiked,
      playCount: playCount,
      matchLabel: matchLabel,
      reason: reason,
      headline: headline,
      eyebrow: eyebrow,
      summary: summary,
    );
  }

  TrackModel toTrackModel() {
    return TrackModel(
      id: trackId,
      title: title,
      artistId: artistId,
      artistName: artistName.isEmpty ? 'Cadence Artist' : artistName,
      albumId: albumId,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
    );
  }

  factory RadarFeaturedDrop.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    final rawCategories = map['categories'];
    final rawTags = map['tags'];
    return RadarFeaturedDrop(
      trackId: map['trackId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      artistId: map['artistId'] as String? ?? '',
      artistName: map['artistName'] as String? ?? '',
      albumId: map['albumId'] as String?,
      albumTitle: map['albumTitle'] as String?,
      audioUrl: map['audioUrl'] as String? ?? '',
      artworkUrl: map['artworkUrl'] as String?,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      categories: rawCategories is List
          ? rawCategories.whereType<String>().toList(growable: false)
          : const <String>[],
      tags: rawTags is List
          ? rawTags.whereType<String>().toList(growable: false)
          : const <String>[],
      bpm: (map['bpm'] as num?)?.toInt(),
      isAiSynthesized: map['isAiSynthesized'] as bool? ?? false,
      isLiked: map['isLiked'] as bool? ?? false,
      playCount: (map['playCount'] as num?)?.toInt() ?? 0,
      matchLabel: map['matchLabel'] as String? ?? 'Catalog Pick',
      reason: map['reason'] as String? ?? '',
      headline: map['headline'] as String? ?? (map['title'] as String? ?? ''),
      eyebrow: map['eyebrow'] as String? ?? '',
      summary: map['summary'] as String? ?? '',
    );
  }
}

/// Interactive cluster node rendered on the 2D Sonic Topology Radar Map.
class RadarTopologyNode {
  const RadarTopologyNode({
    required this.id,
    required this.label,
    required this.trackCount,
    this.isPreferred = false,
    this.affinityBand = 'outer',
    this.angleDegrees = 0,
    this.radiusRatio = 0.65,
    this.accent = 'primary',
    this.iconKey = 'waves',
    this.reason = '',
    this.averageBpm,
    this.sampleTrackIds = const <String>[],
  });

  final String id;
  final String label;
  final int trackCount;
  final bool isPreferred;
  final String affinityBand;
  final double angleDegrees;
  final double radiusRatio;
  final String accent;
  final String iconKey;
  final String reason;
  final int? averageBpm;
  final List<String> sampleTrackIds;

  factory RadarTopologyNode.fromMap(Map<String, dynamic> map) {
    final rawSamples = map['sampleTrackIds'];
    return RadarTopologyNode(
      id: map['id'] as String? ?? '',
      label: map['label'] as String? ?? '',
      trackCount: (map['trackCount'] as num?)?.toInt() ?? 0,
      isPreferred: map['isPreferred'] as bool? ?? false,
      affinityBand: map['affinityBand'] as String? ?? 'outer',
      angleDegrees: (map['angleDegrees'] as num?)?.toDouble() ?? 0,
      radiusRatio: (map['radiusRatio'] as num?)?.toDouble() ?? 0.65,
      accent: map['accent'] as String? ?? 'primary',
      iconKey: map['iconKey'] as String? ?? 'waves',
      reason: map['reason'] as String? ?? '',
      averageBpm: (map['averageBpm'] as num?)?.toInt(),
      sampleTrackIds: rawSamples is List
          ? rawSamples.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }
}

/// Constellation edge connecting related clusters on the Sonic Topology Map.
class RadarTopologyEdge {
  const RadarTopologyEdge({
    required this.fromId,
    required this.toId,
    this.weight = 0.5,
    this.dashed = false,
  });

  final String fromId;
  final String toId;
  final double weight;
  final bool dashed;

  factory RadarTopologyEdge.fromMap(Map<String, dynamic> map) {
    return RadarTopologyEdge(
      fromId: map['fromId'] as String? ?? '',
      toId: map['toId'] as String? ?? '',
      weight: (map['weight'] as num?)?.toDouble() ?? 0.5,
      dashed: map['dashed'] as bool? ?? false,
    );
  }
}

/// Catalog creator card rendered in the Emerging Creators horizontal tray.
class RadarCreatorItem {
  const RadarCreatorItem({
    required this.artistId,
    required this.name,
    required this.primaryGenre,
    this.bio = '',
    this.imageUrl,
    this.trackCount = 0,
    this.totalPlays = 0,
    this.isAiCreator = false,
    this.matchReason = '',
    this.topTrack,
  });

  final String artistId;
  final String name;
  final String primaryGenre;
  final String bio;
  final String? imageUrl;
  final int trackCount;
  final int totalPlays;
  final bool isAiCreator;
  final String matchReason;
  final TrackModel? topTrack;

  factory RadarCreatorItem.fromMap(Map<String, dynamic> map) {
    TrackModel? parsedTop;
    final rawTop = map['topTrack'];
    if (rawTop is Map<String, dynamic>) {
      parsedTop = TrackModel(
        id: rawTop['id'] as String? ?? (rawTop['trackId'] as String? ?? ''),
        title: rawTop['title'] as String? ?? '',
        artistId:
            rawTop['artistId'] as String? ?? (map['artistId'] as String? ?? ''),
        artistName:
            rawTop['artistName'] as String? ?? (map['name'] as String? ?? ''),
        albumId: rawTop['albumId'] as String?,
        audioUrl: rawTop['audioUrl'] as String? ?? '',
        artworkUrl: rawTop['artworkUrl'] as String?,
        durationSeconds: (rawTop['durationSeconds'] as num?)?.toInt() ?? 0,
      );
    }

    return RadarCreatorItem(
      artistId: map['artistId'] as String? ?? '',
      name: map['name'] as String? ?? '',
      primaryGenre: map['primaryGenre'] as String? ?? 'Catalog Artist',
      bio: map['bio'] as String? ?? '',
      imageUrl: map['imageUrl'] as String?,
      trackCount: (map['trackCount'] as num?)?.toInt() ?? 0,
      totalPlays: (map['totalPlays'] as num?)?.toInt() ?? 0,
      isAiCreator: map['isAiCreator'] as bool? ?? false,
      matchReason: map['matchReason'] as String? ?? '',
      topTrack: parsedTop,
    );
  }
}

/// Editorial studio prompt inspiration explicitly separated from live backend
/// recommendations (`isDemoSample == true`).
class RadarSamplePrompt {
  const RadarSamplePrompt({
    required this.id,
    required this.category,
    required this.prompt,
    this.bpmHint,
    this.keyHint,
    this.accent = 'primary',
    this.isDemoSample = true,
  });

  final String id;
  final String category;
  final String prompt;
  final int? bpmHint;
  final String? keyHint;
  final String accent;
  final bool isDemoSample;

  factory RadarSamplePrompt.fromMap(Map<String, dynamic> map) {
    return RadarSamplePrompt(
      id: map['id'] as String? ?? '',
      category: map['category'] as String? ?? 'Studio Prompt',
      prompt: map['prompt'] as String? ?? '',
      bpmHint: (map['bpmHint'] as num?)?.toInt(),
      keyHint: map['keyHint'] as String?,
      accent: map['accent'] as String? ?? 'primary',
      isDemoSample: map['isDemoSample'] as bool? ?? true,
    );
  }
}

/// Complete response payload parsed from `GET /api/v1/discovery/radar`.
class DiscoveryRadarPayload {
  const DiscoveryRadarPayload({
    this.mode = 'radar_feed',
    this.availableModes = RadarModeOption.defaults,
    this.activeCluster,
    this.dataSource = 'catalog',
    this.isPersonalized = false,
    this.favoriteGenres = const <String>[],
    this.preferredLanguage = 'en',
    this.availableGenres = const <String>[],
    this.minBpm,
    this.maxBpm,
    this.telemetry = const DiscoveryRadarTelemetry(),
    this.featuredDrop,
    this.nodes = const <RadarTopologyNode>[],
    this.edges = const <RadarTopologyEdge>[],
    this.creators = const <RadarCreatorItem>[],
    this.quickBites = const <RecommendationModel>[],
    this.samplePrompts = const <RadarSamplePrompt>[],
  });

  final String mode;
  final List<RadarModeOption> availableModes;
  final String? activeCluster;
  final String dataSource;
  final bool isPersonalized;
  final List<String> favoriteGenres;
  final String preferredLanguage;
  final List<String> availableGenres;
  final int? minBpm;
  final int? maxBpm;
  final DiscoveryRadarTelemetry telemetry;
  final RadarFeaturedDrop? featuredDrop;
  final List<RadarTopologyNode> nodes;
  final List<RadarTopologyEdge> edges;
  final List<RadarCreatorItem> creators;
  final List<RecommendationModel> quickBites;
  final List<RadarSamplePrompt> samplePrompts;

  factory DiscoveryRadarPayload.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;

    final rawModes = data['availableModes'] as Iterable?;
    final modes = rawModes != null
        ? rawModes
              .whereType<Map<String, dynamic>>()
              .map(RadarModeOption.fromMap)
              .toList(growable: false)
        : RadarModeOption.defaults;

    final rawFilters = data['appliedFilters'] as Map<String, dynamic>?;
    final rawTopology = data['topology'] as Map<String, dynamic>?;
    final rawNodes = rawTopology?['nodes'] as Iterable? ?? const <dynamic>[];
    final rawEdges = rawTopology?['edges'] as Iterable? ?? const <dynamic>[];
    final rawCreators = data['creators'] as Iterable? ?? const <dynamic>[];
    final rawQuickBites = data['quickBites'] as Iterable? ?? const <dynamic>[];
    final rawPrompts = data['samplePrompts'] as Iterable? ?? const <dynamic>[];

    final rawFeatured = data['featuredDrop'];

    return DiscoveryRadarPayload(
      mode: data['mode'] as String? ?? 'radar_feed',
      availableModes: modes.isNotEmpty ? modes : RadarModeOption.defaults,
      activeCluster: data['activeCluster'] as String?,
      dataSource: data['dataSource'] as String? ?? 'catalog',
      isPersonalized: data['isPersonalized'] as bool? ?? false,
      favoriteGenres: (data['favoriteGenres'] is List)
          ? (data['favoriteGenres'] as List).whereType<String>().toList(
              growable: false,
            )
          : const <String>[],
      preferredLanguage: data['preferredLanguage'] as String? ?? 'en',
      availableGenres: (data['availableGenres'] is List)
          ? (data['availableGenres'] as List).whereType<String>().toList(
              growable: false,
            )
          : const <String>[],
      minBpm: (rawFilters?['minBpm'] as num?)?.toInt(),
      maxBpm: (rawFilters?['maxBpm'] as num?)?.toInt(),
      telemetry: DiscoveryRadarTelemetry.fromMap(
        data['telemetry'] as Map<String, dynamic>?,
      ),
      featuredDrop: rawFeatured is Map<String, dynamic>
          ? RadarFeaturedDrop.fromMap(rawFeatured)
          : null,
      nodes: rawNodes
          .whereType<Map<String, dynamic>>()
          .map(RadarTopologyNode.fromMap)
          .toList(growable: false),
      edges: rawEdges
          .whereType<Map<String, dynamic>>()
          .map(RadarTopologyEdge.fromMap)
          .toList(growable: false),
      creators: rawCreators
          .whereType<Map<String, dynamic>>()
          .map(RadarCreatorItem.fromMap)
          .toList(growable: false),
      quickBites: rawQuickBites
          .whereType<Map<String, dynamic>>()
          .map(RecommendationModel.fromMap)
          .toList(growable: false),
      samplePrompts: rawPrompts
          .whereType<Map<String, dynamic>>()
          .map(RadarSamplePrompt.fromMap)
          .toList(growable: false),
    );
  }
}
