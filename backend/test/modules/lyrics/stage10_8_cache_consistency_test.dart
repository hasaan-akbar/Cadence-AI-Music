import 'package:cadence_ai_backend/backend.dart';
import 'package:test/test.dart';

void main() {
  group('Stage 10.8 — Backend Cache Index & In-Flight Consistency', () {
    test('MongoDB lyrics indexes cover variantKey, track+language, and fingerprint lookups', () {
      final indexes = DatabaseIndexes(
        connection: MongoConnection(
          connectionUri: 'mongodb://127.0.0.1:27017/cadence_ai_test',
        ),
      );
      final lyricsIndexes = indexes.definitions
          .where((IndexDefinition d) => d.collection == DatabaseCollections.lyrics)
          .toList(growable: false);
      final names = lyricsIndexes.map((IndexDefinition d) => d.name).toSet();

      expect(names, contains('idx_lyrics_lyrics_id_unique'));
      expect(names, contains('idx_lyrics_track_owner_updated'));
      expect(names, contains('idx_lyrics_variant_key_unique'));
      expect(names, contains('idx_lyrics_track_display_lang_source'));
      expect(names, contains('idx_lyrics_fingerprint_display_lang'));
    });

    test('variant keys isolate original, translations, and multiple languages cleanly', () {
      final origRoman = TrackIdentityHelper.buildVariantKey(
        trackIdentity: 'trk-108',
        displayLanguage: 'roman_ur',
        lyricsType: 'original',
        lyricsSource: 'ai_generated',
      );
      final trEn = TrackIdentityHelper.buildVariantKey(
        trackIdentity: 'trk-108',
        displayLanguage: 'en',
        lyricsType: 'translation',
        lyricsSource: 'ai_translation',
      );
      final trPs = TrackIdentityHelper.buildVariantKey(
        trackIdentity: 'trk-108',
        displayLanguage: 'ps',
        lyricsType: 'translation',
        lyricsSource: 'ai_translation',
      );

      expect(<String>{origRoman, trEn, trPs}.length, 3);
    });
  });
}
