/// Canonical or user-owned AI Radio station document stored in MongoDB
/// `radio_stations` (SRS Screen 03, §10.1, BR-001, BR-002).
class RadioStationRecord {
  const RadioStationRecord({
    required this.stationId,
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
    this.minBpm,
    this.maxBpm,
    this.noveltyRatio = 65,
    this.isFeatured = false,
    this.visibility = 'public',
    this.ownerId,
    this.createdAt,
    this.updatedAt,
  });

  final String stationId;
  final String name;

  /// Category key: `curated`, `artist_radio`, `focus`, `generative`, `custom`.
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
  final int? minBpm;
  final int? maxBpm;
  final int noveltyRatio;
  final bool isFeatured;
  final String visibility; // 'public' | 'private'
  final String? ownerId;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isPublic => visibility == 'public';

  bool isOwnedBy(String? userId) =>
      userId != null && userId.isNotEmpty && ownerId == userId;

  String get resolvedCategoryLabel {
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

  factory RadioStationRecord.fromDocument(Map<String, dynamic> doc) {
    return RadioStationRecord(
      stationId: (doc['stationId'] as String?) ?? '',
      name: (doc['name'] as String?) ?? '',
      category: (doc['category'] as String?) ?? 'curated',
      categoryLabel: doc['categoryLabel'] as String?,
      description: doc['description'] as String?,
      coverUrl: doc['coverUrl'] as String?,
      tagLabel: doc['tagLabel'] as String?,
      seedPrompt: doc['seedPrompt'] as String?,
      artistId: doc['artistId'] as String?,
      genres: _stringList(doc['genres']),
      moods: _stringList(doc['moods']),
      trackIds: _stringList(doc['trackIds']),
      minBpm: (doc['minBpm'] as num?)?.toInt(),
      maxBpm: (doc['maxBpm'] as num?)?.toInt(),
      noveltyRatio: (doc['noveltyRatio'] as num?)?.toInt() ?? 65,
      isFeatured: (doc['isFeatured'] as bool?) ?? false,
      visibility: (doc['visibility'] as String?) ?? 'public',
      ownerId: doc['ownerId'] as String?,
      createdAt: _parseDate(doc['createdAt']),
      updatedAt: _parseDate(doc['updatedAt']),
    );
  }

  Map<String, dynamic> toDocument() {
    final now = DateTime.now().toUtc();
    return <String, dynamic>{
      'stationId': stationId,
      'name': name,
      'category': category,
      'categoryLabel': resolvedCategoryLabel,
      if (description != null) 'description': description,
      if (coverUrl != null) 'coverUrl': coverUrl,
      if (tagLabel != null) 'tagLabel': tagLabel,
      if (seedPrompt != null) 'seedPrompt': seedPrompt,
      if (artistId != null) 'artistId': artistId,
      'genres': genres,
      'moods': moods,
      'trackIds': trackIds,
      if (minBpm != null) 'minBpm': minBpm,
      if (maxBpm != null) 'maxBpm': maxBpm,
      'noveltyRatio': noveltyRatio,
      'isFeatured': isFeatured,
      'visibility': visibility,
      'ownerId': ownerId,
      'createdAt': (createdAt ?? now).toUtc(),
      'updatedAt': (updatedAt ?? now).toUtc(),
    };
  }

  Map<String, Object?> toApiJson({
    String? currentUserId,
    int? resolvedTrackCount,
  }) {
    final count = resolvedTrackCount ?? trackIds.length;
    return <String, Object?>{
      'id': stationId,
      'stationId': stationId,
      'name': name,
      'category': category,
      'categoryLabel': resolvedCategoryLabel,
      'description': description,
      'coverUrl': coverUrl,
      'tagLabel': tagLabel,
      'seedPrompt': seedPrompt,
      'artistId': artistId,
      'genres': genres,
      'moods': moods,
      'trackIds': trackIds,
      'trackCount': count,
      'minBpm': minBpm,
      'maxBpm': maxBpm,
      'noveltyRatio': noveltyRatio,
      'isFeatured': isFeatured,
      'visibility': visibility,
      'isOwned': isOwnedBy(currentUserId),
      if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
      if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
    };
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const <String>[];
    return raw.whereType<String>().toList(growable: false);
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }
}
