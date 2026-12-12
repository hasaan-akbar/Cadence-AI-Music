import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../../album/models/album_model.dart';
import '../models/library_item_model.dart';
import '../repositories/library_repository.dart';

/// State provider for the authenticated user's personal music library
/// (SRS Screen 23, FR-LIB-01..04, BR-001, BR-002).
class LibraryProvider extends ChangeNotifier {
  LibraryProvider({LibraryRepository? repository, this.readAccessToken})
    : _repository = repository ?? LibraryRepository();

  final LibraryRepository _repository;
  final Future<String?> Function()? readAccessToken;

  LibraryOverviewPayload _overview = const LibraryOverviewPayload();
  LikedSongsPayload _likedSongsPayload = const LikedSongsPayload();
  SavedAlbumsPayload _savedAlbumsPayload = const SavedAlbumsPayload();
  String _selectedTab = 'all';
  String _selectedSort = 'recent';
  String _searchQuery = '';
  bool _isGridView = true;
  bool _isLoading = false;
  bool _hasLoadedOnce = false;
  bool _requiresAuth = false;
  bool _sessionExpired = false;
  Failure? _failure;

  String _likedSort = 'recent';
  String _likedFilter = 'all';
  String? _likedGenre;
  String _likedSearchQuery = '';
  bool _isShuffleEnabled = false;
  bool _isLoadingLiked = false;
  bool _hasLoadedLiked = false;
  Failure? _likedFailure;

  String _albumsSort = 'recent';
  String? _albumsGenre;
  String _albumsSearchQuery = '';
  bool _isAlbumsGridView = true;
  bool _isLoadingAlbums = false;
  bool _hasLoadedAlbums = false;
  Failure? _albumsFailure;

  LibraryOverviewPayload get overview => _overview;
  LikedSongsPayload get likedSongsPayload => _likedSongsPayload;
  SavedAlbumsPayload get savedAlbumsPayload => _savedAlbumsPayload;
  List<SavedAlbumEntry> get savedAlbumEntries => _savedAlbumsPayload.albums;
  List<LibraryItemModel> get likedSongs => _likedSongsPayload.tracks;
  LibraryCountsModel get counts => _overview.counts;
  List<LibraryItemModel> get items => _overview.items;
  List<LibraryItemModel> get playlists => _overview.playlists;
  List<LibraryItemModel> get likedTracks => _overview.likedTracks;
  List<LibraryItemModel> get aiSyntheses => _overview.aiSyntheses;
  List<LibraryItemModel> get savedAlbums => _overview.savedAlbums;
  List<LibraryItemModel> get followedArtists => _overview.followedArtists;
  List<LibraryItemModel> get recentActivity => _overview.recentActivity;

  String get selectedTab => _selectedTab;
  String get selectedSort => _selectedSort;
  String get searchQuery => _searchQuery;
  bool get isGridView => _isGridView;
  bool get isLoading => _isLoading;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get requiresAuth => _requiresAuth;
  bool get sessionExpired => _sessionExpired;
  Failure? get failure => _failure;

  String get likedSort => _likedSort;
  String get likedFilter => _likedFilter;
  String? get likedGenre => _likedGenre;
  String get likedSearchQuery => _likedSearchQuery;
  bool get isShuffleEnabled => _isShuffleEnabled;
  bool get isLoadingLiked => _isLoadingLiked;
  bool get hasLoadedLiked => _hasLoadedLiked;
  Failure? get likedFailure => _likedFailure;

  String get albumsSort => _albumsSort;
  String? get albumsGenre => _albumsGenre;
  String get albumsSearchQuery => _albumsSearchQuery;
  bool get isAlbumsGridView => _isAlbumsGridView;
  bool get isLoadingAlbums => _isLoadingAlbums;
  bool get hasLoadedAlbums => _hasLoadedAlbums;
  Failure? get albumsFailure => _albumsFailure;

  /// Returns whether [albumId] is currently in the user's saved albums.
  bool isAlbumSaved(String albumId) {
    if (_savedAlbumsPayload.albums.any((e) => e.album.id == albumId)) {
      return true;
    }
    return _overview.savedAlbums.any((a) => a.id == albumId);
  }

  /// Returns whether [trackId] is currently in the user's liked collection.
  bool isTrackLiked(String trackId) {
    if (_likedSongsPayload.tracks.any((t) => t.id == trackId)) return true;
    return _overview.likedTracks.any((t) => t.id == trackId);
  }

  /// Loads the authenticated user's private library from `GET /api/v1/library`.
  ///
  /// When no Bearer token is available, enters a clean [requiresAuth] state
  /// without firing unauthenticated requests (SRS BR-001).
  Future<void> loadLibrary({String? tab, String? sort, String? query}) async {
    final targetTab = tab ?? _selectedTab;
    final targetSort = sort ?? _selectedSort;
    final targetQuery = query ?? _searchQuery;

    _selectedTab = targetTab;
    _selectedSort = targetSort;
    _searchQuery = targetQuery;
    _isLoading = true;
    _sessionExpired = false;
    notifyListeners();

    try {
      final token = await readAccessToken?.call();
      if (token == null || token.isEmpty) {
        _requiresAuth = true;
        _failure = null;
        _overview = const LibraryOverviewPayload();
        _hasLoadedOnce = true;
        return;
      }

      _requiresAuth = false;
      _failure = null;
      _overview = await _repository.getLibraryOverview(
        accessToken: token,
        tab: targetTab,
        sort: targetSort,
        query: targetQuery,
      );
      _hasLoadedOnce = true;
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _requiresAuth = false;
      _failure = ErrorHandler.handle(e);
    } catch (e) {
      _failure = ErrorHandler.handle(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> selectTab(String tab) async {
    if (tab == _selectedTab && _hasLoadedOnce) return;
    await loadLibrary(tab: tab);
  }

  Future<void> selectSort(String sort) async {
    if (sort == _selectedSort && _hasLoadedOnce) return;
    await loadLibrary(sort: sort);
  }

  Future<void> setSearchQuery(String query) async {
    final trimmed = query.trim();
    if (trimmed == _searchQuery && _hasLoadedOnce) return;
    await loadLibrary(query: trimmed);
  }

  void setGridView(bool grid) {
    if (_isGridView == grid) return;
    _isGridView = grid;
    notifyListeners();
  }

  /// Immediately adds a newly created personal playlist to the cached library
  /// state so it appears in the user's Library & Playlists views right away
  /// (SRS FR-PL-01, FR-LIB-01).
  void registerCreatedPlaylist({
    required String id,
    required String title,
    String? artworkUrl,
    String visibility = 'private',
    int trackCount = 0,
    int totalDurationSeconds = 0,
    bool isAiGenerated = false,
    DateTime? createdAt,
  }) {
    final item = LibraryItemModel(
      id: id,
      title: title,
      subtitle: trackCount == 1 ? '1 track' : '$trackCount tracks',
      category: 'playlist',
      artworkUrl: artworkUrl,
      savedAt: (createdAt ?? DateTime.now()).toUtc(),
      trackCount: trackCount,
      totalDurationSeconds: totalDurationSeconds,
      isAiGenerated: isAiGenerated,
      visibility: visibility,
    );

    final alreadyExists = _overview.playlists.any((p) => p.id == id);
    final updatedPlaylists = <LibraryItemModel>[
      item,
      ..._overview.playlists.where((p) => p.id != id),
    ];

    final shouldIncludeInItems =
        (_selectedTab == 'all' || _selectedTab == 'playlists') &&
        (_searchQuery.isEmpty ||
            title.toLowerCase().contains(_searchQuery.toLowerCase()));
    final updatedItems = shouldIncludeInItems
        ? <LibraryItemModel>[item, ..._overview.items.where((i) => i.id != id)]
        : _overview.items;

    final updatedCounts = alreadyExists
        ? _overview.counts
        : LibraryCountsModel(
            playlists: _overview.counts.playlists + 1,
            likedTracks: _overview.counts.likedTracks,
            aiSyntheses: _overview.counts.aiSyntheses,
            savedAlbums: _overview.counts.savedAlbums,
            followedArtists: _overview.counts.followedArtists,
            recentActivity: _overview.counts.recentActivity,
            downloads: _overview.counts.downloads,
            totalSaved: _overview.counts.totalSaved + 1,
          );

    _overview = LibraryOverviewPayload(
      activeTab: _overview.activeTab,
      activeSort: _overview.activeSort,
      query: _overview.query,
      counts: updatedCounts,
      items: updatedItems,
      playlists: updatedPlaylists,
      likedTracks: _overview.likedTracks,
      aiSyntheses: _overview.aiSyntheses,
      savedAlbums: _overview.savedAlbums,
      followedArtists: _overview.followedArtists,
      recentActivity: _overview.recentActivity,
    );
    _requiresAuth = false;
    notifyListeners();
  }

  /// Clears all cached private library records immediately when the active
  /// account signs out or switches (SRS BR-001, BR-002).
  void clearForSignOut() {
    _overview = const LibraryOverviewPayload();
    _likedSongsPayload = const LikedSongsPayload();
    _savedAlbumsPayload = const SavedAlbumsPayload();
    _selectedTab = 'all';
    _selectedSort = 'recent';
    _searchQuery = '';
    _likedSort = 'recent';
    _likedFilter = 'all';
    _likedGenre = null;
    _likedSearchQuery = '';
    _isShuffleEnabled = false;
    _albumsSort = 'recent';
    _albumsGenre = null;
    _albumsSearchQuery = '';
    _requiresAuth = true;
    _sessionExpired = false;
    _failure = null;
    _likedFailure = null;
    _albumsFailure = null;
    _hasLoadedOnce = true;
    _hasLoadedLiked = true;
    _hasLoadedAlbums = true;
    notifyListeners();
  }

  /// Loads the authenticated user's Liked Songs vault from
  /// `GET /api/v1/library/liked` (SRS Screen 21, FR-LIB-01, FR-LIB-02).
  Future<void> loadLikedSongs({
    String? sort,
    String? filter,
    String? genre,
    bool clearGenre = false,
    String? query,
  }) async {
    final targetSort = sort ?? _likedSort;
    final targetFilter = filter ?? _likedFilter;
    final targetGenre = clearGenre ? null : (genre ?? _likedGenre);
    final targetQuery = query ?? _likedSearchQuery;

    _likedSort = targetSort;
    _likedFilter = targetFilter;
    _likedGenre = targetGenre;
    _likedSearchQuery = targetQuery;
    _isLoadingLiked = true;
    _sessionExpired = false;
    notifyListeners();

    try {
      final token = await readAccessToken?.call();
      if (token == null || token.isEmpty) {
        _requiresAuth = true;
        _likedFailure = null;
        _likedSongsPayload = const LikedSongsPayload();
        _hasLoadedLiked = true;
        return;
      }

      _requiresAuth = false;
      _likedFailure = null;
      _likedSongsPayload = await _repository.getLikedSongs(
        accessToken: token,
        sort: targetSort,
        filter: targetFilter,
        genre: targetGenre,
        query: targetQuery,
      );
      _hasLoadedLiked = true;
      _syncOverviewLikedCountsFromPayload();
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _requiresAuth = false;
      _likedFailure = ErrorHandler.handle(e);
    } catch (e) {
      _likedFailure = ErrorHandler.handle(e);
    } finally {
      _isLoadingLiked = false;
      notifyListeners();
    }
  }

  Future<void> selectLikedSort(String sort) async {
    if (sort == _likedSort && _hasLoadedLiked) return;
    await loadLikedSongs(sort: sort);
  }

  Future<void> selectLikedFilter(String filter, {String? genre}) async {
    final normalizedGenre = filter == 'genre' ? genre : null;
    if (filter == _likedFilter &&
        normalizedGenre == _likedGenre &&
        _hasLoadedLiked) {
      return;
    }
    await loadLikedSongs(
      filter: filter,
      genre: normalizedGenre,
      clearGenre: filter != 'genre',
    );
  }

  Future<void> setLikedSearchQuery(String query) async {
    final trimmed = query.trim();
    if (trimmed == _likedSearchQuery && _hasLoadedLiked) return;
    await loadLikedSongs(query: trimmed);
  }

  void toggleShuffle() {
    _isShuffleEnabled = !_isShuffleEnabled;
    notifyListeners();
  }

  /// Persists a newly liked track via `POST /api/v1/library/liked/<trackId>`
  /// and synchronizes both Liked Songs and the Main Library overview.
  Future<bool> addLikedTrack(String trackId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty || trackId.trim().isEmpty) {
      return false;
    }
    try {
      await _repository.likeTrack(trackId: trackId, accessToken: token);
      await loadLikedSongs();
      if (_hasLoadedOnce) {
        await loadLibrary();
      }
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _likedFailure = ErrorHandler.handle(e);
      notifyListeners();
      return false;
    } catch (e) {
      AppLogger.warning('Unable to add liked track: $e');
      return false;
    }
  }

  /// Removes a track from Liked Songs via `DELETE /api/v1/library/liked/<trackId>`
  /// with immediate optimistic update, rollback on failure, and synchronization
  /// with Main Library counts and track lists.
  Future<bool> removeLikedTrack(String trackId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty || trackId.trim().isEmpty) {
      return false;
    }

    final previousLiked = _likedSongsPayload;
    final previousOverview = _overview;
    final removedIndex = _likedSongsPayload.tracks.indexWhere(
      (t) => t.id == trackId,
    );
    final removedTrack = removedIndex >= 0
        ? _likedSongsPayload.tracks[removedIndex]
        : null;

    if (removedTrack != null) {
      final remaining = _likedSongsPayload.tracks
          .where((t) => t.id != trackId)
          .toList(growable: false);
      final nextTotal = (_likedSongsPayload.totalCount - 1).clamp(0, 1000000);
      final nextDuration =
          (_likedSongsPayload.totalDurationSeconds -
                  removedTrack.durationSeconds)
              .clamp(0, 100000000);
      final nextAi = removedTrack.isAiSynthesized
          ? (_likedSongsPayload.aiCount - 1).clamp(0, 1000000)
          : _likedSongsPayload.aiCount;
      _likedSongsPayload = _likedSongsPayload.copyWith(
        tracks: remaining,
        totalCount: nextTotal,
        filteredCount: remaining.length,
        totalDurationSeconds: nextDuration,
        aiCount: nextAi,
      );
      _applyOverviewTrackRemoval(trackId, removedTrack.isAiSynthesized);
      notifyListeners();
    }

    try {
      await _repository.unlikeTrack(trackId: trackId, accessToken: token);
      // Reconcile server-computed genre breakdown & Main Library overview.
      final fresh = await _repository.getLikedSongs(
        accessToken: token,
        sort: _likedSort,
        filter: _likedFilter,
        genre: _likedGenre,
        query: _likedSearchQuery,
      );
      _likedSongsPayload = fresh;
      _syncOverviewLikedCountsFromPayload();
      notifyListeners();
      if (_hasLoadedOnce) {
        await loadLibrary();
      }
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _likedSongsPayload = previousLiked;
      _overview = previousOverview;
      _sessionExpired = true;
      _likedFailure = ErrorHandler.handle(e);
      notifyListeners();
      return false;
    } catch (e) {
      _likedSongsPayload = previousLiked;
      _overview = previousOverview;
      AppLogger.warning('Unable to remove liked track: $e');
      notifyListeners();
      return false;
    }
  }

  /// Searches the live backend catalog for tracks that the user can add to
  /// their Liked Songs collection.
  Future<List<LibraryItemModel>> searchCatalogTracks(String query) async {
    final token = await readAccessToken?.call();
    return _repository.searchCatalogTracks(query: query, accessToken: token);
  }

  void _syncOverviewLikedCountsFromPayload() {
    if (!_hasLoadedOnce) return;
    final currentCounts = _overview.counts;
    final delta = _likedSongsPayload.totalCount - currentCounts.likedTracks;
    if (delta == 0) return;
    final nextTotalSaved = (currentCounts.totalSaved + delta).clamp(0, 1000000);
    _overview = LibraryOverviewPayload(
      activeTab: _overview.activeTab,
      activeSort: _overview.activeSort,
      query: _overview.query,
      counts: LibraryCountsModel(
        playlists: currentCounts.playlists,
        likedTracks: _likedSongsPayload.totalCount,
        aiSyntheses: currentCounts.aiSyntheses,
        savedAlbums: currentCounts.savedAlbums,
        followedArtists: currentCounts.followedArtists,
        recentActivity: currentCounts.recentActivity,
        downloads: currentCounts.downloads,
        totalSaved: nextTotalSaved,
      ),
      items: _overview.items,
      playlists: _overview.playlists,
      likedTracks: _overview.likedTracks,
      aiSyntheses: _overview.aiSyntheses,
      savedAlbums: _overview.savedAlbums,
      followedArtists: _overview.followedArtists,
      recentActivity: _overview.recentActivity,
    );
  }

  void _applyOverviewTrackRemoval(String trackId, bool wasAiSynthesized) {
    if (!_hasLoadedOnce) return;
    final currentCounts = _overview.counts;
    final nextLikedCount = (currentCounts.likedTracks - 1).clamp(0, 1000000);
    final nextTotalSaved = (currentCounts.totalSaved - 1).clamp(0, 1000000);
    final nextAiCount = wasAiSynthesized
        ? (currentCounts.aiSyntheses - 1).clamp(0, 1000000)
        : currentCounts.aiSyntheses;
    _overview = LibraryOverviewPayload(
      activeTab: _overview.activeTab,
      activeSort: _overview.activeSort,
      query: _overview.query,
      counts: LibraryCountsModel(
        playlists: currentCounts.playlists,
        likedTracks: nextLikedCount,
        aiSyntheses: nextAiCount,
        savedAlbums: currentCounts.savedAlbums,
        followedArtists: currentCounts.followedArtists,
        recentActivity: currentCounts.recentActivity,
        downloads: currentCounts.downloads,
        totalSaved: nextTotalSaved,
      ),
      items: _overview.items
          .where((item) => !(item.isPlayableTrack && item.id == trackId))
          .toList(growable: false),
      playlists: _overview.playlists,
      likedTracks: _overview.likedTracks
          .where((item) => item.id != trackId)
          .toList(growable: false),
      aiSyntheses: _overview.aiSyntheses
          .where((item) => !(item.isPlayableTrack && item.id == trackId))
          .toList(growable: false),
      savedAlbums: _overview.savedAlbums,
      followedArtists: _overview.followedArtists,
      recentActivity: _overview.recentActivity
          .map(
            (item) => item.id == trackId ? item.copyWith(isLiked: false) : item,
          )
          .toList(growable: false),
    );
  }

  /// Toggles like status for a track and refreshes both Main Library and
  /// Liked Songs state so all library screens stay synchronized.
  Future<bool?> toggleTrackLike(String trackId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return null;
    try {
      final liked = await _repository.toggleTrackLike(
        trackId: trackId,
        accessToken: token,
      );
      await loadLibrary();
      if (_hasLoadedLiked) {
        await loadLikedSongs();
      }
      return liked;
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
      notifyListeners();
      return null;
    } catch (e) {
      AppLogger.warning('Unable to toggle library track like: $e');
      return null;
    }
  }

  /// Loads the authenticated user's Saved Albums vault from
  /// `GET /api/v1/library/albums` (SRS FR-LIB-01, FR-ALB-01, BR-001, BR-002).
  Future<void> loadSavedAlbums({
    String? sort,
    String? genre,
    bool clearGenre = false,
    String? query,
  }) async {
    final targetSort = sort ?? _albumsSort;
    final targetGenre = clearGenre ? null : (genre ?? _albumsGenre);
    final targetQuery = query ?? _albumsSearchQuery;

    _albumsSort = targetSort;
    _albumsGenre = targetGenre;
    _albumsSearchQuery = targetQuery;
    _isLoadingAlbums = true;
    _sessionExpired = false;
    notifyListeners();

    try {
      final token = await readAccessToken?.call();
      if (token == null || token.isEmpty) {
        _requiresAuth = true;
        _albumsFailure = null;
        _savedAlbumsPayload = const SavedAlbumsPayload();
        _hasLoadedAlbums = true;
        return;
      }

      _requiresAuth = false;
      _albumsFailure = null;
      _savedAlbumsPayload = await _repository.getSavedAlbums(
        accessToken: token,
        sort: targetSort,
        genre: targetGenre,
        query: targetQuery,
      );
      _hasLoadedAlbums = true;
      _syncOverviewAlbumCountsFromPayload();
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _requiresAuth = false;
      _albumsFailure = ErrorHandler.handle(e);
    } catch (e) {
      _albumsFailure = ErrorHandler.handle(e);
    } finally {
      _isLoadingAlbums = false;
      notifyListeners();
    }
  }

  Future<void> selectAlbumsSort(String sort) async {
    if (sort == _albumsSort && _hasLoadedAlbums) return;
    await loadSavedAlbums(sort: sort);
  }

  Future<void> selectAlbumsGenre(String? genre) async {
    if (genre == _albumsGenre && _hasLoadedAlbums) return;
    await loadSavedAlbums(genre: genre, clearGenre: genre == null);
  }

  Future<void> setAlbumsSearchQuery(String query) async {
    final trimmed = query.trim();
    if (trimmed == _albumsSearchQuery && _hasLoadedAlbums) return;
    await loadSavedAlbums(query: trimmed);
  }

  void setAlbumsGridView(bool grid) {
    if (_isAlbumsGridView == grid) return;
    _isAlbumsGridView = grid;
    notifyListeners();
  }

  /// Idempotently saves a catalog album via `POST /api/v1/library/albums/<albumId>`
  /// and synchronizes both Saved Albums and Main Library.
  Future<bool> saveAlbum(String albumId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty || albumId.trim().isEmpty) {
      return false;
    }
    try {
      await _repository.saveAlbum(albumId: albumId, accessToken: token);
      await loadSavedAlbums();
      if (_hasLoadedOnce) {
        await loadLibrary();
      }
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _albumsFailure = ErrorHandler.handle(e);
      notifyListeners();
      return false;
    } catch (e) {
      AppLogger.warning('Unable to save album: $e');
      return false;
    }
  }

  /// Removes an album from Saved Albums via `DELETE /api/v1/library/albums/<albumId>`
  /// with immediate optimistic update, rollback on error, and synchronization
  /// with Main Library counts and lists.
  Future<bool> removeSavedAlbum(String albumId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty || albumId.trim().isEmpty) {
      return false;
    }

    final previousAlbums = _savedAlbumsPayload;
    final previousOverview = _overview;
    final removedIndex = _savedAlbumsPayload.albums.indexWhere(
      (e) => e.album.id == albumId,
    );
    final removedEntry = removedIndex >= 0
        ? _savedAlbumsPayload.albums[removedIndex]
        : null;

    if (removedEntry != null) {
      final remaining = _savedAlbumsPayload.albums
          .where((e) => e.album.id != albumId)
          .toList(growable: false);
      final nextTotal = (_savedAlbumsPayload.totalCount - 1).clamp(0, 1000000);
      final nextTracks =
          (_savedAlbumsPayload.totalTracks - removedEntry.resolvedTrackCount)
              .clamp(0, 1000000);
      _savedAlbumsPayload = _savedAlbumsPayload.copyWith(
        albums: remaining,
        totalCount: nextTotal,
        filteredCount: remaining.length,
        totalTracks: nextTracks,
      );
      _applyOverviewAlbumRemoval(albumId);
      notifyListeners();
    }

    try {
      await _repository.unsaveAlbum(albumId: albumId, accessToken: token);
      final fresh = await _repository.getSavedAlbums(
        accessToken: token,
        sort: _albumsSort,
        genre: _albumsGenre,
        query: _albumsSearchQuery,
      );
      _savedAlbumsPayload = fresh;
      _syncOverviewAlbumCountsFromPayload();
      notifyListeners();
      if (_hasLoadedOnce) {
        await loadLibrary();
      }
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _savedAlbumsPayload = previousAlbums;
      _overview = previousOverview;
      _sessionExpired = true;
      _albumsFailure = ErrorHandler.handle(e);
      notifyListeners();
      return false;
    } catch (e) {
      _savedAlbumsPayload = previousAlbums;
      _overview = previousOverview;
      AppLogger.warning('Unable to remove saved album: $e');
      notifyListeners();
      return false;
    }
  }

  /// Searches the live catalog for albums that can be saved to the user's
  /// personal library.
  Future<List<AlbumModel>> searchCatalogAlbums(String query) async {
    final token = await readAccessToken?.call();
    return _repository.searchCatalogAlbums(query: query, accessToken: token);
  }

  void _syncOverviewAlbumCountsFromPayload() {
    if (!_hasLoadedOnce) return;
    final currentCounts = _overview.counts;
    final delta = _savedAlbumsPayload.totalCount - currentCounts.savedAlbums;
    if (delta == 0) return;
    final nextTotalSaved = (currentCounts.totalSaved + delta).clamp(0, 1000000);
    _overview = LibraryOverviewPayload(
      activeTab: _overview.activeTab,
      activeSort: _overview.activeSort,
      query: _overview.query,
      counts: LibraryCountsModel(
        playlists: currentCounts.playlists,
        likedTracks: currentCounts.likedTracks,
        aiSyntheses: currentCounts.aiSyntheses,
        savedAlbums: _savedAlbumsPayload.totalCount,
        followedArtists: currentCounts.followedArtists,
        recentActivity: currentCounts.recentActivity,
        downloads: currentCounts.downloads,
        totalSaved: nextTotalSaved,
      ),
      items: _overview.items,
      playlists: _overview.playlists,
      likedTracks: _overview.likedTracks,
      aiSyntheses: _overview.aiSyntheses,
      savedAlbums: _overview.savedAlbums,
      followedArtists: _overview.followedArtists,
      recentActivity: _overview.recentActivity,
    );
  }

  void _applyOverviewAlbumRemoval(String albumId) {
    if (!_hasLoadedOnce) return;
    final currentCounts = _overview.counts;
    final nextAlbumsCount = (currentCounts.savedAlbums - 1).clamp(0, 1000000);
    final nextTotalSaved = (currentCounts.totalSaved - 1).clamp(0, 1000000);
    _overview = LibraryOverviewPayload(
      activeTab: _overview.activeTab,
      activeSort: _overview.activeSort,
      query: _overview.query,
      counts: LibraryCountsModel(
        playlists: currentCounts.playlists,
        likedTracks: currentCounts.likedTracks,
        aiSyntheses: currentCounts.aiSyntheses,
        savedAlbums: nextAlbumsCount,
        followedArtists: currentCounts.followedArtists,
        recentActivity: currentCounts.recentActivity,
        downloads: currentCounts.downloads,
        totalSaved: nextTotalSaved,
      ),
      items: _overview.items
          .where((item) => !(item.category == 'album' && item.id == albumId))
          .toList(growable: false),
      playlists: _overview.playlists,
      likedTracks: _overview.likedTracks,
      aiSyntheses: _overview.aiSyntheses,
      savedAlbums: _overview.savedAlbums
          .where((item) => item.id != albumId)
          .toList(growable: false),
      followedArtists: _overview.followedArtists,
      recentActivity: _overview.recentActivity,
    );
  }

  /// Toggles saved album state and refreshes both Main Library and Saved Albums
  /// so every library view stays synchronized.
  Future<bool?> toggleSavedAlbum(String albumId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return null;
    try {
      final saved = await _repository.toggleSavedAlbum(
        albumId: albumId,
        accessToken: token,
      );
      await loadLibrary();
      if (_hasLoadedAlbums) {
        await loadSavedAlbums();
      }
      return saved;
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
      notifyListeners();
      return null;
    } catch (e) {
      AppLogger.warning('Unable to toggle saved album: $e');
      return null;
    }
  }

  /// Toggles followed artist state and refreshes the personal library.
  Future<bool?> toggleFollowedArtist(String artistId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return null;
    try {
      final followed = await _repository.toggleFollowedArtist(
        artistId: artistId,
        accessToken: token,
      );
      await loadLibrary();
      return followed;
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
      notifyListeners();
      return null;
    } catch (e) {
      AppLogger.warning('Unable to toggle followed artist: $e');
      return null;
    }
  }

  /// Persists an explicit track play in MongoDB `listening_history`.
  Future<void> recordTrackPlay(String trackId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty || trackId.isEmpty) return;
    try {
      await _repository.recordPlay(trackId: trackId, accessToken: token);
    } catch (e) {
      AppLogger.warning('Unable to record library track play: $e');
    }
  }
}
