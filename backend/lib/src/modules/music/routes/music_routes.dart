import 'package:shelf_router/shelf_router.dart';

import '../controllers/music_controller.dart';

/// Registers online music discovery and streaming endpoints under `/api/v1/music`.
///
/// Exposed Jamendo & multi-provider routes:
/// - `GET /api/v1/music/online/search` (`?provider=jamendo|audius|all`)
/// - `GET /api/v1/music/online/trending` (`?provider=jamendo|audius|all`)
/// - `GET /api/v1/music/online/track/<id>`
/// - `GET /api/v1/music/online/genres`
/// - `GET /api/v1/music/online/artists`
/// - `GET /api/v1/music/online/artists/<id>`
/// - `GET /api/v1/music/online/artists/<id>/tracks`
/// - `GET /api/v1/music/online/albums`
/// - `GET /api/v1/music/online/albums/<id>`
/// - `GET /api/v1/music/online/albums/<id>/tracks`
///
/// Exposed Audius routes:
/// - `GET /api/v1/music/online/audius/search`
/// - `GET /api/v1/music/online/audius/trending`
/// - `GET /api/v1/music/online/audius/tracks/<id>`
/// - `GET /api/v1/music/online/audius/tracks/<id>/stream`
/// - `GET /api/v1/music/online/audius/artists/search`
/// - `GET /api/v1/music/online/audius/artists/<id>`
/// - `GET /api/v1/music/online/audius/artists/<id>/tracks`
/// - `GET /api/v1/music/online/audius/playlists/search`
/// - `GET /api/v1/music/online/audius/playlists/<id>`
/// - `GET /api/v1/music/online/audius/playlists/<id>/tracks`
class MusicRoutes {
  const MusicRoutes({required this._controller});

  final MusicController _controller;

  Router get router {
    final router = Router();
    // Existing Jamendo / multi-provider endpoints
    router.get('/online/search', _controller.searchOnlineMusic);
    router.get('/online/trending', _controller.getTrendingOnlineMusic);
    router.get('/online/track/<id>', _controller.getOnlineTrackDetails);
    router.get('/online/genres', _controller.getOnlineGenres);
    router.get('/online/artists', _controller.getPopularOnlineArtists);
    router.get('/online/artists/<id>/tracks', _controller.getOnlineArtistTracks);
    router.get('/online/artists/<id>', _controller.getOnlineArtistDetails);
    router.get('/online/albums', _controller.getFeaturedOnlineAlbums);
    router.get('/online/albums/<id>/tracks', _controller.getOnlineAlbumTracks);
    router.get('/online/albums/<id>', _controller.getOnlineAlbumDetails);

    // Audius REST API v1 endpoints
    router.get('/online/audius/search', _controller.searchAudiusTracks);
    router.get('/online/audius/trending', _controller.getTrendingAudiusTracks);
    router.get(
      '/online/audius/tracks/<id>/stream',
      _controller.streamAudiusTrack,
    );
    router.get('/online/audius/tracks/<id>', _controller.getAudiusTrackDetails);
    router.get(
      '/online/audius/artists/search',
      _controller.searchAudiusArtists,
    );
    router.get(
      '/online/audius/artists/<id>/tracks',
      _controller.getAudiusArtistTracks,
    );
    router.get(
      '/online/audius/artists/<id>',
      _controller.getAudiusArtistDetails,
    );
    router.get(
      '/online/audius/playlists/search',
      _controller.searchAudiusPlaylists,
    );
    router.get(
      '/online/audius/playlists/<id>/tracks',
      _controller.getAudiusPlaylistTracks,
    );
    router.get(
      '/online/audius/playlists/<id>',
      _controller.getAudiusPlaylistDetails,
    );
    return router;
  }
}
