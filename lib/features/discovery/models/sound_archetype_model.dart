import '../../music_player/models/track_model.dart';

/// Represents a documented Cadence AI Sound Archetype enriched with real
/// MongoDB catalog tracks and user preference state (`GET /api/v1/discovery/archetypes`).
class SoundArchetypeItem {
  const SoundArchetypeItem({
    required this.id,
    required this.name,
    required this.archetypeTitle,
    required this.genreKey,
    this.eyebrow = '',
    this.description = '',
    this.tags = const <String>[],
    this.accent = 'primary',
    this.iconKey = 'waves',
    this.isSelected = false,
    this.trackCount = 0,
    this.aiTrackCount = 0,
    this.matchReason = '',
    this.averageBpm,
    this.previewTracks = const <TrackModel>[],
  });

  final String id;
  final String name;
  final String archetypeTitle;
  final String genreKey;
  final String eyebrow;
  final String description;
  final List<String> tags;
  final String accent;
  final String iconKey;
  final bool isSelected;
  final int trackCount;
  final int aiTrackCount;
  final String matchReason;
  final int? averageBpm;
  final List<TrackModel> previewTracks;

  SoundArchetypeItem copyWith({bool? isSelected}) {
    return SoundArchetypeItem(
      id: id,
      name: name,
      archetypeTitle: archetypeTitle,
      genreKey: genreKey,
      eyebrow: eyebrow,
      description: description,
      tags: tags,
      accent: accent,
      iconKey: iconKey,
      isSelected: isSelected ?? this.isSelected,
      trackCount: trackCount,
      aiTrackCount: aiTrackCount,
      matchReason: matchReason,
      averageBpm: averageBpm,
      previewTracks: previewTracks,
    );
  }

  factory SoundArchetypeItem.fromMap(Map<String, dynamic> map) {
    final rawTags = map['tags'];
    final rawTracks = map['previewTracks'] as Iterable? ?? const <dynamic>[];

    return SoundArchetypeItem(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      archetypeTitle:
          map['archetypeTitle'] as String? ?? (map['name'] as String? ?? ''),
      genreKey: map['genreKey'] as String? ?? (map['name'] as String? ?? ''),
      eyebrow: map['eyebrow'] as String? ?? '',
      description: map['description'] as String? ?? '',
      tags: rawTags is List
          ? rawTags.whereType<String>().toList(growable: false)
          : const <String>[],
      accent: map['accent'] as String? ?? 'primary',
      iconKey: map['iconKey'] as String? ?? 'waves',
      isSelected: map['isSelected'] as bool? ?? false,
      trackCount: (map['trackCount'] as num?)?.toInt() ?? 0,
      aiTrackCount: (map['aiTrackCount'] as num?)?.toInt() ?? 0,
      matchReason: map['matchReason'] as String? ?? '',
      averageBpm: (map['averageBpm'] as num?)?.toInt(),
      previewTracks: rawTracks
          .whereType<Map<String, dynamic>>()
          .map(
            (t) => TrackModel(
              id: t['id'] as String? ?? (t['trackId'] as String? ?? ''),
              title: t['title'] as String? ?? '',
              artistId: t['artistId'] as String? ?? '',
              artistName: t['artistName'] as String? ?? 'Cadence Artist',
              albumId: t['albumId'] as String?,
              audioUrl: t['audioUrl'] as String? ?? '',
              artworkUrl: t['artworkUrl'] as String?,
              durationSeconds: (t['durationSeconds'] as num?)?.toInt() ?? 0,
            ),
          )
          .where((t) => t.id.isNotEmpty)
          .toList(growable: false),
    );
  }
}

/// Real catalog equilibrium metrics computed across the selected archetypes.
class ArchetypeEquilibriumSummary {
  const ArchetypeEquilibriumSummary({
    this.selectedCount = 0,
    this.matchedTrackCount = 0,
    this.averageBpm,
    this.minBpm,
    this.maxBpm,
    this.aiSynthesizedRatio = 0.0,
    this.catalogCoverageRatio = 0.0,
  });

  final int selectedCount;
  final int matchedTrackCount;
  final int? averageBpm;
  final int? minBpm;
  final int? maxBpm;
  final double aiSynthesizedRatio;
  final double catalogCoverageRatio;

  String get formattedBpmRange {
    if (minBpm != null && maxBpm != null && minBpm != maxBpm) {
      return '$minBpm–$maxBpm';
    }
    if (averageBpm != null) return '$averageBpm BPM';
    return 'Varies';
  }

  factory ArchetypeEquilibriumSummary.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const ArchetypeEquilibriumSummary();
    return ArchetypeEquilibriumSummary(
      selectedCount: (map['selectedCount'] as num?)?.toInt() ?? 0,
      matchedTrackCount: (map['matchedTrackCount'] as num?)?.toInt() ?? 0,
      averageBpm: (map['averageBpm'] as num?)?.toInt(),
      minBpm: (map['minBpm'] as num?)?.toInt(),
      maxBpm: (map['maxBpm'] as num?)?.toInt(),
      aiSynthesizedRatio:
          ((map['aiSynthesizedRatio'] as num?)?.toDouble() ?? 0.0).clamp(
            0.0,
            1.0,
          ),
      catalogCoverageRatio:
          ((map['catalogCoverageRatio'] as num?)?.toDouble() ?? 0.0).clamp(
            0.0,
            1.0,
          ),
    );
  }
}

/// Complete payload returned by `GET /api/v1/discovery/archetypes`.
class SoundArchetypesPayload {
  const SoundArchetypesPayload({
    this.activeTag = 'All',
    this.availableTags = defaultTags,
    this.isPersonalized = false,
    this.favoriteGenres = const <String>[],
    this.selectedArchetypeIds = const <String>[],
    this.totalCatalogTracks = 0,
    this.archetypes = const <SoundArchetypeItem>[],
    this.equilibrium = const ArchetypeEquilibriumSummary(),
  });

  static const List<String> defaultTags = <String>[
    'All',
    'Synthwave',
    'Binaural Focus',
    'Lo-Fi',
    'Acoustic Soul',
    'High Tempo',
    'Neo-Classical',
  ];

  final String activeTag;
  final List<String> availableTags;
  final bool isPersonalized;
  final List<String> favoriteGenres;
  final List<String> selectedArchetypeIds;
  final int totalCatalogTracks;
  final List<SoundArchetypeItem> archetypes;
  final ArchetypeEquilibriumSummary equilibrium;

  factory SoundArchetypesPayload.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawTags = data['availableTags'];
    final rawFavs = data['favoriteGenres'];
    final rawSelected = data['selectedArchetypeIds'];
    final rawArchetypes = data['archetypes'] as Iterable? ?? const <dynamic>[];

    return SoundArchetypesPayload(
      activeTag: data['activeTag'] as String? ?? 'All',
      availableTags: rawTags is List && rawTags.isNotEmpty
          ? rawTags.whereType<String>().toList(growable: false)
          : defaultTags,
      isPersonalized: data['isPersonalized'] as bool? ?? false,
      favoriteGenres: rawFavs is List
          ? rawFavs.whereType<String>().toList(growable: false)
          : const <String>[],
      selectedArchetypeIds: rawSelected is List
          ? rawSelected.whereType<String>().toList(growable: false)
          : const <String>[],
      totalCatalogTracks: (data['totalCatalogTracks'] as num?)?.toInt() ?? 0,
      archetypes: rawArchetypes
          .whereType<Map<String, dynamic>>()
          .map(SoundArchetypeItem.fromMap)
          .toList(growable: false),
      equilibrium: ArchetypeEquilibriumSummary.fromMap(
        data['equilibrium'] as Map<String, dynamic>?,
      ),
    );
  }
}
