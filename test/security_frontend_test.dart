import 'package:cadence_ai/core/routing/app_router.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/core/utils/logger.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/authentication/services/secure_auth_storage_service.dart';
import 'package:cadence_ai/features/local_music/models/local_track_model.dart';
import 'package:cadence_ai/features/local_music/services/local_music_import_service.dart';
import 'package:cadence_ai/features/local_music/services/local_music_metadata_service.dart';
import 'package:cadence_ai/features/local_music/services/local_music_platform_channel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _EmptySecureGateway implements SecureStorageGateway {
  @override
  Future<void> delete(String key) async {}
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
}

class _StubLocalGateway implements LocalMusicPlatformGateway {
  @override
  Future<DeviceAudioScanResponse> scanDeviceAudio() async =>
      const DeviceAudioScanResponse();

  @override
  Stream<LocalScanProgress> get scanProgressStream =>
      const Stream<LocalScanProgress>.empty();

  @override
  Future<AudioPickerResponse> pickAudioFiles() async =>
      const AudioPickerResponse(cancelled: true);

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<String> uris,
  ) async {
    return uris
        .map(
          (uri) => ExtractedAudioMetadata(
            uri: uri,
            fileName: 'safe_song.mp3',
            title: 'Clean\u0000Title\u202Eevil',
            artist: 'Artist\u0007Name',
            album: 'Album\uFEFFOne',
            durationMs: 120000,
            sizeBytes: 4096,
            mimeType: 'audio/mpeg',
            isAccessible: true,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<Map<String, String?>> extractArtworkBatch(
    List<ArtworkExtractionRequest> requests,
  ) async => const <String, String?>{};

  @override
  Future<Map<String, bool>> checkUrisAccessible(List<String> uris) async =>
      <String, bool>{for (final u in uris) u: true};

  @override
  Future<void> releaseUriPermission({String? uri, String? artworkPath}) async {}

  @override
  Future<String?> getStorageDirectory() async => null;
}

void main() {
  group('Flutter Route Guard Protection', () {
    testWidgets(
      'redirects unauthenticated users away from protected creation/account routes to Sign In',
      (tester) async {
        for (final route in const <String>[
          RouteNames.profile,
          RouteNames.securitySettings,
          RouteNames.createPlaylist,
          RouteNames.lyricsEditor,
          RouteNames.acousticPrompt,
          RouteNames.stemIsolation,
        ]) {
          final auth = AuthProvider(
            repository: AuthRepository(
              secureStorage: SecureAuthStorageService(
                gateway: _EmptySecureGateway(),
              ),
            ),
          );
          addTearDown(auth.dispose);

          await tester.pumpWidget(
            ChangeNotifierProvider<AuthProvider>.value(
              value: auth,
              child: MaterialApp(
                theme: AppTheme.darkTheme,
                initialRoute: route,
                onGenerateRoute: (settings) {
                  if (settings.name == RouteNames.signIn) {
                    return MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(body: Text('SIGN_IN_GATE')),
                    );
                  }
                  return AppRouter.onGenerateRoute(settings);
                },
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.text('SIGN_IN_GATE'),
            findsOneWidget,
            reason: 'Route $route must redirect unauthenticated users to Sign In',
          );
        }
      },
    );
  });

  group('Local Music Security (Path Traversal, Scheme & Metadata Sanitization)', () {
    test('rejects traversal paths, remote schemes, NUL bytes, and oversized files', () async {
      expect(LocalAudioFormats.isSafeLocalUri('content://media/external/audio/1'), isTrue);
      expect(LocalAudioFormats.isSafeLocalUri('file:///storage/emulated/0/Music/a.mp3'), isTrue);
      expect(LocalAudioFormats.isSafeLocalUri(r'C:\Music\track.mp3'), isTrue);

      expect(LocalAudioFormats.isSafeLocalUri('file:///storage/../../etc/passwd.mp3'), isFalse);
      expect(LocalAudioFormats.isSafeLocalUri('content://media/%2e%2e/secret.mp3'), isFalse);
      expect(LocalAudioFormats.isSafeLocalUri('javascript:alert(1).mp3'), isFalse);
      expect(LocalAudioFormats.isSafeLocalUri('http://169.254.169.254/track.mp3'), isFalse);
      expect(LocalAudioFormats.isSafeLocalUri('file:///music/a\u0000.mp3'), isFalse);

      final gw = _StubLocalGateway();
      final service = LocalMusicImportService(
        gateway: gw,
        metadataService: LocalMusicMetadataService(gateway: gw),
      );
      final result = await service.processPickedFiles(
        existingUris: const <String>{},
        pickedFiles: const <PickedAudioFile>[
          PickedAudioFile(
            uri: 'file:///storage/../../etc/shadow.mp3',
            fileName: '../../shadow.mp3',
            mimeType: 'audio/mpeg',
            sizeBytes: 1024,
          ),
          PickedAudioFile(
            uri: 'http://evil.example/song.mp3',
            fileName: 'song.mp3',
            mimeType: 'audio/mpeg',
            sizeBytes: 1024,
          ),
          PickedAudioFile(
            uri: 'content://media/external/audio/huge',
            fileName: 'huge.flac',
            mimeType: 'audio/flac',
            sizeBytes: LocalAudioFormats.maxLocalAudioSizeBytes + 1,
          ),
          PickedAudioFile(
            uri: 'content://media/external/audio/42',
            fileName: 'safe_song.mp3',
            mimeType: 'audio/mpeg',
            sizeBytes: 4096,
          ),
        ],
      );

      expect(result.importedTracks.length, 1);
      expect(result.unsupportedFiles.length, 3);
      final track = result.importedTracks.first;
      expect(track.title, 'CleanTitleevil');
      expect(track.artist, 'ArtistName');
      expect(track.album, 'AlbumOne');
    });
  });

  group('Sensitive Log Redaction', () {
    test('redacts Bearer JWTs, passwords, MongoDB URIs, emails, and query tokens', () {
      const sample =
          'Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NSJ9.abcdefgh1234 '
          'mongodb+srv://user:secretPass@cluster.mongodb.net/db '
          'password=MyPassword123 user@cadence.ai ?token=abc12345';
      final clean = AppLogger.redactSensitive(sample);
      expect(clean, isNot(contains('secretPass')));
      expect(clean, isNot(contains('MyPassword123')));
      expect(clean, isNot(contains('eyJhbGci')));
      expect(clean, isNot(contains('user@cadence.ai')));
      expect(clean, isNot(contains('abc12345')));
    });
  });
}
