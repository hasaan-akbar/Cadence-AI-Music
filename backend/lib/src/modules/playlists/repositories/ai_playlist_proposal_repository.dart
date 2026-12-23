import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';

/// Canonical catalog track candidate read from MongoDB `tracks` for AI playlist
/// proposal generation.
class ProposalCatalogTrack {
  const ProposalCatalogTrack({
    required this.trackId,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumId,
    this.albumTitle,
    this.audioUrl = '',
    this.artworkUrl,
    this.durationSeconds = 0,
    this.language = 'en',
    this.genres = const <String>[],
    this.moods = const <String>[],
    this.tags = const <String>[],
    this.categories = const <String>[],
    this.bpm,
    this.isLossless = false,
    this.isInstrumental = false,
    this.hasStems = false,
    this.audioQuality,
    this.trendingScore = 0,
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
  final String language;
  final List<String> genres;
  final List<String> moods;
  final List<String> tags;
  final List<String> categories;
  final int? bpm;
  final bool isLossless;
  final bool isInstrumental;
  final bool hasStems;
  final String? audioQuality;
  final int trendingScore;

  factory ProposalCatalogTrack.fromDocument(Map<String, dynamic> doc) {
    final tags = _stringList(doc['tags']);
    final lowerTags = tags.map((t) => t.toLowerCase()).toList(growable: false);
    final audioQuality = doc['audioQuality'] as String?;
    final lowerQuality = audioQuality?.toLowerCase() ?? '';

    final isLossless =
        (doc['isLossless'] as bool?) == true ||
        lowerQuality.contains('lossless') ||
        lowerQuality.contains('flac') ||
        lowerTags.any((t) => t.contains('lossless') || t.contains('hi-res'));

    final isInstrumental =
        (doc['isInstrumental'] as bool?) == true ||
        lowerTags.any((t) => t.contains('instrumental'));

    final hasStems =
        (doc['hasStems'] as bool?) == true ||
        (doc['stemsAvailable'] as bool?) == true ||
        lowerTags.any((t) => t.contains('stems'));

    return ProposalCatalogTrack(
      trackId: (doc['trackId'] as String?) ?? '',
      title: (doc['title'] as String?) ?? '',
      artistId: (doc['artistId'] as String?) ?? '',
      artistName: (doc['artistName'] as String?) ?? 'Unknown Artist',
      albumId: doc['albumId'] as String?,
      albumTitle: doc['albumTitle'] as String?,
      audioUrl: (doc['audioUrl'] as String?) ?? '',
      artworkUrl: doc['artworkUrl'] as String?,
      durationSeconds: (doc['durationSeconds'] as num?)?.toInt() ?? 0,
      language: (doc['language'] as String?) ?? 'en',
      genres: _stringList(doc['genres']),
      moods: _stringList(doc['moods']),
      tags: tags,
      categories: _stringList(doc['categories']),
      bpm: (doc['bpm'] as num?)?.toInt(),
      isLossless: isLossless,
      isInstrumental: isInstrumental,
      hasStems: hasStems,
      audioQuality: audioQuality,
      trendingScore: (doc['trendingScore'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, Object?> toProposalJson({
    required bool isLiked,
    required String matchReason,
  }) {
    return <String, Object?>{
      'id': trackId,
      'trackId': trackId,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'audioUrl': audioUrl,
      'artworkUrl': artworkUrl,
      'durationSeconds': durationSeconds,
      'language': language,
      'genres': genres,
      'moods': moods,
      'bpm': bpm,
      'isLossless': isLossless,
      'isInstrumental': isInstrumental,
      'hasStems': hasStems,
      if (audioQuality != null) 'audioQuality': audioQuality,
      'isLiked': isLiked,
      'matchReason': matchReason,
    };
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const <String>[];
    return raw.whereType<String>().toList(growable: false);
  }
}

/// Read-only repository contract querying canonical MongoDB `tracks` and
/// owner-scoped `liked_tracks` to build real, non-fabricated playlist proposals.
abstract interface class AiPlaylistProposalRepository {
  Future<List<ProposalCatalogTrack>> fetchCandidateTracks({
    required bool losslessOnly,
    required bool instrumentalOnly,
    required bool customStemsOnly,
    int limit = 120,
  });

  Future<Set<String>> fetchUserLikedTrackIds(String userId);
}

/// MongoDB implementation reusing canonical `tracks` and `liked_tracks`
/// collections without creating redundant collections or indexes.
class MongoAiPlaylistProposalRepository
    implements AiPlaylistProposalRepository {
  const MongoAiPlaylistProposalRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<ProposalCatalogTrack>> fetchCandidateTracks({
    required bool losslessOnly,
    required bool instrumentalOnly,
    required bool customStemsOnly,
    int limit = 120,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.tracks);
    final filters = <Map<String, Object?>>[];

    if (losslessOnly) {
      filters.add(<String, Object?>{
        r'$or': <Map<String, Object?>>[
          <String, Object?>{'isLossless': true},
          <String, Object?>{
            'audioQuality': <String, Object?>{
              r'$regex': 'lossless|flac',
              r'$options': 'i',
            },
          },
          <String, Object?>{
            'tags': <String, Object?>{
              r'$regex': 'lossless|hi-res',
              r'$options': 'i',
            },
          },
        ],
      });
    }

    if (instrumentalOnly) {
      filters.add(<String, Object?>{
        r'$or': <Map<String, Object?>>[
          <String, Object?>{'isInstrumental': true},
          <String, Object?>{
            'tags': <String, Object?>{
              r'$regex': 'instrumental',
              r'$options': 'i',
            },
          },
        ],
      });
    }

    if (customStemsOnly) {
      filters.add(<String, Object?>{
        r'$or': <Map<String, Object?>>[
          <String, Object?>{'hasStems': true},
          <String, Object?>{'stemsAvailable': true},
          <String, Object?>{
            'tags': <String, Object?>{r'$regex': 'stems', r'$options': 'i'},
          },
        ],
      });
    }

    final selector = filters.isEmpty
        ? <String, Object?>{}
        : (filters.length == 1
              ? filters.first
              : <String, Object?>{r'$and': filters});

    final docs = await collection.find(selector).take(limit).toList();
    return docs
        .map(ProposalCatalogTrack.fromDocument)
        .where((track) => track.trackId.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<Set<String>> fetchUserLikedTrackIds(String userId) async {
    if (userId.isEmpty) return const <String>{};
    final liked = await _connection.getCollection(DatabaseCollections.likedTracks);
    final docs = await liked.find(where.eq('userId', userId)).toList();
    return docs.map((d) => d['trackId']).whereType<String>().toSet();
  }
}
