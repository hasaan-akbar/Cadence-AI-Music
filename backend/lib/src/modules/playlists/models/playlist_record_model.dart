/// Canonical playlist document stored in MongoDB `playlists`
/// (SRS FR-PL-01..04, FR-LIB-01, BR-001, BR-002).
class PlaylistRecord {
  const PlaylistRecord({
    required this.playlistId,
    required this.ownerId,
    required this.name,
    this.description,
    this.artworkUrl,
    this.artworkMediaId,
    this.visibility = 'private',
    this.trackIds = const <String>[],
    this.totalDurationSeconds = 0,
    this.isAiGenerated = false,
    this.createdAt,
    this.updatedAt,
  });

  final String playlistId;
  final String ownerId;
  final String name;
  final String? description;
  final String? artworkUrl;
  final String? artworkMediaId;
  final String visibility;
  final List<String> trackIds;
  final int totalDurationSeconds;
  final bool isAiGenerated;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isPublic => visibility == 'public';
  DateTime? get effectiveDate => updatedAt ?? createdAt;

  factory PlaylistRecord.fromDocument(Map<String, dynamic> doc) {
    final rawIds = doc['trackIds'];
    final visibilityRaw = (doc['visibility'] as String?)?.trim().toLowerCase();
    final visibility = visibilityRaw == 'public' ? 'public' : 'private';

    return PlaylistRecord(
      playlistId: (doc['playlistId'] as String?) ?? '',
      ownerId: (doc['ownerId'] as String?) ?? '',
      name: (doc['name'] as String?) ?? (doc['title'] as String?) ?? '',
      description: doc['description'] as String?,
      artworkUrl:
          (doc['artworkUrl'] as String?) ??
          (doc['coverUrl'] as String?) ??
          (doc['artworkRef'] as String?),
      artworkMediaId: doc['artworkMediaId'] as String?,
      visibility: visibility,
      trackIds: rawIds is List
          ? rawIds.whereType<String>().toList(growable: false)
          : const <String>[],
      totalDurationSeconds: (doc['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      isAiGenerated: (doc['isAiGenerated'] as bool?) ?? false,
      createdAt: _parseDate(doc['createdAt']),
      updatedAt: _parseDate(doc['updatedAt']),
    );
  }

  Map<String, Object?> toDocument() => <String, Object?>{
    'playlistId': playlistId,
    'ownerId': ownerId,
    'name': name,
    'description': description,
    'artworkUrl': artworkUrl,
    'artworkRef': artworkUrl,
    if (artworkMediaId != null) 'artworkMediaId': artworkMediaId,
    'visibility': visibility,
    'trackIds': trackIds,
    'totalDurationSeconds': totalDurationSeconds,
    'isAiGenerated': isAiGenerated,
    'createdAt': (createdAt ?? DateTime.now().toUtc()).toUtc(),
    'updatedAt': (updatedAt ?? createdAt ?? DateTime.now().toUtc()).toUtc(),
  };

  Map<String, Object?> toApiJson({String? currentUserId}) {
    final owned =
        currentUserId != null &&
        currentUserId.isNotEmpty &&
        ownerId == currentUserId;
    return <String, Object?>{
      'id': playlistId,
      'playlistId': playlistId,
      'ownerId': ownerId,
      'title': name,
      'name': name,
      'description': description,
      'artworkUrl': artworkUrl,
      'artworkRef': artworkUrl,
      'coverUrl': artworkUrl,
      if (artworkMediaId != null) 'artworkMediaId': artworkMediaId,
      'visibility': visibility,
      'isPublic': isPublic,
      'trackIds': trackIds,
      'trackCount': trackIds.length,
      'totalDurationSeconds': totalDurationSeconds,
      'isAiGenerated': isAiGenerated,
      'isOwned': owned,
      if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
      if (effectiveDate != null)
        'updatedAt': effectiveDate!.toUtc().toIso8601String(),
    };
  }
}

DateTime? _parseDate(Object? raw) {
  if (raw is DateTime) return raw.toUtc();
  if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw)?.toUtc();
  return null;
}
