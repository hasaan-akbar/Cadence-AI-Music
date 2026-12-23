import '../../library/providers/library_provider.dart';
import '../../local_music/providers/local_music_provider.dart';
import '../../music_player/providers/player_provider.dart';
import '../../music_player/providers/queue_provider.dart';
import '../../online_music/providers/online_music_provider.dart';
import '../../playlists/providers/playlist_provider.dart';
import '../models/music_context_model.dart';

/// Read-only music context adapter that aggregates live playback, queue,
/// local music, online music, saved playlists, and favorite tracks from
/// existing app providers without modifying the music player or duplicating
/// provider state (Phase 7.1 + 7.2).
class MusicContextProvider {
  const MusicContextProvider({
    this.playerProvider,
    this.queueProvider,
    this.localMusicProvider,
    this.onlineMusicProvider,
    this.playlistProvider,
    this.libraryProvider,
  });

  final PlayerProvider? playerProvider;
  final QueueProvider? queueProvider;
  final LocalMusicProvider? localMusicProvider;
  final OnlineMusicProvider? onlineMusicProvider;
  final PlaylistProvider? playlistProvider;
  final LibraryProvider? libraryProvider;

  /// Captures an immutable [MusicContextSnapshot] containing strictly the
  /// information currently available across mounted providers.
  MusicContextSnapshot captureSnapshot() {
    final playbackState = playerProvider?.state;
    final currentTrack = playbackState?.currentTrack;
    final queueTracks = queueProvider?.queue ?? const [];

    final upcomingIds = queueTracks
        .map((t) => t.id)
        .where((id) => id.trim().isNotEmpty && id != currentTrack?.id)
        .take(20)
        .toList(growable: false);

    // Local music context
    final localAll = localMusicProvider?.allTracks ?? const [];
    final localCount = localAll.isNotEmpty ? localAll.length : null;
    final localSamples = localAll
        .take(8)
        .map((t) => _formatTrackSummary(t.title, t.artist))
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    final recentLocalTitles = (localMusicProvider?.recentlyPlayedTracks ?? const [])
        .take(10)
        .map((t) => t.title.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);

    // Online discovery context
    final onlineTrending = onlineMusicProvider?.trendingTracks ?? const [];
    final onlineCount = onlineTrending.isNotEmpty
        ? onlineTrending.length
        : null;
    final onlineGenres = (onlineMusicProvider?.genres ?? const [])
        .map((g) => g.name.trim())
        .where((s) => s.isNotEmpty)
        .take(8)
        .toList(growable: false);
    final onlineSamples = onlineTrending
        .take(8)
        .map((t) => _formatTrackSummary(t.name, t.artistName))
        .where((s) => s.isNotEmpty)
        .toList(growable: false);

    // Saved playlists (cloud + local)
    final savedPlaylistNames = <String>[];
    for (final pl in playlistProvider?.playlists ?? const []) {
      final title = pl.title.trim();
      if (title.isNotEmpty && !savedPlaylistNames.contains(title)) {
        savedPlaylistNames.add(title);
      }
      if (savedPlaylistNames.length >= 10) break;
    }
    if (savedPlaylistNames.length < 10) {
      for (final localPl in localMusicProvider?.localPlaylists ?? const []) {
        final title = localPl.name.trim();
        if (title.isNotEmpty && !savedPlaylistNames.contains(title)) {
          savedPlaylistNames.add(title);
        }
        if (savedPlaylistNames.length >= 10) break;
      }
    }

    // Favorite tracks (cloud library + local favorites)
    final favoriteSamples = <String>[];
    final cloudLiked = libraryProvider?.likedSongs.isNotEmpty == true
        ? libraryProvider!.likedSongs
        : (libraryProvider?.likedTracks ?? const []);
    for (final item in cloudLiked) {
      final summary = _formatTrackSummary(item.title, item.subtitle);
      if (summary.isNotEmpty && !favoriteSamples.contains(summary)) {
        favoriteSamples.add(summary);
      }
      if (favoriteSamples.length >= 10) break;
    }
    if (favoriteSamples.length < 10) {
      for (final localFav in localMusicProvider?.favoriteTracks ?? const []) {
        final summary = _formatTrackSummary(localFav.title, localFav.artist);
        if (summary.isNotEmpty && !favoriteSamples.contains(summary)) {
          favoriteSamples.add(summary);
        }
        if (favoriteSamples.length >= 10) break;
      }
    }

    return MusicContextSnapshot(
      activeTrackId: currentTrack?.id,
      activeTrackTitle: currentTrack?.title,
      activeArtistName: currentTrack?.artistName,
      activeAlbumTitle: currentTrack?.albumTitle,
      activeLanguage: currentTrack?.language.code,
      playbackStatus: playbackState?.status.name,
      queueTrackIds: upcomingIds,
      recentTrackTitles: recentLocalTitles,
      contextLabel: playbackState?.contextLabel,
      localTrackCount: localCount,
      localTrackSamples: localSamples,
      onlineTrackCount: onlineCount,
      onlineGenres: onlineGenres,
      onlineTrackSamples: onlineSamples,
      savedPlaylistNames: List<String>.unmodifiable(savedPlaylistNames),
      favoriteTrackSamples: List<String>.unmodifiable(favoriteSamples),
    );
  }

  /// Convenience helper returning `null` when no music context is active, or
  /// the serialized API payload ready for `POST /api/v1/assistant/messages`.
  Map<String, dynamic>? captureApiContext() {
    final snapshot = captureSnapshot();
    if (snapshot.isEmpty) return null;
    final map = snapshot.toApiJson();
    return map.isEmpty ? null : map;
  }

  static String _formatTrackSummary(String title, String? artist) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return '';
    final cleanArtist = artist?.trim() ?? '';
    if (cleanArtist.isEmpty) return cleanTitle;
    return '$cleanTitle — $cleanArtist';
  }
}
