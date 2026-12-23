import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../../security/input_guard.dart';
import '../models/search_models.dart';

/// Repository contract for catalog search across `tracks`, `artists`, `albums`,
/// `playlists`, and user-owned `recent_searches`.
abstract interface class SearchRepositoryContract {
  Future<List<SearchItemModel>> searchTracks(
    String query, {
    SearchTrackCriteria criteria = const SearchTrackCriteria(),
    int limit = 15,
  });
  Future<List<SearchItemModel>> searchArtists(
    String query, {
    String? genre,
    List<String> moods = const <String>[],
    int limit = 10,
  });
  Future<List<SearchItemModel>> searchAlbums(
    String query, {
    String? genre,
    List<String> moods = const <String>[],
    String? timeline,
    int limit = 10,
  });
  Future<List<SearchItemModel>> searchPlaylists(
    String query, {
    String? userId,
    int limit = 10,
  });

  Future<List<RecentSearchRecord>> fetchRecentSearches(
    String userId, {
    int limit = 10,
  });

  Future<RecentSearchRecord> upsertRecentSearch({
    required String searchId,
    required String userId,
    required String query,
    required String category,
  });

  Future<bool> deleteRecentSearch({
    required String userId,
    required String searchId,
  });

  Future<void> clearRecentSearches(String userId);
}

/// MongoDB implementation operating on `tracks`, `artists`, `albums`,
/// `playlists`, and `recent_searches`.
class MongoSearchRepository implements SearchRepositoryContract {
  const MongoSearchRepository(this._connection);

  final MongoConnection _connection;

  static Map<String, Object?> _regexMatch(String query) {
    return <String, Object?>{
      r'$regex': InputGuard.escapeRegexLiteral(query, maxLength: 80),
      r'$options': 'i',
    };
  }

  static Map<String, Object?>? _timelineFilter(
    String? timeline, {
    bool supportsCreatedAt = true,
  }) {
    final now = DateTime.now().toUtc();
    switch (timeline) {
      case 'this_year':
        final startOfYear = DateTime.utc(now.year, 1, 1);
        return supportsCreatedAt
            ? <String, Object?>{
                r'$or': <Map<String, Object?>>[
                  <String, Object?>{'releaseYear': now.year},
                  <String, Object?>{
                    'createdAt': <String, Object?>{r'$gte': startOfYear},
                  },
                ],
              }
            : <String, Object?>{'releaseYear': now.year};
      case 'last_30d':
        final cutoff = now.subtract(const Duration(days: 30));
        return supportsCreatedAt
            ? <String, Object?>{
                r'$or': <Map<String, Object?>>[
                  <String, Object?>{
                    'createdAt': <String, Object?>{r'$gte': cutoff},
                  },
                  <String, Object?>{'releaseYear': now.year},
                ],
              }
            : <String, Object?>{'releaseYear': now.year};
      case '2020_2023':
        return <String, Object?>{
          'releaseYear': <String, Object?>{r'$gte': 2020, r'$lte': 2023},
        };
      default:
        return null;
    }
  }

  @override
  Future<List<SearchItemModel>> searchTracks(
    String query, {
    SearchTrackCriteria criteria = const SearchTrackCriteria(),
    int limit = 15,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.tracks);
    final filters = <Map<String, Object?>>[];
    if (query.isNotEmpty) {
      final pattern = _regexMatch(query);
      filters.add(<String, Object?>{
        r'$or': <Map<String, Object?>>[
          <String, Object?>{'title': pattern},
          <String, Object?>{'artistName': pattern},
          <String, Object?>{'albumTitle': pattern},
          <String, Object?>{'genres': pattern},
          <String, Object?>{'tags': pattern},
          <String, Object?>{'moods': pattern},
          <String, Object?>{'categories': pattern},
        ],
      });
    }
    if (criteria.genre != null && criteria.genre!.isNotEmpty) {
      filters.add(<String, Object?>{'genres': _regexMatch(criteria.genre!)});
    }
    if (criteria.minBpm != null || criteria.maxBpm != null) {
      final bpmRange = <String, Object?>{
        if (criteria.minBpm != null) r'$gte': criteria.minBpm,
        if (criteria.maxBpm != null) r'$lte': criteria.maxBpm,
      };
      filters.add(<String, Object?>{'bpm': bpmRange});
    }
    if (criteria.tuningHz != null) {
      final hz = criteria.tuningHz!;
      filters.add(<String, Object?>{
        r'$or': <Map<String, Object?>>[
          <String, Object?>{'tuningHz': hz},
          <String, Object?>{'tags': _regexMatch('${hz}Hz')},
          <String, Object?>{'tags': _regexMatch('$hz Hz')},
        ],
      });
    }
    if (criteria.aiOnly) {
      filters.add(<String, Object?>{'isAiSynthesized': true});
    }
    if (criteria.losslessOnly) {
      filters.add(<String, Object?>{
        r'$or': <Map<String, Object?>>[
          <String, Object?>{'isLossless': true},
          <String, Object?>{'audioQuality': _regexMatch('lossless')},
          <String, Object?>{'tags': _regexMatch('lossless')},
          <String, Object?>{'tags': _regexMatch('hi-res')},
        ],
      });
    }
    if (criteria.instrumentalOnly) {
      filters.add(<String, Object?>{
        r'$or': <Map<String, Object?>>[
          <String, Object?>{'isInstrumental': true},
          <String, Object?>{'tags': _regexMatch('instrumental')},
        ],
      });
    }
    if (criteria.moods.isNotEmpty) {
      final moodClauses = <Map<String, Object?>>[];
      for (final mood in criteria.moods) {
        final pattern = _regexMatch(mood);
        moodClauses.add(<String, Object?>{'moods': pattern});
        moodClauses.add(<String, Object?>{'tags': pattern});
        moodClauses.add(<String, Object?>{'genres': pattern});
      }
      filters.add(<String, Object?>{r'$or': moodClauses});
    }
    if (criteria.requiredTags.isNotEmpty) {
      final tagClauses = <Map<String, Object?>>[];
      for (final tag in criteria.requiredTags) {
        final pattern = _regexMatch(tag);
        tagClauses.add(<String, Object?>{'tags': pattern});
        tagClauses.add(<String, Object?>{'categories': pattern});
      }
      filters.add(<String, Object?>{r'$or': tagClauses});
    }
    final timelineClause = _timelineFilter(criteria.timeline);
    if (timelineClause != null) {
      filters.add(timelineClause);
    }

    final selector = filters.isEmpty
        ? <String, Object?>{}
        : (filters.length == 1
              ? filters.first
              : <String, Object?>{r'$and': filters});

    final docs = await collection.find(selector).take(limit).toList();

    return docs
        .map((doc) {
          final genres = _stringList(doc['genres']);
          final artistName = (doc['artistName'] as String?) ?? 'Unknown Artist';
          final albumTitle = doc['albumTitle'] as String?;
          final trendingScore = (doc['trendingScore'] as num?)?.toInt() ?? 0;
          final playCount = (doc['playCount'] as num?)?.toInt() ?? 0;
          return SearchItemModel(
            id: (doc['trackId'] as String?) ?? '',
            title: (doc['title'] as String?) ?? '',
            subtitle: albumTitle != null && albumTitle.isNotEmpty
                ? '$artistName • $albumTitle'
                : artistName,
            type: 'track',
            imageUrl: doc['artworkUrl'] as String?,
            artistId: doc['artistId'] as String?,
            artistName: artistName,
            albumId: doc['albumId'] as String?,
            audioUrl: doc['audioUrl'] as String?,
            durationSeconds: (doc['durationSeconds'] as num?)?.toInt() ?? 0,
            genres: genres,
            tags: _stringList(doc['tags']),
            moods: _stringList(doc['moods']),
            bpm: (doc['bpm'] as num?)?.toInt(),
            tuningHz: (doc['tuningHz'] as num?)?.toInt(),
            releaseYear: (doc['releaseYear'] as num?)?.toInt(),
            isAiSynthesized: (doc['isAiSynthesized'] as bool?) ?? false,
            isLossless: (doc['isLossless'] as bool?) ?? false,
            isInstrumental: (doc['isInstrumental'] as bool?) ?? false,
            popularityScore: trendingScore > 0 ? trendingScore : playCount,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<List<SearchItemModel>> searchArtists(
    String query, {
    String? genre,
    List<String> moods = const <String>[],
    int limit = 10,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.artists);
    final filters = <Map<String, Object?>>[];
    if (query.isNotEmpty) {
      final pattern = _regexMatch(query);
      filters.add(<String, Object?>{
        r'$or': <Map<String, Object?>>[
          <String, Object?>{'name': pattern},
          <String, Object?>{'genres': pattern},
        ],
      });
    }
    if (genre != null && genre.isNotEmpty) {
      filters.add(<String, Object?>{'genres': _regexMatch(genre)});
    }
    if (moods.isNotEmpty) {
      filters.add(<String, Object?>{
        r'$or': moods
            .map((m) => <String, Object?>{'genres': _regexMatch(m)})
            .toList(growable: false),
      });
    }
    final selector = filters.isEmpty
        ? <String, Object?>{}
        : (filters.length == 1
              ? filters.first
              : <String, Object?>{r'$and': filters});

    final docs = await collection.find(selector).take(limit).toList();

    return docs
        .map((doc) {
          final genres = _stringList(doc['genres']);
          return SearchItemModel(
            id: (doc['artistId'] as String?) ?? '',
            title: (doc['name'] as String?) ?? '',
            subtitle: genres.isNotEmpty ? genres.take(2).join(' • ') : 'Artist',
            type: 'artist',
            imageUrl: doc['imageUrl'] as String?,
            genres: genres,
            popularityScore: (doc['monthlyListeners'] as num?)?.toInt() ?? 0,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<List<SearchItemModel>> searchAlbums(
    String query, {
    String? genre,
    List<String> moods = const <String>[],
    String? timeline,
    int limit = 10,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.albums);
    final filters = <Map<String, Object?>>[];
    if (query.isNotEmpty) {
      final pattern = _regexMatch(query);
      filters.add(<String, Object?>{
        r'$or': <Map<String, Object?>>[
          <String, Object?>{'title': pattern},
          <String, Object?>{'artistName': pattern},
          <String, Object?>{'genres': pattern},
        ],
      });
    }
    if (genre != null && genre.isNotEmpty) {
      filters.add(<String, Object?>{'genres': _regexMatch(genre)});
    }
    if (moods.isNotEmpty) {
      filters.add(<String, Object?>{
        r'$or': moods
            .map((m) => <String, Object?>{'genres': _regexMatch(m)})
            .toList(growable: false),
      });
    }
    final timelineClause = _timelineFilter(timeline, supportsCreatedAt: false);
    if (timelineClause != null) {
      filters.add(timelineClause);
    }
    final selector = filters.isEmpty
        ? <String, Object?>{}
        : (filters.length == 1
              ? filters.first
              : <String, Object?>{r'$and': filters});

    final docs = await collection.find(selector).take(limit).toList();

    return docs
        .map((doc) {
          final artistName = (doc['artistName'] as String?) ?? 'Album';
          final releaseYear = (doc['releaseYear'] as num?)?.toInt();
          return SearchItemModel(
            id: (doc['albumId'] as String?) ?? '',
            title: (doc['title'] as String?) ?? '',
            subtitle: releaseYear != null
                ? '$artistName • $releaseYear'
                : artistName,
            type: 'album',
            imageUrl: doc['coverUrl'] as String?,
            artistId: doc['artistId'] as String?,
            artistName: artistName,
            genres: _stringList(doc['genres']),
            releaseYear: releaseYear,
            popularityScore: releaseYear ?? 0,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<List<SearchItemModel>> searchPlaylists(
    String query, {
    String? userId,
    int limit = 10,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.playlists);
    final pattern = _regexMatch(query);

    // Enforce visibility & ownership: public playlists or user-owned playlists.
    final visibilityFilter = userId != null && userId.isNotEmpty
        ? <Map<String, Object?>>[
            <String, Object?>{'visibility': 'public'},
            <String, Object?>{'ownerId': userId},
          ]
        : <Map<String, Object?>>[
            <String, Object?>{'visibility': 'public'},
          ];

    final docs = await collection
        .find(<String, Object?>{
          r'$and': <Map<String, Object?>>[
            <String, Object?>{r'$or': visibilityFilter},
            <String, Object?>{
              r'$or': <Map<String, Object?>>[
                <String, Object?>{'name': pattern},
                <String, Object?>{'description': pattern},
              ],
            },
          ],
        })
        .take(limit)
        .toList();

    return docs
        .map((doc) {
          final rawTracks = doc['trackIds'];
          final count = rawTracks is List ? rawTracks.length : 0;
          return SearchItemModel(
            id: (doc['playlistId'] as String?) ?? '',
            title: (doc['name'] as String?) ?? '',
            subtitle: count > 0 ? '$count tracks' : 'Playlist',
            type: 'playlist',
            imageUrl: doc['artworkUrl'] as String?,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<List<RecentSearchRecord>> fetchRecentSearches(
    String userId, {
    int limit = 10,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.recentSearches,
    );
    final docs = await collection
        .find(
          where
              .eq('userId', userId)
              .sortBy('createdAt', descending: true)
              .limit(limit),
        )
        .toList();

    return docs
        .map((doc) {
          final rawCreated = doc['createdAt'];
          final createdAt = rawCreated is DateTime
              ? rawCreated.toUtc()
              : (rawCreated is String
                    ? DateTime.tryParse(rawCreated)?.toUtc() ??
                          DateTime.now().toUtc()
                    : DateTime.now().toUtc());
          return RecentSearchRecord(
            searchId: (doc['searchId'] as String?) ?? '',
            userId: (doc['userId'] as String?) ?? userId,
            query: (doc['query'] as String?) ?? '',
            category: (doc['category'] as String?) ?? 'all',
            createdAt: createdAt,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<RecentSearchRecord> upsertRecentSearch({
    required String searchId,
    required String userId,
    required String query,
    required String category,
  }) async {
    final now = DateTime.now().toUtc();
    final cleaned = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    final normalized = cleaned.toLowerCase();
    final collection = await _connection.getCollection(
      DatabaseCollections.recentSearches,
    );

    final existing = await collection.findOne(
      where.eq('userId', userId).eq('normalizedQuery', normalized),
    );
    if (existing != null) {
      final existingId = (existing['searchId'] as String?) ?? searchId;
      await collection.updateOne(
        where.eq('userId', userId).eq('normalizedQuery', normalized),
        modify
            .set('query', cleaned)
            .set('category', category)
            .set('createdAt', now),
      );
      return RecentSearchRecord(
        searchId: existingId,
        userId: userId,
        query: cleaned,
        category: category,
        createdAt: now,
      );
    }

    await collection.insertOne(<String, Object?>{
      'searchId': searchId,
      'userId': userId,
      'query': cleaned,
      'normalizedQuery': normalized,
      'category': category,
      'createdAt': now,
    });
    return RecentSearchRecord(
      searchId: searchId,
      userId: userId,
      query: cleaned,
      category: category,
      createdAt: now,
    );
  }

  @override
  Future<bool> deleteRecentSearch({
    required String userId,
    required String searchId,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.recentSearches,
    );
    final result = await collection.deleteOne(
      where.eq('userId', userId).eq('searchId', searchId),
    );
    return result.nRemoved > 0;
  }

  @override
  Future<void> clearRecentSearches(String userId) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.recentSearches,
    );
    await collection.deleteMany(where.eq('userId', userId));
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const <String>[];
    return raw.whereType<String>().toList(growable: false);
  }
}
