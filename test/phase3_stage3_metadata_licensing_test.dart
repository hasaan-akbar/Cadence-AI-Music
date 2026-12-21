import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/screens/full_player_screen.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/features/online_music/models/online_track_model.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _NoopPlaybackService extends PlaybackService {
  _NoopPlaybackService()
    : super(
        audioPlayerService: AudioPlayerService(),
        audioSessionService: AudioSessionService(),
      );

  @override
  Future<Duration?> loadAndPlay(
    TrackModel track, {
    Map<String, String>? headers,
    required double volume,
    required PlayerRepeatMode repeatMode,
  }) async => track.duration;

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {}
}

void main() {
  group('Stage 3 — Metadata Consistency, Source Identification & Licensing', () {
    test('maps complete Jamendo metadata through OnlineTrackModel -> TrackModel -> JSON round-trip', () {
      final online = OnlineTrackModel.fromMap(<String, dynamic>{
        'id': '1538710',
        'sourceTrackId': '1538710',
        'name': 'Love Recycle',
        'artistId': '508325',
        'artistName': 'LoveRecycle',
        'albumId': '176100',
        'albumName': 'LoveRecycle LP',
        'albumImage': 'https://usercontent.jamendo.com?type=album&id=176100&width=400',
        'audioUrl': 'https://prod-1.storage.jamendo.com/?trackid=1538710&format=mp32',
        'durationSeconds': 245,
        'genre': 'indierock',
        'genres': <String>['indierock', 'pop'],
        'releaseDate': '2018-04-19',
        'licenseUrl': 'http://creativecommons.org/licenses/by-nc-nd/3.0/',
        'shareUrl': 'https://www.jamendo.com/track/1538710',
        'source': 'jamendo',
      });

      expect(online.effectiveSourceTrackId, '1538710');
      expect(online.licenseName, 'CC BY-NC-ND 3.0');

      final track = online.toTrackModel();
      expect(track.id, 'jamendo_1538710');
      expect(track.sourceType, AudioSourceType.jamendo);
      expect(track.isJamendo, isTrue);
      expect(track.isLocal, isFalse);
      expect(track.sourceTrackId, '1538710');
      expect(track.genre, 'indierock');
      expect(track.releaseDate, '2018-04-19');
      expect(track.licenseName, 'CC BY-NC-ND 3.0');
      expect(track.licenseUrl, 'http://creativecommons.org/licenses/by-nc-nd/3.0/');
      expect(track.shareUrl, 'https://www.jamendo.com/track/1538710');
      expect(track.sourceAttributionBadge, 'Jamendo • CC BY-NC-ND 3.0');

      final roundTrip = TrackModel.fromMap(track.toMap());
      expect(roundTrip.sourceType, AudioSourceType.jamendo);
      expect(roundTrip.sourceTrackId, '1538710');
      expect(roundTrip.genre, 'indierock');
      expect(roundTrip.releaseDate, '2018-04-19');
      expect(roundTrip.licenseName, 'CC BY-NC-ND 3.0');
      expect(roundTrip.licenseUrl, track.licenseUrl);
      expect(roundTrip.shareUrl, track.shareUrl);
    });

    test('normalizes missing/placeholder values, rejects unsafe URLs, and never invents licenses', () {
      final online = OnlineTrackModel.fromMap(<String, dynamic>{
        'id': '42',
        'name': 'null',
        'artistName': '  ',
        'albumName': 'undefined',
        'releaseDate': 'N/A',
        'albumImage': 'javascript:alert(1)',
        'audioUrl': 'https://prod-1.storage.jamendo.com/?trackid=42&format=mp32',
        'licenseUrl': 'javascript:void(0)',
        'shareUrl': 'data:text/html,hi',
      });

      expect(online.name, 'Untitled Track');
      expect(online.artistName, 'Unknown Artist');
      expect(online.albumName, isNull);
      expect(online.releaseDate, isNull);
      expect(online.albumImage, isNull);
      expect(online.licenseUrl, isNull);
      expect(online.licenseName, isNull);
      expect(online.shareUrl, isNull);

      final track = online.toTrackModel();
      expect(track.sourceAttributionBadge, 'Jamendo');
      expect(track.licenseName, isNull);
    });

    test('preserves local vs online source distinction and backward compatibility with legacy TrackModel maps', () {
      final legacyLocal = TrackModel.fromMap(<String, dynamic>{
        'id': 'local_1',
        'title': 'Field Recording',
        'artistId': 'local',
        'artistName': 'Device Artist',
        'audioUrl': 'content://media/external/audio/media/9',
        'durationSeconds': 120,
        'sourceType': 'local',
      });

      expect(legacyLocal.isLocal, isTrue);
      expect(legacyLocal.isJamendo, isFalse);
      expect(legacyLocal.isOnline, isFalse);
      expect(legacyLocal.sourceAttributionBadge, isNull);
      expect(legacyLocal.licenseName, isNull);
      expect(legacyLocal.plainAttributionSummary, contains('On-Device Audio'));
    });

    testWidgets('FullPlayerScreen displays Jamendo attribution badge and opens Track Credits & License sheet', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final queue = QueueProvider();
      final player = PlayerProvider(
        repository: PlayerRepository(playbackService: _NoopPlaybackService()),
        queueProvider: queue,
      );
      addTearDown(() {
        player.dispose();
        queue.dispose();
      });

      final jamendoTrack = OnlineTrackModel.fromMap(<String, dynamic>{
        'id': '1538710',
        'name': 'Love Recycle',
        'artistId': '508325',
        'artistName': 'LoveRecycle',
        'albumName': 'LoveRecycle LP',
        'audioUrl': 'https://prod-1.storage.jamendo.com/?trackid=1538710&format=mp32',
        'durationSeconds': 245,
        'genre': 'indierock',
        'releaseDate': '2018-04-19',
        'licenseUrl': 'http://creativecommons.org/licenses/by-nc-nd/3.0/',
        'shareUrl': 'https://www.jamendo.com/track/1538710',
        'source': 'jamendo',
      }).toTrackModel();

      await player.playTrack(jamendoTrack, queue: <TrackModel>[jamendoTrack]);
      expect(queue.currentTrack?.sourceType, AudioSourceType.jamendo);
      expect(queue.currentTrack?.licenseName, 'CC BY-NC-ND 3.0');

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<QueueProvider>.value(value: queue),
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const FullPlayerScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('player_track_attribution_badge')), findsOneWidget);
      expect(find.text('Jamendo • CC BY-NC-ND 3.0'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('player_track_attribution_badge')),
      );
      await tester.tap(find.byKey(const Key('player_track_attribution_badge')));
      await tester.pumpAndSettle();

      expect(find.text('Track Credits & License'), findsOneWidget);
      expect(find.text('1538710'), findsOneWidget);
      expect(find.text('CC BY-NC-ND 3.0'), findsOneWidget);
      expect(
        find.text('http://creativecommons.org/licenses/by-nc-nd/3.0/'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('track_credits_copy_button')), findsOneWidget);
    });
  });
}
