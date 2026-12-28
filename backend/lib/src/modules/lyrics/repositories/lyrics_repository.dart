import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/lyrics_record_model.dart';

/// Repository contract for canonical and owner-scoped user lyrics stored in
/// MongoDB `lyrics` (SRS FR-LYR-01..11, BR-001).
abstract interface class LyricsRepository {
  /// Returns the latest personal lyrics version for ([trackId], [userId]), or
  /// `null` if the user has not saved a custom version.
  Future<LyricsRecord?> findUserLyrics({
    required String trackId,
    required String userId,
  });

  /// Returns the canonical public lyrics record (`ownerId == null`) for
  /// [trackId], or `null` when unavailable.
  Future<LyricsRecord?> findCanonicalLyrics(String trackId);

  /// Inserts a new user-owned lyrics version without overwriting canonical
  /// track lyrics.
  Future<LyricsRecord> saveLyricsVersion(LyricsRecord record);

  /// Lists all personal lyric versions saved by [userId] for [trackId],
  /// newest first.
  Future<List<LyricsRecord>> listUserVersions({
    required String trackId,
    required String userId,
  });

  /// Finds a single lyrics document by [lyricsId].
  Future<LyricsRecord?> findByLyricsId(String lyricsId);

  /// Replaces an owner-scoped personal lyrics version document in MongoDB.
  Future<LyricsRecord?> updatePersonalVersion(LyricsRecord record);

  /// Updates the display name of an owner-scoped personal lyrics version.
  Future<LyricsRecord?> renamePersonalVersion({
    required String lyricsId,
    required String ownerId,
    required String versionName,
    required DateTime updatedAt,
  });

  /// Deletes an owner-scoped personal lyrics version; returns `true` if deleted.
  Future<bool> deletePersonalVersion({
    required String lyricsId,
    required String ownerId,
  });
}

/// Optional Stage 10.4 persistence contract for shared track lyrics language
/// variants stored in MongoDB `lyrics` (`ownerId == null`).
///
/// Kept as a separate interface implemented by [MongoLyricsRepository] so
/// existing unit-test [LyricsRepository] stubs remain 100% backward-compatible.
abstract interface class LyricsVariantPersistenceRepository {
  /// Finds a saved shared lyrics variant matching [trackId] (or
  /// [trackFingerprint]) and [displayLanguage].
  Future<LyricsRecord?> findPersistentVariant({
    required String trackId,
    String? trackFingerprint,
    required String displayLanguage,
    String lyricsType = 'original',
    String lyricsSource = 'ai_generated',
  });

  /// Lists all saved shared display-language variants (`ownerId == null`) for
  /// [trackId] (or [trackFingerprint]), newest first. Never returns private
  /// user-owned lyrics.
  Future<List<LyricsRecord>> listTrackVariants({
    required String trackId,
    String? trackFingerprint,
  });

  /// Atomically upserts a validated shared lyrics variant keyed on
  /// `record.variantKey`, preventing duplicate variants under concurrency.
  Future<LyricsRecord> upsertPersistentVariant(LyricsRecord record);
}

/// MongoDB implementation enforcing strict owner scoping for personal versions
/// and atomic upsert uniqueness for shared Stage 10.4 language variants.
class MongoLyricsRepository
    implements LyricsRepository, LyricsVariantPersistenceRepository {
  const MongoLyricsRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<LyricsRecord?> findUserLyrics({
    required String trackId,
    required String userId,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final docs = await collection
        .find(
          where
              .eq('trackId', trackId)
              .eq('ownerId', userId)
              .sortBy('updatedAt', descending: true)
              .limit(1),
        )
        .toList();
    if (docs.isEmpty) return null;
    return LyricsRecord.fromDocument(docs.first);
  }

  @override
  Future<LyricsRecord?> findCanonicalLyrics(String trackId) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final docs = await collection
        .find(
          where
              .eq('trackId', trackId)
              .eq('ownerId', null)
              .sortBy('updatedAt', descending: true)
              .limit(1),
        )
        .toList();
    if (docs.isEmpty) return null;
    return LyricsRecord.fromDocument(docs.first);
  }

  @override
  Future<LyricsRecord> saveLyricsVersion(LyricsRecord record) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    await collection.insertOne(record.toDocument());
    return record;
  }

  @override
  Future<List<LyricsRecord>> listUserVersions({
    required String trackId,
    required String userId,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final docs = await collection
        .find(
          where
              .eq('trackId', trackId)
              .eq('ownerId', userId)
              .sortBy('versionNumber', descending: true),
        )
        .toList();
    return docs.map(LyricsRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<LyricsRecord?> findByLyricsId(String lyricsId) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final doc = await collection.findOne(where.eq('lyricsId', lyricsId));
    if (doc == null) return null;
    return LyricsRecord.fromDocument(doc);
  }

  @override
  Future<LyricsRecord?> updatePersonalVersion(LyricsRecord record) async {
    final ownerId = record.ownerId;
    if (ownerId == null || ownerId.isEmpty) return null;
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final existing = await collection.findOne(
      where.eq('lyricsId', record.lyricsId).eq('ownerId', ownerId),
    );
    if (existing == null) return null;
    final doc = record.toDocument();
    await collection.replaceOne(
      where.eq('lyricsId', record.lyricsId).eq('ownerId', ownerId),
      doc,
    );
    return record;
  }

  @override
  Future<LyricsRecord?> renamePersonalVersion({
    required String lyricsId,
    required String ownerId,
    required String versionName,
    required DateTime updatedAt,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final existing = await collection.findOne(
      where.eq('lyricsId', lyricsId).eq('ownerId', ownerId),
    );
    if (existing == null) return null;
    final updatedDoc = Map<String, dynamic>.from(existing)
      ..['versionName'] = versionName
      ..['updatedAt'] = updatedAt.toUtc().toIso8601String();
    await collection.replaceOne(
      where.eq('lyricsId', lyricsId).eq('ownerId', ownerId),
      updatedDoc,
    );
    return LyricsRecord.fromDocument(updatedDoc);
  }

  @override
  Future<bool> deletePersonalVersion({
    required String lyricsId,
    required String ownerId,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final existing = await collection.findOne(
      where.eq('lyricsId', lyricsId).eq('ownerId', ownerId),
    );
    if (existing == null) return false;
    await collection.deleteOne(
      where.eq('lyricsId', lyricsId).eq('ownerId', ownerId),
    );
    return true;
  }

  @override
  Future<LyricsRecord?> findPersistentVariant({
    required String trackId,
    String? trackFingerprint,
    required String displayLanguage,
    String lyricsType = 'original',
    String lyricsSource = 'ai_generated',
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.lyrics,
    );
    final normalizedLang = displayLanguage.trim().toLowerCase();
    final normalizedTrackId = trackId.trim();

    if (normalizedTrackId.isNotEmpty) {
      final variantKey = TrackIdentityHelper.buildVariantKey(
        trackIdentity: normalizedTrackId,
        displayLanguage: normalizedLang,
        lyricsType: lyricsType,
        lyricsSource: lyricsSource,
      );
      final byKey = await collection.findOne(
        where.eq('variantKey', variantKey).eq('ownerId', null),
      );
      if (byKey != null) {
        return LyricsRecord.fromDocument(byKey);
      }

      final byTrackAndLang = await collection
          .find(
            where
                .eq('trackId', normalizedTrackId)
                .eq('ownerId', null)
                .eq('displayLanguage', normalizedLang)
                .eq('lyricsType', lyricsType)
                .eq('lyricsSource', lyricsSource)
                .sortBy('updatedAt', descending: true)
                .limit(1),
          )
          .toList();
      if (byTrackAndLang.isNotEmpty) {
        return LyricsRecord.fromDocument(byTrackAndLang.first);
      }
    }

    final fp = trackFingerprint?.trim();
    if (fp != null && fp.isNotEmpty) {
      final byFingerprint = await collection
          .find(
            where
                .eq('trackFingerprint', fp)
                .eq('ownerId', null)
                .eq('displayLanguage', normalizedLang)
                .eq('lyricsType', lyricsType)
                .eq('lyricsSource', lyricsSource)
                .sortBy('updatedAt', descending: true)
                .limit(1),
          )
          .toList();
      if (byFingerprint.isNotEmpty) {
        return LyricsRecord.fromDocument(byFingerprint.first);
      }
    }

    return null;
  }

  @override
  Future<List<LyricsRecord>> listTrackVariants({
    required String trackId,
    String? trackFingerprint,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.lyrics,
    );
    final normalizedTrackId = trackId.trim();
    final docs = <Map<String, dynamic>>[];

    if (normalizedTrackId.isNotEmpty) {
      docs.addAll(
        await collection
            .find(
              where
                  .eq('trackId', normalizedTrackId)
                  .eq('ownerId', null)
                  .sortBy('updatedAt', descending: true),
            )
            .toList(),
      );
    }

    final fp = trackFingerprint?.trim();
    if (fp != null && fp.isNotEmpty) {
      final fpDocs = await collection
          .find(
            where
                .eq('trackFingerprint', fp)
                .eq('ownerId', null)
                .sortBy('updatedAt', descending: true),
          )
          .toList();
      final seenIds = docs.map((d) => d['lyricsId']).toSet();
      for (final d in fpDocs) {
        if (!seenIds.contains(d['lyricsId'])) {
          docs.add(d);
        }
      }
    }

    return docs.map(LyricsRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<LyricsRecord> upsertPersistentVariant(LyricsRecord record) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.lyrics,
    );
    final key =
        record.variantKey ??
        TrackIdentityHelper.buildVariantKey(
          trackIdentity: record.trackId,
          displayLanguage: record.effectiveDisplayLanguage,
          lyricsType: record.effectiveLyricsType,
          lyricsSource: record.effectiveLyricsSource,
        );
    final existing = await collection.findOne(
      where.eq('variantKey', key).eq('ownerId', null),
    );
    final persisted = LyricsRecord(
      lyricsId: existing != null
          ? (existing['lyricsId'] as String? ?? record.lyricsId)
          : record.lyricsId,
      trackId: record.trackId,
      ownerId: null,
      variantKey: key,
      trackFingerprint: record.trackFingerprint,
      trackTitle: record.trackTitle,
      artist: record.artist,
      album: record.album,
      versionName: record.versionName,
      parentVersionId: record.parentVersionId,
      timingStatus: record.timingStatus,
      timestampProvenance: record.timestampProvenance,
      language: record.effectiveDisplayLanguage,
      sourceLanguage: record.effectiveSourceLanguage,
      displayLanguage: record.effectiveDisplayLanguage,
      outputMode: record.outputMode,
      isSynchronized: record.isSynchronized,
      isAiGenerated: record.isAiGenerated,
      sourceLabel: record.sourceLabel,
      lyricsSource: record.effectiveLyricsSource,
      lyricsType: record.effectiveLyricsType,
      generationProvider: record.generationProvider,
      generationModel: record.generationModel,
      genre: record.genre,
      mood: record.mood,
      script: record.script,
      textDirection: record.textDirection,
      nativeLanguageName: record.nativeLanguageName,
      languageName: record.languageName,
      sections: record.sections,
      lyricsText: record.lyricsText,
      structure: record.structure,
      status: record.status,
      isTranslation: record.isTranslation,
      translationOf: record.translationOf,
      translatedAt: record.translatedAt,
      translationLanguage: record.translationLanguage,
      narrativeSummary: record.narrativeSummary,
      lines: record.lines,
      versionNumber: existing != null
          ? ((existing['versionNumber'] as num?)?.toInt() ?? 1) + 1
          : record.versionNumber,
      createdAt: existing != null
          ? LyricsRecord.fromDocument(existing).createdAt
          : record.createdAt,
      updatedAt: record.updatedAt,
    );

    await collection.replaceOne(
      where.eq('variantKey', key).eq('ownerId', null),
      persisted.toDocument(),
      upsert: true,
    );
    return persisted;
  }
}
