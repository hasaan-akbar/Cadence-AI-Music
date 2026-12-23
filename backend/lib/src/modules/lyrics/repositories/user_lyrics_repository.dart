import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../models/user_lyrics_model.dart';

/// Result of an optimistic-concurrency update attempt.
enum UserLyricsUpdateStatus { updated, notFound, versionConflict }

class UserLyricsUpdateOutcome {
  const UserLyricsUpdateOutcome({required this.status, this.record});

  final UserLyricsUpdateStatus status;
  final UserLyricsRecord? record;
}

/// Persistence contract for user-owned personal lyrics in MongoDB `user_lyrics`.
abstract interface class UserLyricsRepository {
  Future<UserLyricsRecord> create(UserLyricsRecord record);

  Future<UserLyricsPageResult> listByUser({
    required String userId,
    required int page,
    required int limit,
    String? search,
    String sort = 'updated_desc',
    bool favoritesOnly = false,
  });

  Future<UserLyricsRecord?> findByIdForUser({
    required String lyricsId,
    required String userId,
  });

  Future<UserLyricsUpdateOutcome> updateForUser({
    required UserLyricsRecord updatedRecord,
    int? expectedVersion,
  });

  Future<bool> deleteForUser({
    required String lyricsId,
    required String userId,
  });

  Future<UserLyricsRecord?> updateFavoriteForUser({
    required String lyricsId,
    required String userId,
    required bool isFavorite,
    required DateTime updatedAt,
  });
}

/// MongoDB Atlas repository backed by the shared [MongoConnection] and the
/// `user_lyrics` collection in `cadence_music`.
class MongoUserLyricsRepository implements UserLyricsRepository {
  const MongoUserLyricsRepository(this._connection);

  final MongoConnection _connection;

  DbCollection _collection() {
    try {
      return _connection.collection(DatabaseCollections.userLyrics);
    } on StateError {
      throw const ServiceUnavailableException(
        'Database service is temporarily unavailable.',
        'database_unavailable',
      );
    }
  }

  Future<T> _guardMongo<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ServiceUnavailableException(
        'Database service is temporarily unavailable.',
        'database_unavailable',
      );
    }
  }

  @override
  Future<UserLyricsRecord> create(UserLyricsRecord record) {
    return _guardMongo(() async {
      await _collection().insertOne(record.toMongoMap());
      return record;
    });
  }

  @override
  Future<UserLyricsPageResult> listByUser({
    required String userId,
    required int page,
    required int limit,
    String? search,
    String sort = 'updated_desc',
    bool favoritesOnly = false,
  }) {
    return _guardMongo(() async {
      final filter = <String, dynamic>{'userId': userId};
      if (favoritesOnly) {
        filter['isFavorite'] = true;
      }

      final trimmedSearch = search?.trim() ?? '';
      if (trimmedSearch.isNotEmpty) {
        final escaped = RegExp.escape(trimmedSearch);
        final regex = <String, dynamic>{r'$regex': escaped, r'$options': 'i'};
        filter[r'$or'] = <Map<String, dynamic>>[
          <String, dynamic>{'title': regex},
          <String, dynamic>{'artist': regex},
          <String, dynamic>{'album': regex},
          <String, dynamic>{'tags': regex},
        ];
      }

      final sortField = switch (sort) {
        'created_desc' => 'createdAt',
        'created_asc' => 'createdAt',
        'title_asc' => 'title',
        'title_desc' => 'title',
        'updated_asc' => 'updatedAt',
        _ => 'updatedAt',
      };
      final descending = switch (sort) {
        'created_asc' || 'title_asc' || 'updated_asc' => false,
        _ => true,
      };

      final collection = _collection();
      final total = await collection.count(filter);
      final skip = (page - 1) * limit;

      final selector = SelectorBuilder()
        ..raw(filter)
        ..sortBy(sortField, descending: descending)
        ..skip(skip)
        ..limit(limit);

      final docs = await collection.find(selector).toList();
      final items = docs
          .map((doc) => UserLyricsRecord.fromMap(doc))
          .toList(growable: false);

      return UserLyricsPageResult(
        items: items,
        page: page,
        limit: limit,
        total: total,
      );
    });
  }

  @override
  Future<UserLyricsRecord?> findByIdForUser({
    required String lyricsId,
    required String userId,
  }) {
    return _guardMongo(() async {
      final doc = await _collection().findOne(
        where.eq('lyricsId', lyricsId).eq('userId', userId),
      );
      if (doc == null) return null;
      return UserLyricsRecord.fromMap(doc);
    });
  }

  @override
  Future<UserLyricsUpdateOutcome> updateForUser({
    required UserLyricsRecord updatedRecord,
    int? expectedVersion,
  }) {
    return _guardMongo(() async {
      final collection = _collection();
      final selector = where
          .eq('lyricsId', updatedRecord.lyricsId)
          .eq('userId', updatedRecord.userId);
      if (expectedVersion != null) {
        selector.eq('version', expectedVersion);
      }

      final modifier = ModifierBuilder()
        ..set('title', updatedRecord.title)
        ..set('artist', updatedRecord.artist)
        ..set('album', updatedRecord.album)
        ..set('lyricsText', updatedRecord.lyricsText)
        ..set('originalLyricsText', updatedRecord.originalLyricsText)
        ..set(
          'transliteratedLyricsText',
          updatedRecord.transliteratedLyricsText,
        )
        ..set('languageCode', updatedRecord.languageCode)
        ..set('nativeLanguageName', updatedRecord.nativeLanguageName)
        ..set('script', updatedRecord.script)
        ..set('textDirection', updatedRecord.textDirection)
        ..set('romanization', updatedRecord.romanization)
        ..set('isEdited', updatedRecord.isEdited)
        ..set('isFavorite', updatedRecord.isFavorite)
        ..set('tags', updatedRecord.tags)
        ..set(
          'syncedLines',
          updatedRecord.syncedLines
              .map((l) => l.toMap())
              .toList(growable: false),
        )
        ..set('updatedAt', updatedRecord.updatedAt.toUtc())
        ..set('version', updatedRecord.version);

      final result = await collection.updateOne(selector, modifier);
      if (result.nMatched > 0) {
        return UserLyricsUpdateOutcome(
          status: UserLyricsUpdateStatus.updated,
          record: updatedRecord,
        );
      }

      // Distinguish between missing/other-user document vs stale version.
      final existing = await findByIdForUser(
        lyricsId: updatedRecord.lyricsId,
        userId: updatedRecord.userId,
      );
      if (existing == null) {
        return const UserLyricsUpdateOutcome(
          status: UserLyricsUpdateStatus.notFound,
        );
      }
      return UserLyricsUpdateOutcome(
        status: UserLyricsUpdateStatus.versionConflict,
        record: existing,
      );
    });
  }

  @override
  Future<bool> deleteForUser({
    required String lyricsId,
    required String userId,
  }) {
    return _guardMongo(() async {
      final result = await _collection().deleteOne(
        where.eq('lyricsId', lyricsId).eq('userId', userId),
      );
      return result.nRemoved > 0;
    });
  }

  @override
  Future<UserLyricsRecord?> updateFavoriteForUser({
    required String lyricsId,
    required String userId,
    required bool isFavorite,
    required DateTime updatedAt,
  }) {
    return _guardMongo(() async {
      final collection = _collection();
      final result = await collection.updateOne(
        where.eq('lyricsId', lyricsId).eq('userId', userId),
        ModifierBuilder()
          ..set('isFavorite', isFavorite)
          ..set('updatedAt', updatedAt.toUtc()),
      );
      if (result.nMatched == 0) return null;
      return findByIdForUser(lyricsId: lyricsId, userId: userId);
    });
  }
}
