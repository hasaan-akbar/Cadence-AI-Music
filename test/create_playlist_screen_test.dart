import 'dart:typed_data';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/features/library/providers/library_provider.dart';
import 'package:cadence_ai/features/playlists/models/playlist_model.dart';
import 'package:cadence_ai/features/playlists/providers/playlist_provider.dart';
import 'package:cadence_ai/features/playlists/repositories/playlist_repository.dart';
import 'package:cadence_ai/features/playlists/screens/create_playlist_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeCreatePlaylistRepository extends PlaylistRepository {
  _FakeCreatePlaylistRepository({this.errorToThrow});

  Exception? errorToThrow;
  final List<Map<String, Object?>> createCalls = <Map<String, Object?>>[];
  final List<Map<String, Object?>> uploadCalls = <Map<String, Object?>>[];
  int _counter = 0;

  @override
  Future<PlaylistCoverUploadResult> uploadPlaylistCover({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    required String accessToken,
  }) async {
    uploadCalls.add(<String, Object?>{
      'fileName': fileName,
      'mimeType': mimeType,
      'sizeBytes': bytes.length,
    });
    if (errorToThrow != null) throw errorToThrow!;
    return PlaylistCoverUploadResult(
      mediaId: 'med_cover_1',
      url: '/api/v1/media/med_cover_1/stream',
      mimeType: mimeType,
      sizeBytes: bytes.length,
    );
  }

  @override
  Future<PlaylistModel> createPlaylist({
    required String name,
    String? description,
    String visibility = 'private',
    List<String> trackIds = const <String>[],
    String? artworkUrl,
    String? artworkMediaId,
    bool isAiGenerated = false,
    required String accessToken,
  }) async {
    createCalls.add(<String, Object?>{
      'name': name,
      'description': description,
      'visibility': visibility,
      'artworkUrl': artworkUrl,
      'artworkMediaId': artworkMediaId,
    });
    if (errorToThrow != null) throw errorToThrow!;
    _counter++;
    return PlaylistModel(
      id: 'pl_created_$_counter',
      title: name,
      ownerId: 'usr_a',
      description: description,
      coverUrl: artworkUrl,
      artworkMediaId: artworkMediaId,
      trackIds: trackIds,
      trackCount: trackIds.length,
      isPublic: visibility == 'public',
      visibility: visibility,
      isAiGenerated: isAiGenerated,
      isOwned: true,
      createdAt: DateTime.utc(2026, 6, 1),
      updatedAt: DateTime.utc(2026, 6, 1),
    );
  }
}

// Minimal valid 1x1 PNG bytes for Image.memory preview & GridFS upload test.
final Uint8List _samplePng = Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

void main() {
  Widget buildApp({
    required PlaylistProvider playlistProvider,
    required LibraryProvider libraryProvider,
    Future<SelectedCoverMedia?> Function()? onPickCoverImage,
    List<RouteSettings>? navigatedRoutes,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<PlaylistProvider>.value(value: playlistProvider),
        ChangeNotifierProvider<LibraryProvider>.value(value: libraryProvider),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: CreatePlaylistScreen(
          provider: playlistProvider,
          onPickCoverImage: onPickCoverImage,
        ),
        onGenerateRoute: (settings) {
          navigatedRoutes?.add(settings);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) =>
                Scaffold(body: Center(child: Text('Route: ${settings.name}'))),
          );
        },
      ),
    );
  }

  testWidgets(
    'validates required name and max lengths before calling backend',
    (tester) async {
      final repo = _FakeCreatePlaylistRepository();
      final playlistProvider = PlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      final libraryProvider = LibraryProvider(
        readAccessToken: () async => 'valid-token',
      );

      await tester.pumpWidget(
        buildApp(
          playlistProvider: playlistProvider,
          libraryProvider: libraryProvider,
        ),
      );
      await tester.pumpAndSettle();

      // Submit with empty name.
      await tester.tap(find.byKey(const Key('create_playlist_appbar_submit')));
      await tester.pumpAndSettle();
      expect(find.text('Playlist name is required.'), findsOneWidget);
      expect(repo.createCalls, isEmpty);

      // Enter > 100-char name and > 300-char description.
      await tester.ensureVisible(
        find.byKey(const Key('create_playlist_name_input')),
      );
      await tester.enterText(
        find.byKey(const Key('create_playlist_name_input')),
        'A' * 101,
      );
      await tester.ensureVisible(
        find.byKey(const Key('create_playlist_description_input')),
      );
      await tester.enterText(
        find.byKey(const Key('create_playlist_description_input')),
        'D' * 301,
      );
      await tester.tap(find.byKey(const Key('create_playlist_appbar_submit')));
      await tester.pumpAndSettle();
      expect(
        find.text('Playlist name must be 100 characters or fewer.'),
        findsOneWidget,
      );
      expect(
        find.text('Description must be 300 characters or fewer.'),
        findsOneWidget,
      );
      expect(repo.createCalls, isEmpty);
    },
  );

  testWidgets(
    'creates playlist with preset cover & public visibility and syncs immediately to PlaylistProvider and LibraryProvider',
    (tester) async {
      final repo = _FakeCreatePlaylistRepository();
      final playlistProvider = PlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      final libraryProvider = LibraryProvider(
        readAccessToken: () async => 'valid-token',
      );

      await tester.pumpWidget(
        buildApp(
          playlistProvider: playlistProvider,
          libraryProvider: libraryProvider,
        ),
      );
      await tester.pumpAndSettle();

      // Select Ultraviolet cover preset.
      await tester.tap(
        find.byKey(const Key('create_playlist_preset_ultraviolet')),
      );
      await tester.pumpAndSettle();

      // Enter playlist name and description.
      await tester.ensureVisible(
        find.byKey(const Key('create_playlist_name_input')),
      );
      await tester.enterText(
        find.byKey(const Key('create_playlist_name_input')),
        'Midnight Synth Lab',
      );
      await tester.ensureVisible(
        find.byKey(const Key('create_playlist_description_input')),
      );
      await tester.enterText(
        find.byKey(const Key('create_playlist_description_input')),
        'Deep nocturnal electronics for late coding sessions.',
      );

      // Switch visibility from Private (default) to Public.
      await tester.scrollUntilVisible(
        find.byKey(const Key('create_playlist_visibility_public')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('create_playlist_visibility_public')),
      );
      await tester.tap(
        find.byKey(const Key('create_playlist_visibility_public')),
      );
      await tester.pumpAndSettle();

      // Submit via bottom primary button.
      await tester.scrollUntilVisible(
        find.byKey(const Key('create_playlist_submit_button')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('create_playlist_submit_button')),
      );
      await tester.tap(find.byKey(const Key('create_playlist_submit_button')));
      await tester.pumpAndSettle();

      expect(repo.createCalls.length, 1);
      expect(repo.createCalls.first['name'], 'Midnight Synth Lab');
      expect(
        repo.createCalls.first['description'],
        'Deep nocturnal electronics for late coding sessions.',
      );
      expect(repo.createCalls.first['visibility'], 'public');
      expect(repo.createCalls.first['artworkUrl'], 'preset:ultraviolet');

      // Immediately present in PlaylistProvider AND LibraryProvider.
      expect(playlistProvider.playlists.length, 1);
      expect(playlistProvider.playlists.first.title, 'Midnight Synth Lab');
      expect(libraryProvider.playlists.length, 1);
      expect(libraryProvider.playlists.first.title, 'Midnight Synth Lab');
      expect(libraryProvider.counts.playlists, 1);
    },
  );

  testWidgets(
    'uploads selected cover bytes to GridFS before creating playlist',
    (tester) async {
      final repo = _FakeCreatePlaylistRepository();
      final playlistProvider = PlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      final libraryProvider = LibraryProvider(
        readAccessToken: () async => 'valid-token',
      );

      await tester.pumpWidget(
        buildApp(
          playlistProvider: playlistProvider,
          libraryProvider: libraryProvider,
          onPickCoverImage: () async => SelectedCoverMedia(
            fileName: 'vault_cover.png',
            mimeType: 'image/png',
            bytes: _samplePng,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('create_playlist_upload_cover_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('GridFS Cover Ready: vault_cover.png'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('create_playlist_name_input')),
        'GridFS Cover Mix',
      );
      await tester.tap(find.byKey(const Key('create_playlist_appbar_submit')));
      await tester.pumpAndSettle();

      expect(repo.uploadCalls.length, 1);
      expect(repo.uploadCalls.first['fileName'], 'vault_cover.png');
      expect(repo.createCalls.length, 1);
      expect(repo.createCalls.first['artworkMediaId'], 'med_cover_1');
      expect(
        repo.createCalls.first['artworkUrl'],
        '/api/v1/media/med_cover_1/stream',
      );
      expect(
        libraryProvider.playlists.first.artworkUrl,
        '/api/v1/media/med_cover_1/stream',
      );
    },
  );

  testWidgets('blocks guests with Sign In gate', (tester) async {
    final navigated = <RouteSettings>[];
    final guestProvider = PlaylistProvider(
      repository: _FakeCreatePlaylistRepository(),
    );
    final libraryProvider = LibraryProvider();

    await tester.pumpWidget(
      buildApp(
        playlistProvider: guestProvider,
        libraryProvider: libraryProvider,
        navigatedRoutes: navigated,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign In to Create Playlists'), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('create_playlist_guest_signin_button')),
    );
    await tester.pumpAndSettle();
    expect(navigated.last.name, RouteNames.signIn);
  });

  testWidgets('surfaces 401 session expired banner during submit', (
    tester,
  ) async {
    final failingRepo = _FakeCreatePlaylistRepository(
      errorToThrow: const UnauthorizedNetworkException('Session expired.'),
    );
    final authProvider = PlaylistProvider(
      repository: failingRepo,
      readAccessToken: () async => 'expired-token',
    );
    final libraryProvider = LibraryProvider();

    await tester.pumpWidget(
      buildApp(
        playlistProvider: authProvider,
        libraryProvider: libraryProvider,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('create_playlist_name_input')),
    );
    await tester.enterText(
      find.byKey(const Key('create_playlist_name_input')),
      'Will Fail With 401',
    );
    await tester.tap(find.byKey(const Key('create_playlist_appbar_submit')));
    await tester.pumpAndSettle();
    expect(
      find.text('Your session expired. Sign in again to save this playlist.'),
      findsOneWidget,
    );
  });
}
