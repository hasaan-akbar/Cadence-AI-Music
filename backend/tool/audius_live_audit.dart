import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';

/// Verifies whether the first bytes of a fetched audio buffer match a known
/// audio container/codec supported by Flutter's `just_audio` (MP3/ID3, ADTS/AAC,
/// MP4/M4A, Ogg, WAV/RIFF, FLAC).
String detectAudioCodec(List<int> bytes) {
  if (bytes.length < 4) return 'too_short';
  // ID3v2 tag (MP3)
  if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
    return 'mp3_id3v2';
  }
  // Raw MPEG audio frame sync (0xFF 0xE0..0xFF)
  if (bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0) {
    return 'mpeg_frame_sync';
  }
  // MP4 / M4A ('ftyp' at offset 4)
  if (bytes.length >= 8 &&
      bytes[4] == 0x66 &&
      bytes[5] == 0x74 &&
      bytes[6] == 0x79 &&
      bytes[7] == 0x70) {
    return 'mp4_m4a';
  }
  // OggS
  if (bytes[0] == 0x4F &&
      bytes[1] == 0x67 &&
      bytes[2] == 0x67 &&
      bytes[3] == 0x53) {
    return 'ogg';
  }
  // fLaC
  if (bytes[0] == 0x66 &&
      bytes[1] == 0x4C &&
      bytes[2] == 0x61 &&
      bytes[3] == 0x43) {
    return 'flac';
  }
  // RIFF (WAV)
  if (bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46) {
    return 'wav_riff';
  }
  return 'unknown(${bytes.take(4).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')})';
}

Future<Map<String, Object?>> probeActualAudioStream(
  HttpClient client,
  String streamUrl,
) async {
  try {
    final uri = Uri.parse(streamUrl);
    final req = await client.getUrl(uri).timeout(const Duration(seconds: 15));
    req.headers.set(HttpHeaders.rangeHeader, 'bytes=0-16383');
    final res = await req.close().timeout(const Duration(seconds: 15));
    final bytes = <int>[];
    await for (final chunk in res.timeout(const Duration(seconds: 15))) {
      bytes.addAll(chunk);
      if (bytes.length >= 16384) break;
    }
    final contentType = res.headers.contentType?.mimeType ?? '';
    final codec = detectAudioCodec(bytes);
    final isAudioMime = contentType.startsWith('audio/') ||
        contentType == 'application/octet-stream';
    final isKnownCodec = !codec.startsWith('unknown') && codec != 'too_short';
    final playable =
        (res.statusCode == 200 || res.statusCode == 206) &&
        bytes.length >= 1024 &&
        (isAudioMime || isKnownCodec);
    return <String, Object?>{
      'httpStatus': res.statusCode,
      'contentType': contentType,
      'bytesRead': bytes.length,
      'codec': codec,
      'rangeSupported': res.statusCode == 206,
      'playableVerified': playable,
    };
  } catch (e) {
    return <String, Object?>{
      'httpStatus': 0,
      'contentType': '',
      'bytesRead': 0,
      'codec': 'error',
      'rangeSupported': false,
      'playableVerified': false,
      'error': e.runtimeType.toString(),
    };
  }
}

Future<void> main() async {
  final env = EnvironmentConfig.load(
    envFilePath:
        r'd:\My Items\mydocx\6th semester\All Labs\AI_Music\app\cadence_ai\backend\.env',
  );
  final audiusEnv = AudiusEnvironment.fromEnvironment(env);
  if (!audiusEnv.isConfigured) {
    stderr.writeln('AUDIUS_API_KEY is not configured in backend/.env');
    exit(1);
  }

  final service = AudiusService(environment: audiusEnv);
  final httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);

  const queries = <String>[
    'Bollywood',
    'Hindi',
    'Urdu',
    'Punjabi',
    'English',
    'Arabic',
    'Turkish',
    'Spanish',
  ];

  final report = <String, Object?>{};
  final languageResults = <Map<String, Object?>>[];
  final testedTracks = <Map<String, Object?>>[];
  final testedIds = <String>{};

  try {
    // 1. Test all 8 language queries + probe 7-8 unique tracks per query (>= 56 tracks)
    for (final q in queries) {
      final page = await service.searchTracks(query: q, limit: 20, offset: 0);
      final tracks = page.tracks;
      final validMeta = tracks
          .where(
            (t) =>
                t.name.trim().isNotEmpty &&
                t.artistName.trim().isNotEmpty &&
                t.durationSeconds > 0,
          )
          .length;
      final withArtwork = tracks
          .where((t) => t.albumImage != null && t.albumImage!.isNotEmpty)
          .length;
      final streamableCount = tracks.where((t) => t.isStreamable).length;

      var probedForQuery = 0;
      var passedForQuery = 0;
      var failedForQuery = 0;
      final statuses = <int, int>{};

      for (final track in tracks) {
        if (probedForQuery >= 7) break;
        if (!testedIds.add(track.id)) continue;
        probedForQuery++;
        try {
          final resolved = await service.resolveStreamUrl(track.id);
          final probe = await probeActualAudioStream(
            httpClient,
            resolved.streamUrl,
          );
          final status = probe['httpStatus'] as int;
          statuses[status] = (statuses[status] ?? 0) + 1;
          final ok = probe['playableVerified'] == true;
          if (ok) {
            passedForQuery++;
          } else {
            failedForQuery++;
          }
          testedTracks.add(<String, Object?>{
            'query': q,
            'id': track.id,
            'title': track.name,
            'artist': track.artistName,
            'duration': track.durationSeconds,
            'hasArtwork': track.albumImage != null,
            'license': track.licenseName,
            'streamResolved': true,
            ...probe,
          });
        } catch (e) {
          failedForQuery++;
          statuses[-1] = (statuses[-1] ?? 0) + 1;
          testedTracks.add(<String, Object?>{
            'query': q,
            'id': track.id,
            'title': track.name,
            'artist': track.artistName,
            'duration': track.durationSeconds,
            'hasArtwork': track.albumImage != null,
            'license': track.licenseName,
            'streamResolved': false,
            'playableVerified': false,
            'error': e.toString(),
          });
        }
      }

      languageResults.add(<String, Object?>{
        'query': q,
        'rawResults': page.rawResultsCount,
        'playableTracksReturned': tracks.length,
        'validMetadataCount': validMeta,
        'artworkAvailableCount': withArtwork,
        'streamableCount': streamableCount,
        'probedTracks': probedForQuery,
        'playbackPassed': passedForQuery,
        'playbackFailed': failedForQuery,
        'streamStatuses': statuses.map((k, v) => MapEntry('$k', v)),
      });
      stdout.writeln(
        'Query "$q": raw=${page.rawResultsCount}, playable=${tracks.length}, '
        'validMeta=$validMeta, artwork=$withArtwork, probed=$probedForQuery '
        '(pass=$passedForQuery, fail=$failedForQuery)',
      );
    }

    // 2. Verify Trending, Artist search/details/tracks, Playlist search/details/tracks
    final trending = await service.getTrendingTracks(time: 'week', limit: 10);
    final artistSearch = await service.searchArtists(query: 'Arijit', limit: 5);
    OnlineArtist? artistDetail;
    int artistTracksCount = 0;
    if (artistSearch.artists.isNotEmpty) {
      artistDetail = await service.getArtistById(artistSearch.artists.first.id);
      final aTracks = await service.getArtistTracks(
        userId: artistDetail.id,
        limit: 5,
      );
      artistTracksCount = aTracks.tracks.length;
    }

    final playlistSearch = await service.searchPlaylists(
      query: 'Bollywood',
      limit: 5,
    );
    OnlinePlaylist? playlistDetail;
    int playlistTracksCount = 0;
    if (playlistSearch.playlists.isNotEmpty) {
      playlistDetail = await service.getPlaylistById(
        playlistSearch.playlists.first.id,
      );
      final pTracks = await service.getPlaylistTracks(playlistDetail.id);
      playlistTracksCount = pTracks.tracks.length;
    }

    // 3. Empty search query check
    final emptySearch = await service.searchTracks(
      query: 'zzzxq99887766nonexistentcadencetrack',
      limit: 10,
    );

    // 4. Invalid API key live check (never logging any real key)
    final badKeyService = AudiusService(
      environment: AudiusEnvironment(
        apiKey: 'invalid_test_key_000000000000',
        apiBaseUrl: audiusEnv.apiBaseUrl,
      ),
    );
    String invalidKeyOutcome;
    try {
      final res = await badKeyService.searchTracks(query: 'Bollywood', limit: 1);
      invalidKeyOutcome =
          'HTTP 200 (Audius allows public read fallback or accepted key; returned ${res.tracks.length} tracks)';
    } catch (e) {
      invalidKeyOutcome = 'Rejected with ${e.runtimeType}: $e';
    } finally {
      badKeyService.close(force: true);
    }

    final totalProbed = testedTracks.length;
    final totalPassed = testedTracks
        .where((t) => t['playableVerified'] == true)
        .length;
    final totalFailed = totalProbed - totalPassed;

    report['summary'] = <String, Object?>{
      'totalTracksProbed': totalProbed,
      'totalPlaybackPassed': totalPassed,
      'totalPlaybackFailed': totalFailed,
      'trendingTracksReturned': trending.tracks.length,
      'artistSearchCount': artistSearch.artists.length,
      'artistDetailVerified': artistDetail != null,
      'artistTracksCount': artistTracksCount,
      'playlistSearchCount': playlistSearch.playlists.length,
      'playlistDetailVerified': playlistDetail != null,
      'playlistTracksCount': playlistTracksCount,
      'emptySearchCount': emptySearch.tracks.length,
      'invalidKeyLiveBehavior': invalidKeyOutcome,
    };
    report['languages'] = languageResults;
    report['tracks'] = testedTracks;

    final outFile = File(
      r'C:\Users\hasaa\.gemini\antigravity\brain\08b3eb99-c18a-43a8-94a8-acbbb6807ac8\scratch\audius_live_audit_result.json',
    );
    await outFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
    );
    stdout.writeln(
      'AUDIT COMPLETE: probed=$totalProbed, passed=$totalPassed, failed=$totalFailed',
    );
  } finally {
    service.close(force: true);
    httpClient.close(force: true);
  }
}
