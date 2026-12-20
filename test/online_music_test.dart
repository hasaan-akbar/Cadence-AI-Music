import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/config/app_environment.dart';
import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/online_music/models/online_track_model.dart';
import 'package:cadence_ai/features/online_music/providers/online_music_provider.dart';
import 'package:cadence_ai/features/online_music/services/online_music_service.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OnlineTrackModel & OnlineMusicProvider integration', () {
    late HttpServer server;
    late OnlineMusicService service;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest request) {
        final path = request.uri.path;
        final query = request.uri.queryParameters;
        request.response.headers.contentType = ContentType.json;

        if (path == '/api/v1/music/online/trending') {
          request.response.write(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'provider': 'jamendo',
                'sortBy': 'popularity_week',
                'tracks': <Map<String, Object?>>[
                  <String, Object?>{
                    'id': '1538710',
                    'name': 'Love Recycle',
                    'artistName': 'LoveRecycle',
                    'albumName': 'LoveRecycle',
                    'albumImage': 'https://usercontent.jamendo.com/test.jpg',
                    'audioUrl':
                        'https://prod-1.storage.jamendo.com/?trackid=1538710&format=mp32',
                    'duration': 210,
                    'genre': 'indierock',
                    'genres': <String>['indierock'],
                    'audioDownloadAllowed': true,
                  },
                ],
                'pagination': <String, Object?>{
                  'limit': 12,
                  'offset': 0,
                  'count': 1,
                  'hasMore': false,
                },
              },
            }),
          );
        } else if (path == '/api/v1/music/online/genres' &&
            query['genre'] == null) {
          request.response.write(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'provider': 'jamendo',
                'genres': <Map<String, Object?>>[
                  <String, Object?>{
                    'id': 'pop',
                    'name': 'Pop',
                    'trackCount': 34,
                  },
                ],
              },
            }),
          );
        } else if (path == '/api/v1/music/online/genres' &&
            query['genre'] == 'pop') {
          request.response.write(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'provider': 'jamendo',
                'selectedGenre': 'pop',
                'tracks': <Map<String, Object?>>[
                  <String, Object?>{
                    'id': '2069449',
                    'name': 'Pop Pulse',
                    'artistName': 'Synth Artist',
                    'audioUrl':
                        'https://prod-1.storage.jamendo.com/?trackid=2069449&format=mp32',
                    'duration': 185,
                    'genre': 'pop',
                  },
                ],
              },
            }),
          );
        } else if (path == '/api/v1/music/online/search') {
          request.response.write(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'provider': 'jamendo',
                'query': query['q'] ?? '',
                'tracks': query['q'] == 'empty'
                    ? const <Map<String, Object?>>[]
                    : <Map<String, Object?>>[
                        <String, Object?>{
                          'id': '1504575',
                          'name': 'Tu amor me hace grande',
                          'artistName': 'Javier de Lucas',
                          'audioUrl':
                              'https://prod-1.storage.jamendo.com/?trackid=1504575&format=mp32',
                          'duration': 230,
                        },
                      ],
              },
            }),
          );
        } else if (path == '/api/v1/music/online/track/1538710') {
          request.response.write(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'provider': 'jamendo',
                'track': <String, Object?>{
                  'id': '1538710',
                  'name': 'Love Recycle',
                  'artistName': 'LoveRecycle',
                  'albumName': 'LoveRecycle',
                  'audioUrl':
                      'https://prod-1.storage.jamendo.com/?trackid=1538710&format=mp32',
                  'duration': 210,
                  'genre': 'indierock',
                  'licenseUrl':
                      'http://creativecommons.org/licenses/by-nc-nd/3.0/',
                  'audioDownloadAllowed': true,
                },
              },
            }),
          );
        } else {
          request.response.statusCode = 404;
          request.response.write(jsonEncode(<String, Object?>{'success': false}));
        }
        request.response.close();
      });

      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        environment: AppEnvironment.development,
      );
      service = OnlineMusicService(apiClient: client);
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('loads trending, genres, genre tracks, search, and track details cleanly', () async {
      final provider = OnlineMusicProvider(service: service);
      addTearDown(provider.dispose);

      await provider.loadDiscovery();
      expect(provider.trendingTracks, hasLength(1));
      expect(provider.genres, hasLength(1));
      expect(provider.genres.first.id, 'pop');

      final trackModel = provider.trendingTracks.first.toTrackModel();
      expect(trackModel, isA<TrackModel>());
      expect(trackModel.sourceType, AudioSourceType.jamendo);
      expect(trackModel.isJamendo, isTrue);
      expect(trackModel.isLocal, isFalse);
      expect(trackModel.audioUrl, contains('prod-1.storage.jamendo.com'));

      await provider.selectGenre('pop');
      expect(provider.selectedGenre, 'pop');
      expect(provider.genreTracks, hasLength(1));
      expect(provider.genreTracks.first.id, '2069449');

      await provider.search('love');
      expect(provider.searchResults, hasLength(1));
      expect(provider.searchResults.first.id, '1504575');

      await provider.search('empty');
      expect(provider.searchResults, isEmpty);

      final detailed = await provider.fetchTrackDetails('1538710');
      expect(detailed, isNotNull);
      expect(detailed!.licenseUrl, contains('creativecommons.org'));
    });
  });
}
