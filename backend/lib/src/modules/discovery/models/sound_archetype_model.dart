/// Blueprint describing a documented Cadence AI Sound Archetype category
/// aligned with SRS Screen 35 and Stitch discovery design tokens.
class SoundArchetypeDefinition {
  const SoundArchetypeDefinition({
    required this.id,
    required this.name,
    required this.archetypeTitle,
    required this.genreKey,
    required this.eyebrow,
    required this.description,
    required this.tags,
    required this.matchKeywords,
    required this.accent,
    required this.iconKey,
  });

  final String id;
  final String name;
  final String archetypeTitle;
  final String genreKey;
  final String eyebrow;
  final String description;
  final List<String> tags;
  final List<String> matchKeywords;
  final String accent;
  final String iconKey;
}

/// Serialized Sound Archetype record enriched with real MongoDB catalog tracks
/// and authenticated user preference signals.
class SoundArchetypeItemModel {
  const SoundArchetypeItemModel({
    required this.id,
    required this.name,
    required this.archetypeTitle,
    required this.genreKey,
    required this.eyebrow,
    required this.description,
    required this.tags,
    required this.accent,
    required this.iconKey,
    required this.isSelected,
    required this.trackCount,
    required this.aiTrackCount,
    required this.matchReason,
    this.averageBpm,
    this.previewTracks = const <Map<String, Object?>>[],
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
  final List<Map<String, Object?>> previewTracks;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'archetypeTitle': archetypeTitle,
    'genreKey': genreKey,
    'eyebrow': eyebrow,
    'description': description,
    'tags': tags,
    'accent': accent,
    'iconKey': iconKey,
    'isSelected': isSelected,
    'trackCount': trackCount,
    'aiTrackCount': aiTrackCount,
    'matchReason': matchReason,
    'averageBpm': ?averageBpm,
    'previewTracks': previewTracks,
  };
}

/// Complete response payload for `GET /api/v1/discovery/archetypes`.
class SoundArchetypesResponseModel {
  const SoundArchetypesResponseModel({
    required this.activeTag,
    required this.availableTags,
    required this.isPersonalized,
    required this.favoriteGenres,
    required this.selectedArchetypeIds,
    required this.totalCatalogTracks,
    required this.archetypes,
    required this.equilibrium,
  });

  final String activeTag;
  final List<String> availableTags;
  final bool isPersonalized;
  final List<String> favoriteGenres;
  final List<String> selectedArchetypeIds;
  final int totalCatalogTracks;
  final List<SoundArchetypeItemModel> archetypes;
  final Map<String, Object?> equilibrium;

  Map<String, Object?> toJson() => <String, Object?>{
    'activeTag': activeTag,
    'availableTags': availableTags,
    'dataSource': 'catalog',
    'isPersonalized': isPersonalized,
    'favoriteGenres': favoriteGenres,
    'selectedArchetypeIds': selectedArchetypeIds,
    'totalCatalogTracks': totalCatalogTracks,
    'archetypes': archetypes.map((a) => a.toJson()).toList(growable: false),
    'equilibrium': equilibrium,
  };
}
