import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/services/playback_session_storage_service.dart';
import 'package:cadence_ai/features/music_player/services/stream_security_policy.dart';
import 'package:cadence_ai/features/online_music/models/online_track_model.dart';
import 'package:cadence_ai/features/online_music/providers/online_music_provider.dart';
import 'package:cadence_ai/features/online_music/services/online_music_service.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Audius Flutter Integration', () {
    late HttpServer server;
    late OnlineMusicService service;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest request) {
        final path = request.uri.path;
        final query = request.uri.queryParameters;
        request.response.headers.contentType = ContentType.json;

        if (path == '/api/v1/music/online/search') {
          final provider = query['provider'] ?? 'jamendo';
          final tracks = <Map<String, Object?>>[];
          if (provider == 'jamendo' || provider == 'all') {
            tracks.add(<String, Object?>{
              'id': '1538710',
              'name': 'Jamendo Track',
              'artistName': 'Jamendo Artist',
              'audioUrl':
                  'https://prod-1.storage.jamendo.com/?trackid=1538710&format=mp32',
              'duration': 210,
              'source': 'jamendo',
            });
          }
          if (provider == 'audius' || provider == 'all') {
            tracks.add(<String, Object?>{
              'id': 'ANM13',
              'sourceTrackId': 'ANM13',
              'name': 'Bombay Sunset',
              'artistName': 'Aarav Sound',
              'albumImage':
                  'https://creatornode.audius.co/content/abc/480x480.jpg',
              'audioUrl': '/api/v1/music/online/audius/tracks/ANM13/stream',
              'duration': 150,
              'licenseName': 'All Rights Reserved',
              'source': 'audius',
            });
          }
          request.response.write(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'provider': provider,
                'query': query['q'] ?? '',
                'tracks': tracks,
                'pagination': <String, Object?>{
                  'limit': 20,
                  'offset': 0,
                  'count': tracks.length,
                  'hasMore': false,
                },
              },
            }),
          );
        } else if (path == '/api/v1/music/online/audius/tracks/ANM13/stream' &&
            query['format'] == 'json') {
          request.response.write(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'provider': 'audius',
                'trackId': 'ANM13',
                'streamUrl': 'https://creatornode.audius.co/tracks/cid/stream',
              },
            }),
          );
        } else {
          request.response.statusCode = 404;
          request.response.write(jsonEncode(<String, Object?>{'success': false}));
        }
        request.response.close();
      });

      service = OnlineMusicService(
        apiClient: ApiClient(baseUrl: 'http://127.0.0.1:${server.port}'),
      );
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('OnlineTrackModel maps Audius track with audius_ prefix and relative stream path', () {
      final online = OnlineTrackModel.fromMap(<String, dynamic>{
        'id': 'ANM13',
        'sourceTrackId': 'ANM13',
        'name': 'Bombay Sunset',
        'artistName': 'Aarav Sound',
        'audioUrl': '/api/v1/music/online/audius/tracks/ANM13/stream',
        'durationSeconds': 150,
        'licenseName': 'All Rights Reserved',
        'source': 'audius',
      });

      expect(online.isAudius, isTrue);
      expect(online.isPlayable, isTrue);
      expect(online.canonicalTrackId, 'audius_ANM13');

      final track = online.toTrackModel();
      expect(track.id, 'audius_ANM13');
      expect(track.sourceType, AudioSourceType.audius);
      expect(track.isAudius, isTrue);
      expect(track.isJamendo, isFalse);
      expect(track.sourceTrackId, 'ANM13');
      expect(track.sourceAttributionBadge, 'Audius • All Rights Reserved');
      expect(track.plainAttributionSummary, contains('via Audius'));
    });

    test('OnlineMusicProvider searches both Jamendo and Audius and switches providers', () async {
      final provider = OnlineMusicProvider(service: service);
      addTearDown(provider.dispose);

      await provider.search('Bollywood');
      expect(provider.searchProvider, 'all');
      expect(provider.searchResults, hasLength(2));
      expect(provider.searchResults.any((t) => t.isJamendo), isTrue);
      expect(provider.searchResults.any((t) => t.isAudius), isTrue);

      await provider.setSearchProvider('audius');
      expect(provider.searchResults, hasLength(1));
      expect(provider.searchResults.first.isAudius, isTrue);

      await provider.setSearchProvider('jamendo');
      expect(provider.searchResults, hasLength(1));
      expect(provider.searchResults.first.isJamendo, isTrue);
    });

    test('resolveAudiusStreamUrl fetches ephemeral URL on demand', () async {
      final url = await service.resolveAudiusStreamUrl('audius_ANM13');
      expect(url, 'https://creatornode.audius.co/tracks/cid/stream');
    });

    test('PersistedPlaybackSession never saves temporary Audius CDN URLs', () {
      final trackWithTempCdn = TrackModel(
        id: 'audius_ANM13',
        title: 'Bombay Sunset',
        artistId: 'u1',
        artistName: 'Aarav Sound',
        audioUrl: 'https://creatornode.audius.co/temporary/signed/stream',
        sourceType: AudioSourceType.audius,
        sourceTrackId: 'ANM13',
      );

      final session = PersistedPlaybackSession(
        queue: <TrackModel>[trackWithTempCdn],
        currentIndex: 0,
        currentTrackId: 'audius_ANM13',
      );

      final serialized = session.toMap();
      final savedQueue = serialized['queue'] as List<dynamic>;
      final savedTrack = savedQueue.first as Map<String, dynamic>;
      expect(
        savedTrack['audioUrl'],
        '/api/v1/music/online/audius/tracks/ANM13/stream',
      );
    });

    test('StreamSecurityPolicy validates Audius URIs and strips credentials on external CDNs', () {
      final cdnUri = Uri.parse(
        'https://creatornode.audius.co/tracks/cid/stream',
      );
      expect(
        () => StreamSecurityPolicy.validateStreamUri(
          cdnUri,
          isLocal: false,
          isJamendo: false,
          isAudius: true,
        ),
        returnsNormally,
      );

      final insecureUri = Uri.parse(
        'http://creatornode.audius.co/tracks/cid/stream',
      );
      expect(
        () => StreamSecurityPolicy.validateStreamUri(
          insecureUri,
          isLocal: false,
          isJamendo: false,
          isAudius: true,
          backendBaseUrl: 'https://api.cadence.example.com',
        ),
        throwsFormatException,
      );

      final filtered = StreamSecurityPolicy.filterHeadersForUri(
        cdnUri,
        <String, String>{
          'Authorization': 'Bearer secret_jwt',
          'x-api-key': 'secret_api_key',
          'Accept': 'audio/mpeg',
        },
        backendBaseUrl: 'https://api.cadence.example.com',
      );
      expect(filtered, isNotNull);
      expect(filtered!.containsKey('Authorization'), isFalse);
      expect(filtered.containsKey('x-api-key'), isFalse);
      expect(filtered['Accept'], 'audio/mpeg');
    });
  });
}
