import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../../album/models/album_model.dart';
import '../models/artist_model.dart';
import '../repositories/artist_repository.dart';

/// Outcome of an authenticated artist follow or track like action.
enum ArtistActionStatus { added, removed, requiresAuth, sessionExpired, failed }

/// Manages state for the Cadence AI Artist Profile screen (SRS FR-ART-01,
/// FR-LIB-04, FR-LIB-02, BR-001, BR-002).
class ArtistProvider extends ChangeNotifier {
  ArtistProvider({ArtistRepository? repository, this.readAccessToken})
    : _repository = repository ?? ArtistRepository();

  final ArtistRepository _repository;
  final Future<String?> Function()? readAccessToken;

  ArtistProfilePayload? _profile;
  String? _loadedArtistId;
  bool _isLoading = false;
  bool _isTogglingFollow = false;
  bool _isShuffleEnabled = false;
  bool _showAllPopular = false;
  bool _notFound = false;
  bool _sessionExpired = false;
  Failure? _failure;

  ArtistDiscographyPayload? _discography;
  String? _loadedDiscographyArtistId;
  String _discographyFilter = 'all';
  String _discographySort = 'latest';
  String _discographyQuery = '';
  bool _isDiscographyGridView = true;
  bool _isLoadingDiscography = false;
  bool _isLoadingMoreDiscography = false;
  bool _discographyNotFound = false;
  Failure? _discographyFailure;

  ArtistProfilePayload? get profile => _profile;
  ArtistDiscographyPayload? get discography => _discography;
  List<DiscographyReleaseItem> get discographyReleases =>
      _discography?.releases ?? const <DiscographyReleaseItem>[];
  String? get loadedDiscographyArtistId => _loadedDiscographyArtistId;
  String get discographyFilter => _discographyFilter;
  String get discographySort => _discographySort;
  String get discographyQuery => _discographyQuery;
  bool get isDiscographyGridView => _isDiscographyGridView;
  bool get isLoadingDiscography => _isLoadingDiscography;
  bool get isLoadingMoreDiscography => _isLoadingMoreDiscography;
  bool get discographyNotFound => _discographyNotFound;
  Failure? get discographyFailure => _discographyFailure;
  ArtistModel? get artist => _profile?.artist;
  List<ArtistTrackItem> get popularTracks =>
      _profile?.popularTracks ?? const <ArtistTrackItem>[];
  List<AlbumModel> get albums => _profile?.albums ?? const <AlbumModel>[];
  List<ArtistAppearsOnItem> get appearsOn =>
      _profile?.appearsOn ?? const <ArtistAppearsOnItem>[];
  List<ArtistModel> get relatedArtists =>
      _profile?.relatedArtists ?? const <ArtistModel>[];
  bool get isFollowing => _profile?.isFollowing ?? false;
  String? get loadedArtistId => _loadedArtistId;
  bool get isLoading => _isLoading;
  bool get isTogglingFollow => _isTogglingFollow;
  bool get isShuffleEnabled => _isShuffleEnabled;
  bool get showAllPopular => _showAllPopular;
  bool get notFound => _notFound;
  bool get sessionExpired => _sessionExpired;
  Failure? get failure => _failure;

  /// Loads artist metadata, bio, popular tracks, discography, playlists, and
  /// related artists from `GET /api/v1/artists/<artistId>`.
  Future<void> loadArtist(String artistId) async {
    final trimmed = artistId.trim();
    if (trimmed.isEmpty) {
      _profile = null;
      _loadedArtistId = null;
      _notFound = true;
      _failure = null;
      notifyListeners();
      return;
    }

    _loadedArtistId = trimmed;
    _isLoading = true;
    _notFound = false;
    _sessionExpired = false;
    _failure = null;
    notifyListeners();

    try {
      final token = await readAccessToken?.call();
      final payload = await _repository.getArtistProfile(
        trimmed,
        accessToken: token,
      );
      if (payload == null) {
        _profile = null;
        _notFound = true;
      } else {
        _profile = payload;
      }
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
    } on NetworkException catch (e) {
      if (e.statusCode == 404) {
        _profile = null;
        _notFound = true;
      } else {
        _failure = ErrorHandler.handle(e);
      }
    } catch (e) {
      _failure = ErrorHandler.handle(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void toggleShuffle() {
    _isShuffleEnabled = !_isShuffleEnabled;
    notifyListeners();
  }

  void toggleShowAllPopular() {
    _showAllPopular = !_showAllPopular;
    notifyListeners();
  }

  /// Toggles followed state for the current artist via
  /// `POST /api/v1/library/artists/<artistId>/follow` (SRS FR-LIB-04).
  Future<ArtistActionStatus> toggleFollow() async {
    final current = _profile;
    if (current == null || _isTogglingFollow) return ArtistActionStatus.failed;

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) {
      return ArtistActionStatus.requiresAuth;
    }

    final targetFollow = !current.isFollowing;
    _isTogglingFollow = true;
    _profile = current.copyWith(isFollowing: targetFollow);
    notifyListeners();

    try {
      final serverFollowed = await _repository.toggleFollowArtist(
        artistId: current.artist.id,
        accessToken: token,
      );
      if (_profile != null && _profile!.isFollowing != serverFollowed) {
        _profile = _profile!.copyWith(isFollowing: serverFollowed);
      }
      return serverFollowed
          ? ArtistActionStatus.added
          : ArtistActionStatus.removed;
    } on UnauthorizedNetworkException catch (e) {
      _profile = current;
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
      return ArtistActionStatus.sessionExpired;
    } catch (e) {
      _profile = current;
      AppLogger.warning('Unable to toggle artist follow: $e');
      return ArtistActionStatus.failed;
    } finally {
      _isTogglingFollow = false;
      notifyListeners();
    }
  }

  /// Toggles liked status for a track on the artist profile.
  Future<ArtistActionStatus> toggleTrackLike(String trackId) async {
    final current = _profile;
    if (current == null || trackId.trim().isEmpty) {
      return ArtistActionStatus.failed;
    }

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) {
      return ArtistActionStatus.requiresAuth;
    }

    final idx = current.popularTracks.indexWhere((t) => t.track.id == trackId);
    if (idx < 0) return ArtistActionStatus.failed;

    final targetLiked = !current.popularTracks[idx].isLiked;
    final optimistic = List<ArtistTrackItem>.of(current.popularTracks);
    optimistic[idx] = optimistic[idx].copyWith(isLiked: targetLiked);
    _profile = current.copyWith(popularTracks: optimistic);
    notifyListeners();

    try {
      final serverLiked = await _repository.toggleTrackLike(
        trackId: trackId,
        accessToken: token,
      );
      if (_profile != null && serverLiked != targetLiked) {
        final reconciled = List<ArtistTrackItem>.of(_profile!.popularTracks);
        final pos = reconciled.indexWhere((t) => t.track.id == trackId);
        if (pos >= 0) {
          reconciled[pos] = reconciled[pos].copyWith(isLiked: serverLiked);
          _profile = _profile!.copyWith(popularTracks: reconciled);
          notifyListeners();
        }
      }
      return serverLiked
          ? ArtistActionStatus.added
          : ArtistActionStatus.removed;
    } on UnauthorizedNetworkException catch (e) {
      _profile = current;
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
      notifyListeners();
      return ArtistActionStatus.sessionExpired;
    } catch (e) {
      _profile = current;
      AppLogger.warning('Unable to toggle artist track like: $e');
      notifyListeners();
      return ArtistActionStatus.failed;
    }
  }

  /// Loads the artist's discography from
  /// `GET /api/v1/artists/<artistId>/discography` with filtering, sorting,
  /// search, and pagination.
  Future<void> loadDiscography(
    String artistId, {
    String? type,
    String? sort,
    String? query,
    int page = 1,
    bool append = false,
  }) async {
    final trimmed = artistId.trim();
    if (trimmed.isEmpty) {
      _discography = null;
      _loadedDiscographyArtistId = null;
      _discographyNotFound = true;
      _discographyFailure = null;
      notifyListeners();
      return;
    }

    final targetType = type ?? _discographyFilter;
    final targetSort = sort ?? _discographySort;
    final targetQuery = query ?? _discographyQuery;

    _loadedDiscographyArtistId = trimmed;
    _discographyFilter = targetType;
    _discographySort = targetSort;
    _discographyQuery = targetQuery;
    _discographyNotFound = false;
    _sessionExpired = false;
    _discographyFailure = null;
    if (append) {
      _isLoadingMoreDiscography = true;
    } else {
      _isLoadingDiscography = true;
    }
    notifyListeners();

    try {
      final token = await readAccessToken?.call();
      final payload = await _repository.getArtistDiscography(
        trimmed,
        accessToken: token,
        type: targetType,
        sort: targetSort,
        query: targetQuery,
        page: page,
      );
      if (payload == null) {
        if (!append) {
          _discography = null;
          _discographyNotFound = true;
        }
      } else if (append && _discography != null) {
        final existingIds = _discography!.releases
            .map((r) => r.album.id)
            .toSet();
        final merged = <DiscographyReleaseItem>[
          ..._discography!.releases,
          for (final next in payload.releases)
            if (existingIds.add(next.album.id)) next,
        ];
        _discography = payload.copyWith(releases: merged);
      } else {
        _discography = payload;
      }
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _discographyFailure = ErrorHandler.handle(e);
    } on NetworkException catch (e) {
      if (e.statusCode == 404) {
        _discography = null;
        _discographyNotFound = true;
      } else {
        _discographyFailure = ErrorHandler.handle(e);
      }
    } catch (e) {
      _discographyFailure = ErrorHandler.handle(e);
    } finally {
      _isLoadingDiscography = false;
      _isLoadingMoreDiscography = false;
      notifyListeners();
    }
  }

  Future<void> loadMoreDiscography() async {
    final current = _discography;
    final id = _loadedDiscographyArtistId;
    if (current == null ||
        id == null ||
        !current.pagination.hasMore ||
        _isLoadingMoreDiscography) {
      return;
    }
    await loadDiscography(id, page: current.pagination.page + 1, append: true);
  }

  Future<void> selectDiscographyFilter(String type) async {
    final id = _loadedDiscographyArtistId;
    if (id == null || (type == _discographyFilter && _discography != null)) {
      return;
    }
    await loadDiscography(id, type: type, page: 1);
  }

  Future<void> selectDiscographySort(String sort) async {
    final id = _loadedDiscographyArtistId;
    if (id == null || (sort == _discographySort && _discography != null)) {
      return;
    }
    await loadDiscography(id, sort: sort, page: 1);
  }

  Future<void> setDiscographySearchQuery(String query) async {
    final id = _loadedDiscographyArtistId;
    final trimmed = query.trim();
    if (id == null || (trimmed == _discographyQuery && _discography != null)) {
      return;
    }
    await loadDiscography(id, query: trimmed, page: 1);
  }

  void setDiscographyGridView(bool grid) {
    if (_isDiscographyGridView == grid) return;
    _isDiscographyGridView = grid;
    notifyListeners();
  }

  /// Toggles saved-album state for a release in the discography list with
  /// optimistic update and rollback on failure.
  Future<ArtistActionStatus> toggleDiscographyAlbumSave(String albumId) async {
    final current = _discography;
    if (current == null || albumId.trim().isEmpty) {
      return ArtistActionStatus.failed;
    }

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) {
      return ArtistActionStatus.requiresAuth;
    }

    final idx = current.releases.indexWhere((r) => r.album.id == albumId);
    if (idx < 0) return ArtistActionStatus.failed;

    final targetSaved = !current.releases[idx].isSaved;
    final optimistic = List<DiscographyReleaseItem>.of(current.releases);
    optimistic[idx] = optimistic[idx].copyWith(isSaved: targetSaved);
    _discography = current.copyWith(releases: optimistic);
    notifyListeners();

    try {
      final serverSaved = await _repository.toggleSavedAlbum(
        albumId: albumId,
        accessToken: token,
      );
      if (_discography != null && serverSaved != targetSaved) {
        final reconciled = List<DiscographyReleaseItem>.of(
          _discography!.releases,
        );
        final pos = reconciled.indexWhere((r) => r.album.id == albumId);
        if (pos >= 0) {
          reconciled[pos] = reconciled[pos].copyWith(isSaved: serverSaved);
          _discography = _discography!.copyWith(releases: reconciled);
          notifyListeners();
        }
      }
      return serverSaved
          ? ArtistActionStatus.added
          : ArtistActionStatus.removed;
    } on UnauthorizedNetworkException catch (e) {
      _discography = current;
      _sessionExpired = true;
      _discographyFailure = ErrorHandler.handle(e);
      notifyListeners();
      return ArtistActionStatus.sessionExpired;
    } catch (e) {
      _discography = current;
      AppLogger.warning('Unable to toggle discography album save: $e');
      notifyListeners();
      return ArtistActionStatus.failed;
    }
  }

  /// Persists an explicit track play in MongoDB `listening_history` when signed in.
  Future<void> recordTrackPlay(String trackId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty || trackId.trim().isEmpty) return;
    try {
      await _repository.recordPlay(trackId: trackId, accessToken: token);
    } catch (e) {
      AppLogger.warning('Unable to record artist track play: $e');
    }
  }
}
