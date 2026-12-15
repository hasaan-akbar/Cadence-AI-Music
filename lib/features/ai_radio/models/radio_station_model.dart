import '../../music_player/models/track_model.dart';

/// Represents a continuous AI-curated or custom prompt radio station.
class RadioStationModel {
  const RadioStationModel({
    required this.id,
    required this.name,
    required this.category,
    this.categoryLabel,
    this.description,
    this.coverUrl,
    this.tagLabel,
    this.seedPrompt,
    this.artistId,
    this.genres = const <String>[],
    this.moods = const <String>[],
    this.trackIds = const <String>[],
    this.trackCount = 0,
    this.minBpm,
    this.maxBpm,
    this.noveltyRatio = 65,
    this.isFeatured = false,
    this.visibility = 'public',
    this.isOwned = false,
  });

  final String id;
  final String name;
  final String category;
  final String? categoryLabel;
  final String? description;
  final String? coverUrl;
  final String? tagLabel;
  final String? seedPrompt;
  final String? artistId;
  final List<String> genres;
  final List<String> moods;
  final List<String> trackIds;
  final int trackCount;
  final int? minBpm;
  final int? maxBpm;
  final int noveltyRatio;
  final bool isFeatured;
  final String visibility;
  final bool isOwned;

  int get resolvedTrackCount => trackCount > 0 ? trackCount : trackIds.length;

  String? get bpmRangeLabel {
    if (minBpm != null && maxBpm != null) {
      return '$minBpm–$maxBpm BPM';
    }
    if (minBpm != null) return '$minBpm+ BPM';
    if (maxBpm != null) return 'Up to $maxBpm BPM';
    return null;
  }

  String get displayCategoryLabel {
    if (categoryLabel != null && categoryLabel!.trim().isNotEmpty) {
      return categoryLabel!.trim();
    }
    switch (category) {
      case 'artist_radio':
        return 'Artist & Seed Radios';
      case 'focus':
        return 'Focus & Ambient';
      case 'generative':
        return 'Live Generative';
      case 'custom':
        return 'Your Custom Stations';
      default:
        return 'Curated Frequencies';
    }
  }

  factory RadioStationModel.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    final rawMoods = map['moods'];
    final rawTrackIds = map['trackIds'];
    final trackIds = rawTrackIds is List
        ? rawTrackIds.whereType<String>().toList(growable: false)
        : const <String>[];
    return RadioStationModel(
      id: (map['id'] as String?) ?? (map['stationId'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      category: (map['category'] as String?) ?? 'curated',
      categoryLabel: map['categoryLabel'] as String?,
      description: map['description'] as String?,
      coverUrl: map['coverUrl'] as String?,
      tagLabel: map['tagLabel'] as String?,
      seedPrompt: map['seedPrompt'] as String?,
      artistId: map['artistId'] as String?,
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      moods: rawMoods is List
          ? rawMoods.whereType<String>().toList(growable: false)
          : const <String>[],
      trackIds: trackIds,
      trackCount: (map['trackCount'] as num?)?.toInt() ?? trackIds.length,
      minBpm: (map['minBpm'] as num?)?.toInt(),
      maxBpm: (map['maxBpm'] as num?)?.toInt(),
      noveltyRatio: (map['noveltyRatio'] as num?)?.toInt() ?? 65,
      isFeatured: (map['isFeatured'] as bool?) ?? false,
      visibility: (map['visibility'] as String?) ?? 'public',
      isOwned: (map['isOwned'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'category': category,
      'categoryLabel': categoryLabel,
      'description': description,
      'coverUrl': coverUrl,
      'tagLabel': tagLabel,
      'seedPrompt': seedPrompt,
      'artistId': artistId,
      'genres': genres,
      'moods': moods,
      'trackIds': trackIds,
      'trackCount': trackCount,
      'minBpm': minBpm,
      'maxBpm': maxBpm,
      'noveltyRatio': noveltyRatio,
      'isFeatured': isFeatured,
      'visibility': visibility,
      'isOwned': isOwned,
    };
  }
}

/// Filterable station category metadata returned by `GET /api/v1/radio/stations`.
class RadioCategorySummary {
  const RadioCategorySummary({
    required this.key,
    required this.label,
    required this.count,
  });

  final String key;
  final String label;
  final int count;

  factory RadioCategorySummary.fromMap(Map<String, dynamic> map) {
    return RadioCategorySummary(
      key: (map['key'] as String?) ?? 'all',
      label: (map['label'] as String?) ?? 'All Stations',
      count: (map['count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Payload returned by `GET /api/v1/radio/stations`.
class RadioStationsHubPayload {
  const RadioStationsHubPayload({
    this.stations = const <RadioStationModel>[],
    this.featured,
    this.categories = const <RadioCategorySummary>[],
    this.activeCategory = 'all',
    this.isAuthenticated = false,
  });

  final List<RadioStationModel> stations;
  final RadioStationModel? featured;
  final List<RadioCategorySummary> categories;
  final String activeCategory;
  final bool isAuthenticated;

  factory RadioStationsHubPayload.fromMap(Map<String, dynamic> map) {
    final rawStations = map['stations'];
    final rawCategories = map['categories'];
    final rawFeatured = map['featured'];

    final stations = rawStations is List
        ? rawStations
              .whereType<Map>()
              .map(
                (item) =>
                    RadioStationModel.fromMap(Map<String, dynamic>.from(item)),
              )
              .toList(growable: false)
        : const <RadioStationModel>[];

    final categories = rawCategories is List
        ? rawCategories
              .whereType<Map>()
              .map(
                (item) => RadioCategorySummary.fromMap(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <RadioCategorySummary>[];

    return RadioStationsHubPayload(
      stations: stations,
      featured: rawFeatured is Map
          ? RadioStationModel.fromMap(Map<String, dynamic>.from(rawFeatured))
          : null,
      categories: categories,
      activeCategory: (map['activeCategory'] as String?) ?? 'all',
      isAuthenticated: (map['isAuthenticated'] as bool?) ?? false,
    );
  }
}

/// Payload returned by `GET /api/v1/radio/stations/<stationId>` and
/// `POST /api/v1/radio/stations` containing the station and its playable tracks.
class RadioStationPlaybackPayload {
  const RadioStationPlaybackPayload({
    required this.station,
    this.tracks = const <TrackModel>[],
  });

  final RadioStationModel station;
  final List<TrackModel> tracks;

  factory RadioStationPlaybackPayload.fromMap(Map<String, dynamic> map) {
    final rawStation = map['station'];
    final rawTracks = map['tracks'];

    final station = rawStation is Map
        ? RadioStationModel.fromMap(Map<String, dynamic>.from(rawStation))
        : RadioStationModel.fromMap(map);

    final tracks = rawTracks is List
        ? rawTracks
              .whereType<Map>()
              .map(
                (item) => TrackModel.fromMap(Map<String, dynamic>.from(item)),
              )
              .toList(growable: false)
        : const <TrackModel>[];

    return RadioStationPlaybackPayload(station: station, tracks: tracks);
  }
}
