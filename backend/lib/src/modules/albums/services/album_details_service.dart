import '../../../shared/exceptions/api_exception.dart';
import '../models/album_details_model.dart';
import '../repositories/album_details_repository.dart';

/// Business logic for composing Album Details from canonical MongoDB catalog
/// collections (`albums`, `artists`, `tracks`) with optional authenticated
/// user state (`saved_albums`, `liked_tracks`, SRS FR-ALB-01, BR-002).
class AlbumDetailsService {
  const AlbumDetailsService(this._repository);

  final AlbumDetailsRepository _repository;

  /// Resolves an album, its artist summary, ordered tracklist, aggregate
  /// duration, and optional authenticated save/like states. Strictly read-only.
  Future<Map<String, Object?>> getAlbumDetails({
    required String albumId,
    String? userId,
  }) async {
    final trimmed = albumId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'albumId is required.',
        code: 'invalid_album_id',
      );
    }

    final album = await _repository.findAlbumById(trimmed);
    if (album == null) {
      throw const NotFoundException('Album not found.');
    }

    final artist = await _repository.findArtistById(album.artistId);
    final tracks = await _repository.findTracksForAlbum(
      albumId: album.albumId,
      trackIds: album.trackIds,
    );

    final trackIds = tracks.map((t) => t.trackId).toList(growable: false);
    final isSaved = (userId != null && userId.isNotEmpty)
        ? await _repository.isAlbumSavedByUser(
            userId: userId,
            albumId: album.albumId,
          )
        : false;
    final likedIds = (userId != null && userId.isNotEmpty)
        ? await _repository.findLikedTrackIds(
            userId: userId,
            trackIds: trackIds,
          )
        : const <String>{};

    var totalDurationSeconds = 0;
    var aiSynthesizedCount = 0;
    final genreSet = <String>{...album.genres};
    final trackEntries = <AlbumTrackEntry>[];

    for (var i = 0; i < tracks.length; i++) {
      final track = tracks[i];
      totalDurationSeconds += track.durationSeconds;
      if (track.isAiSynthesized) {
        aiSynthesizedCount++;
      }
      for (final g in track.genres) {
        if (g.trim().isNotEmpty) genreSet.add(g.trim());
      }
      trackEntries.add(
        AlbumTrackEntry(
          trackNumber: i + 1,
          track: track,
          isLiked: likedIds.contains(track.trackId),
        ),
      );
    }

    final effectiveArtist =
        artist ??
        AlbumArtistSummary(
          artistId: album.artistId,
          name: album.artistName.isNotEmpty
              ? album.artistName
              : 'Cadence Artist',
          genres: genreSet.toList(growable: false),
        );

    return <String, Object?>{
      'album': <String, Object?>{
        ...album.toApiJson(),
        'genres': genreSet.toList(growable: false),
        'trackIds': trackIds,
      },
      'artist': effectiveArtist.toApiJson(),
      'tracks': trackEntries.map((e) => e.toApiJson()).toList(growable: false),
      'trackCount': trackEntries.length,
      'totalDurationSeconds': totalDurationSeconds,
      'aiSynthesizedCount': aiSynthesizedCount,
      'isSaved': isSaved,
    };
  }
}
