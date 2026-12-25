import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_service.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:flutter_test/flutter_test.dart';

class _CapturingLyricsService extends LyricsService {
  Map<String, dynamic>? lastIdentifyPayload;

  @override
  Future<Map<String, dynamic>> identifyLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    lastIdentifyPayload = payload;
    return <String, dynamic>{
      'status': 'not_found',
      'source': 'lrclib',
      'message': 'No lyrics found.',
    };
  }
}

void main() {
  group('Phase 9 Stage 4 — LyricsRepository Retrieval Contract Stabilization', () {
    test(
      'omits preferred_language for instrumental/unsupported language codes to avoid 422 validation errors',
      () async {
        final service = _CapturingLyricsService();
        final repo = LyricsRepository(service: service);

        const instTrack = TrackModel(
          id: 'trk_inst_1',
          title: 'Ambient Rain',
          artistId: 'art_1',
          artistName: 'Nocturne',
          durationSeconds: 180,
          audioUrl: 'https://example.com/rain.mp3',
          language: MusicLanguage.instrumental,
        );
        await repo.identifyLyricsForTrack(
          track: instTrack,
          accessToken: 'tok_123',
        );
        expect(
          service.lastIdentifyPayload!.containsKey('preferred_language'),
          isFalse,
        );

        const enTrack = TrackModel(
          id: 'trk_en_1',
          title: 'Starlight',
          artistId: 'art_2',
          artistName: 'Aurora',
          durationSeconds: 200,
          audioUrl: 'https://example.com/starlight.mp3',
          language: MusicLanguage.english,
        );
        await repo.identifyLyricsForTrack(
          track: enTrack,
          accessToken: 'tok_123',
        );
        expect(service.lastIdentifyPayload!['preferred_language'], 'en');
      },
    );
  });
}
