import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../../local_music/providers/local_music_provider.dart';
import '../models/playlist_model.dart';
import '../repositories/playlist_repository.dart';

/// Manages Playlists Hub state: user & curated playlists, featured highlight,
/// filtering, sorting, search, grid/list layout, owner deletion, and on-device
/// local track associations (local songs are never uploaded to MongoDB Atlas).
class PlaylistProvider extends ChangeNotifier {
  PlaylistProvider({
    PlaylistRepository? repository,
    this.readAccessToken,
    LocalMusicProvider? localMusicProvider,
  }) : _repository = repository ?? PlaylistRepository() {
    _localMusicProvider = localMusicProvider;
  }

  final PlaylistRepository _repository;
  final Future<String?> Function()? readAccessToken;
  LocalMusicProvider? _localMusicProvider;

  /// Attaches the app-level [LocalMusicProvider] so local songs can be added
  /// to and played inside playlists strictly on-device.
  void attachLocalMusicProvider(LocalMusicProvider provider) {
    _localMusicProvider = provider;
  }

  List<PlaylistModel> _playlists = const <PlaylistModel>[];
  PlaylistModel? _featuredPlaylist;
  PlaylistModel? _selectedPlaylist;
  PlaylistDetailsPayload? _selectedDetails;
  String? _loadedPlaylistId;
  PlaylistsHubCounts _counts = const PlaylistsHubCounts();
  PlaylistsFilter _activeFilter = PlaylistsFilter.all;
  PlaylistsSort _activeSort = PlaylistsSort.recent;
  String _searchQuery = '';
  bool _isGridView = true;
  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _isCreating = false;
  bool _isUploadingCover = false;
  bool _isLoadingDetails = false;
  bool _isMutatingDetails = false;
  bool _hasLoaded = false;
  bool _isAuthenticated = false;
  bool _isSessionExpired = false;
  bool _isDetailsSessionExpired = false;
  bool _isDetailsForbidden = false;
  bool _isDetailsNotFound = false;
  String? _errorMessage;
  String? _detailsErrorMessage;
  final Set<String> _deletingPlaylistIds = <String>{};
  final Set<String> _pendingTrackIds = <String>{};
  int _requestToken = 0;
  int _detailsRequestToken = 0;

  List<PlaylistModel> get playlists => List.unmodifiable(_playlists);
  PlaylistModel? get featuredPlaylist => _featuredPlaylist;
  PlaylistModel? get selectedPlaylist => _selectedPlaylist;
  PlaylistDetailsPayload? get selectedDetails => _selectedDetails;
  List<PlaylistTrackItem> get selectedTracks => List.unmodifiable(
    _selectedDetails?.tracks ?? const <PlaylistTrackItem>[],
  );
  String? get loadedPlaylistId => _loadedPlaylistId;
  bool get canEditSelected => _selectedDetails?.canEdit ?? false;
  PlaylistsHubCounts get counts => _counts;
  PlaylistsFilter get activeFilter => _activeFilter;
  PlaylistsSort get activeSort => _activeSort;
  String get searchQuery => _searchQuery;
  bool get isGridView => _isGridView;
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isCreating => _isCreating;
  bool get isUploadingCover => _isUploadingCover;
  bool get isLoadingDetails => _isLoadingDetails;
  bool get isMutatingDetails => _isMutatingDetails;
  bool get hasLoaded => _hasLoaded;
  bool get isAuthenticated => _isAuthenticated;
  bool get isSessionExpired => _isSessionExpired;
  bool get isDetailsSessionExpired => _isDetailsSessionExpired;
  bool get isDetailsForbidden => _isDetailsForbidden;
  bool get isDetailsNotFound => _isDetailsNotFound;
  String? get errorMessage => _errorMessage;
  String? get detailsErrorMessage => _detailsErrorMessage;

  bool isDeleting(String playlistId) =>
      _deletingPlaylistIds.contains(playlistId);

  bool isTrackPending(String trackId) => _pendingTrackIds.contains(trackId);

  bool get hasActiveFilters =>
      _activeFilter != PlaylistsFilter.all || _searchQuery.trim().isNotEmpty;

  /// Loads the Playlists Hub from the Dart backend.
  Future<void> loadPlaylists({bool refresh = false}) async {
    final token = ++_requestToken;
    _errorMessage = null;
    _isSessionExpired = false;
    if (refresh && _hasLoaded) {
      _isRefreshing = true;
    } else {
      _isLoading = true;
    }
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      final payload = await _repository.fetchPlaylistsHub(
        filter: _activeFilter,
        sort: _activeSort,
        query: _searchQuery,
        accessToken: accessToken,
      );
      if (token != _requestToken) return;

      _playlists = payload.playlists;
      _featuredPlaylist = payload.featured;
      _counts = payload.counts;
      _isAuthenticated = payload.isAuthenticated;
      _hasLoaded = true;
      _errorMessage = null;
      _isSessionExpired = false;
    } on UnauthorizedNetworkException catch (e) {
      if (token != _requestToken) return;
      _isSessionExpired = true;
      _errorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _requestToken) return;
      _errorMessage = e.message;
    } catch (_) {
      if (token != _requestToken) return;
      _errorMessage = 'Unable to load playlists right now. Please try again.';
    } finally {
      if (token == _requestToken) {
        _isLoading = false;
        _isRefreshing = false;
        notifyListeners();
      }
    }
  }

  /// Switches the active category filter and fetches matching playlists.
  Future<void> selectFilter(PlaylistsFilter filter) async {
    if (_activeFilter == filter && _hasLoaded) return;
    _activeFilter = filter;
    await loadPlaylists(refresh: _hasLoaded);
  }

  /// Switches the active sort order and fetches sorted playlists.
  Future<void> selectSort(PlaylistsSort sort) async {
    if (_activeSort == sort && _hasLoaded) return;
    _activeSort = sort;
    await loadPlaylists(refresh: _hasLoaded);
  }

  /// Updates the search filter query and reloads results from the backend.
  Future<void> setSearchQuery(String query) async {
    final normalized = query.trim();
    if (_searchQuery == normalized && _hasLoaded) return;
    _searchQuery = normalized;
    await loadPlaylists(refresh: _hasLoaded);
  }

  /// Resets active category filter and search query back to defaults.
  Future<void> clearFilters() async {
    _activeFilter = PlaylistsFilter.all;
    _searchQuery = '';
    await loadPlaylists(refresh: _hasLoaded);
  }

  /// Toggles between 2-column grid view and list view.
  void setGridView(bool grid) {
    if (_isGridView == grid) return;
    _isGridView = grid;
    notifyListeners();
  }

  /// Creates a new personal playlist via the Dart backend (optionally uploading
  /// custom cover artwork bytes to MongoDB GridFS first) and immediately adds
  /// it to the local playlist list so the UI updates without waiting for a
  /// separate reload.
  Future<PlaylistModel?> createPlaylist({
    required String name,
    String? description,
    String visibility = 'private',
    String? artworkUrl,
    String? artworkMediaId,
    Uint8List? coverBytes,
    String? coverFileName,
    String? coverMimeType,
    List<String> trackIds = const <String>[],
    bool isAiGenerated = false,
  }) async {
    if (_isCreating) return null;

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isSessionExpired = true;
      _errorMessage = 'Sign in to create and save personal playlists.';
      notifyListeners();
      return null;
    }

    _isCreating = true;
    _isUploadingCover = false;
    _isSessionExpired = false;
    _errorMessage = null;
    notifyListeners();

    try {
      var resolvedArtworkUrl = artworkUrl?.trim();
      var resolvedMediaId = artworkMediaId?.trim();

      if (coverBytes != null && coverBytes.isNotEmpty) {
        _isUploadingCover = true;
        notifyListeners();
        final upload = await _repository.uploadPlaylistCover(
          fileName: (coverFileName?.trim().isNotEmpty ?? false)
              ? coverFileName!.trim()
              : 'playlist_cover.png',
          mimeType: (coverMimeType?.trim().isNotEmpty ?? false)
              ? coverMimeType!.trim()
              : 'image/png',
          bytes: coverBytes,
          accessToken: accessToken,
        );
        resolvedMediaId = upload.mediaId;
        resolvedArtworkUrl = upload.url;
        _isUploadingCover = false;
        notifyListeners();
      }

      final created = await _repository.createPlaylist(
        name: name.trim(),
        description: description?.trim(),
        visibility: visibility,
        trackIds: trackIds,
        artworkUrl: (resolvedArtworkUrl?.isNotEmpty ?? false)
            ? resolvedArtworkUrl
            : null,
        artworkMediaId: (resolvedMediaId?.isNotEmpty ?? false)
            ? resolvedMediaId
            : null,
        isAiGenerated: isAiGenerated,
        accessToken: accessToken,
      );

      _isAuthenticated = true;
      _selectedPlaylist = created;
      _counts = PlaylistsHubCounts(
        all: _counts.all + 1,
        owned: _counts.owned + 1,
        ai: _counts.ai + (created.isAiGenerated ? 1 : 0),
        curated: _counts.curated,
      );

      final matchesFilter =
          _activeFilter == PlaylistsFilter.all ||
          _activeFilter == PlaylistsFilter.owned ||
          (_activeFilter == PlaylistsFilter.ai && created.isAiGenerated);
      final matchesSearch =
          _searchQuery.isEmpty ||
          created.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          (created.description?.toLowerCase().contains(
                _searchQuery.toLowerCase(),
              ) ??
              false);

      if (matchesFilter && matchesSearch) {
        _playlists = <PlaylistModel>[
          created,
          ..._playlists.where((p) => p.id != created.id),
        ];
      }
      _featuredPlaylist ??= created;
      _errorMessage = null;
      return created;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage = 'Could not create playlist right now. Please try again.';
      return null;
    } finally {
      _isUploadingCover = false;
      _isCreating = false;
      notifyListeners();
    }
  }

  /// Deletes an owned playlist via the Dart backend and synchronizes local state.
  ///
  /// Returns `true` when deleted successfully; on error sets [errorMessage] and
  /// returns `false`.
  Future<bool> deletePlaylist(String playlistId) async {
    if (_deletingPlaylistIds.contains(playlistId)) return false;

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isSessionExpired = true;
      _errorMessage = 'Sign in to manage your personal playlists.';
      notifyListeners();
      return false;
    }

    _deletingPlaylistIds.add(playlistId);
    _errorMessage = null;
    notifyListeners();

    try {
      await _repository.deletePlaylist(
        playlistId: playlistId,
        accessToken: accessToken,
      );
      _playlists = _playlists
          .where((playlist) => playlist.id != playlistId)
          .toList(growable: false);
      if (_featuredPlaylist?.id == playlistId) {
        _featuredPlaylist = null;
      }
      _deletingPlaylistIds.remove(playlistId);
      notifyListeners();
      // Refresh canonical counts & featured highlight from backend.
      await loadPlaylists(refresh: true);
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      return false;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Could not delete playlist. Please try again.';
      return false;
    } finally {
      if (_deletingPlaylistIds.remove(playlistId)) {
        notifyListeners();
      }
    }
  }

  /// Clears user-scoped state when signing out and resets filter back to All.
  void clearForSignOut() {
    _requestToken++;
    _detailsRequestToken++;
    _playlists = const <PlaylistModel>[];
    _featuredPlaylist = null;
    _selectedPlaylist = null;
    _selectedDetails = null;
    _loadedPlaylistId = null;
    _counts = const PlaylistsHubCounts();
    _activeFilter = PlaylistsFilter.all;
    _searchQuery = '';
    _isAuthenticated = false;
    _isSessionExpired = false;
    _isDetailsSessionExpired = false;
    _isDetailsForbidden = false;
    _isDetailsNotFound = false;
    _errorMessage = null;
    _detailsErrorMessage = null;
    _hasLoaded = false;
    _isLoading = false;
    _isRefreshing = false;
    _isLoadingDetails = false;
    _isMutatingDetails = false;
    _deletingPlaylistIds.clear();
    _pendingTrackIds.clear();
    notifyListeners();
  }

  /// Loads a single playlist with its ordered tracks (`GET /api/v1/playlists/<playlistId>`).
  Future<void> loadPlaylistDetails(
    String playlistId, {
    bool refresh = false,
  }) async {
    final normalizedId = playlistId.trim();
    if (normalizedId.isEmpty) {
      _isDetailsNotFound = true;
      _detailsErrorMessage = 'Playlist ID is missing.';
      notifyListeners();
      return;
    }

    final token = ++_detailsRequestToken;
    if (!refresh || _loadedPlaylistId != normalizedId) {
      _isLoadingDetails = true;
    }
    _detailsErrorMessage = null;
    _isDetailsSessionExpired = false;
    _isDetailsForbidden = false;
    _isDetailsNotFound = false;
    notifyListeners();

    final localMusic = _localMusicProvider;
    if (localMusic != null && localMusic.isLocalPlaylistId(normalizedId)) {
      final localDetails = localMusic.buildLocalPlaylistDetails(normalizedId);
      if (localDetails != null) {
        _applyDetailsPayload(localDetails);
      } else {
        _isDetailsNotFound = true;
        _detailsErrorMessage = 'Local playlist not found.';
      }
      _isLoadingDetails = false;
      notifyListeners();
      return;
    }

    try {
      final accessToken = await _readTokenSafely();
      final payload = await _repository.fetchPlaylistDetails(
        normalizedId,
        accessToken: accessToken,
      );
      if (token != _detailsRequestToken) return;
      _applyDetailsPayload(_mergeLocalTracksIntoDetails(payload));
    } on UnauthorizedNetworkException catch (e) {
      if (token != _detailsRequestToken) return;
      _isDetailsSessionExpired = true;
      _detailsErrorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _detailsRequestToken) return;
      if (e.statusCode == 403) {
        _isDetailsForbidden = true;
      } else if (e.statusCode == 404) {
        _isDetailsNotFound = true;
      }
      _detailsErrorMessage = e.message;
    } catch (_) {
      if (token != _detailsRequestToken) return;
      _detailsErrorMessage = 'Unable to load playlist right now.';
    } finally {
      if (token == _detailsRequestToken) {
        _isLoadingDetails = false;
        notifyListeners();
      }
    }
  }

  /// Updates the currently loaded playlist's metadata or track order
  /// (`PATCH /api/v1/playlists/<playlistId>`).
  Future<PlaylistModel?> updateSelectedPlaylist({
    String? name,
    bool includeDescription = false,
    String? description,
    String? visibility,
    bool includeArtworkUrl = false,
    String? artworkUrl,
    List<String>? trackIds,
  }) async {
    final current = _selectedDetails?.playlist;
    if (current == null || _isMutatingDetails) return null;

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isDetailsSessionExpired = true;
      _detailsErrorMessage = 'Sign in to edit your playlist.';
      notifyListeners();
      return null;
    }

    _isMutatingDetails = true;
    _detailsErrorMessage = null;
    notifyListeners();

    try {
      final updated = await _repository.updatePlaylist(
        playlistId: current.id,
        name: name,
        includeDescription: includeDescription,
        description: description,
        visibility: visibility,
        includeArtworkUrl: includeArtworkUrl,
        artworkUrl: artworkUrl,
        trackIds: trackIds,
        accessToken: accessToken,
      );
      _applyDetailsPayload(updated);
      return updated.playlist;
    } on UnauthorizedNetworkException catch (e) {
      _isDetailsSessionExpired = true;
      _detailsErrorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _detailsErrorMessage = e.message;
      return null;
    } catch (_) {
      _detailsErrorMessage = 'Could not update playlist. Please try again.';
      return null;
    } finally {
      _isMutatingDetails = false;
      notifyListeners();
    }
  }

  /// Adds a canonical catalogue track to any owned playlist by [playlistId]
  /// (`POST /api/v1/playlists/<playlistId>/tracks`) and keeps cached playlist
  /// summaries and open details synchronized.
  Future<bool> addTrackToPlaylist({
    required String playlistId,
    required String trackId,
  }) async {
    final normalizedPlaylistId = playlistId.trim();
    final normalizedTrackId = trackId.trim();
    if (normalizedPlaylistId.isEmpty ||
        normalizedTrackId.isEmpty ||
        _pendingTrackIds.contains(normalizedTrackId)) {
      return false;
    }

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isSessionExpired = true;
      _errorMessage = 'Sign in to add tracks to your playlists.';
      notifyListeners();
      return false;
    }

    _pendingTrackIds.add(normalizedTrackId);
    _errorMessage = null;
    notifyListeners();

    try {
      final updated = await _repository.addTrackToPlaylist(
        playlistId: normalizedPlaylistId,
        trackId: normalizedTrackId,
        accessToken: accessToken,
      );
      if (_loadedPlaylistId == normalizedPlaylistId) {
        _applyDetailsPayload(updated);
      } else {
        final idx = _playlists.indexWhere((p) => p.id == updated.playlist.id);
        if (idx != -1) {
          final copy = List<PlaylistModel>.from(_playlists);
          copy[idx] = updated.playlist;
          _playlists = copy;
        }
        if (_featuredPlaylist?.id == updated.playlist.id) {
          _featuredPlaylist = updated.playlist;
        }
      }
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _errorMessage = e.message;
      return false;
    } on NetworkException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Could not add track to playlist right now.';
      return false;
    } finally {
      _pendingTrackIds.remove(normalizedTrackId);
      notifyListeners();
    }
  }

  /// Adds a canonical catalogue track to the active playlist.
  Future<bool> addTrackToSelectedPlaylist(String trackId) async {
    final current = _selectedDetails?.playlist;
    if (current == null || _pendingTrackIds.contains(trackId)) return false;

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isDetailsSessionExpired = true;
      _detailsErrorMessage = 'Sign in to modify your playlist.';
      notifyListeners();
      return false;
    }

    _pendingTrackIds.add(trackId);
    _detailsErrorMessage = null;
    notifyListeners();

    try {
      final updated = await _repository.addTrackToPlaylist(
        playlistId: current.id,
        trackId: trackId,
        accessToken: accessToken,
      );
      _applyDetailsPayload(updated);
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isDetailsSessionExpired = true;
      _detailsErrorMessage = e.message;
      return false;
    } on NetworkException catch (e) {
      _detailsErrorMessage = e.message;
      return false;
    } catch (_) {
      _detailsErrorMessage = 'Could not add track to playlist.';
      return false;
    } finally {
      _pendingTrackIds.remove(trackId);
      notifyListeners();
    }
  }

  /// Attaches a device-local track to [playlistId] strictly in on-device
  /// persistence (never uploaded to MongoDB Atlas).
  Future<bool> addLocalTrackToPlaylist({
    required String playlistId,
    required String localTrackId,
  }) async {
    final localMusic = _localMusicProvider;
    if (localMusic == null) {
      _errorMessage = 'Local music storage is unavailable.';
      notifyListeners();
      return false;
    }
    final ok = await localMusic.addLocalTrackToPlaylist(
      playlistId: playlistId.trim(),
      localTrackId: localTrackId.trim(),
    );
    if (ok && _loadedPlaylistId == playlistId.trim()) {
      if (localMusic.isLocalPlaylistId(playlistId.trim())) {
        final localDetails = localMusic.buildLocalPlaylistDetails(
          playlistId.trim(),
        );
        if (localDetails != null) {
          _applyDetailsPayload(localDetails);
        }
      } else if (_selectedDetails != null) {
        _applyDetailsPayload(_mergeLocalTracksIntoDetails(_selectedDetails!));
      }
      notifyListeners();
    }
    return ok;
  }

  /// Removes a track from the active playlist.
  Future<bool> removeTrackFromSelectedPlaylist(String trackId) async {
    final current = _selectedDetails?.playlist;
    if (current == null || _pendingTrackIds.contains(trackId)) return false;

    final localMusic = _localMusicProvider;
    final matchingTrack = _selectedDetails?.tracks
        .where((t) => t.id == trackId)
        .firstOrNull;
    if (matchingTrack?.isLocal == true && localMusic != null) {
      final removed = await localMusic.removeLocalTrackFromPlaylist(
        playlistId: current.id,
        localTrackId: trackId,
      );
      if (removed && _selectedDetails != null) {
        final remaining = _selectedDetails!.tracks
            .where((t) => t.id != trackId)
            .toList(growable: false);
        final updatedDuration = remaining.fold<int>(
          0,
          (sum, t) => sum + t.durationSeconds,
        );
        _selectedDetails = _selectedDetails!.copyWith(
          tracks: remaining,
          totalDurationSeconds: updatedDuration,
        );
        notifyListeners();
      }
      return removed;
    }

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isDetailsSessionExpired = true;
      _detailsErrorMessage = 'Sign in to modify your playlist.';
      notifyListeners();
      return false;
    }

    _pendingTrackIds.add(trackId);
    _detailsErrorMessage = null;
    notifyListeners();

    try {
      final updated = await _repository.removeTrackFromPlaylist(
        playlistId: current.id,
        trackId: trackId,
        accessToken: accessToken,
      );
      _applyDetailsPayload(updated);
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isDetailsSessionExpired = true;
      _detailsErrorMessage = e.message;
      return false;
    } on NetworkException catch (e) {
      _detailsErrorMessage = e.message;
      return false;
    } catch (_) {
      _detailsErrorMessage = 'Could not remove track from playlist.';
      return false;
    } finally {
      _pendingTrackIds.remove(trackId);
      notifyListeners();
    }
  }

  /// Reorders a track inside an owned playlist optimistically and persists the
  /// updated `trackIds` sequence to MongoDB via `PATCH /api/v1/playlists/<id>`.
  Future<bool> moveTrackInSelectedPlaylist(int fromIndex, int toIndex) async {
    final details = _selectedDetails;
    if (details == null || !details.canEdit) return false;
    final tracks = List<PlaylistTrackItem>.from(details.tracks);
    if (fromIndex < 0 ||
        fromIndex >= tracks.length ||
        toIndex < 0 ||
        toIndex >= tracks.length ||
        fromIndex == toIndex) {
      return false;
    }

    final previous = details;
    final moved = tracks.removeAt(fromIndex);
    tracks.insert(toIndex, moved);
    _selectedDetails = details.copyWith(tracks: tracks);
    notifyListeners();

    final result = await updateSelectedPlaylist(
      trackIds: tracks.map((t) => t.id).toList(growable: false),
    );
    if (result == null) {
      _selectedDetails = previous;
      notifyListeners();
      return false;
    }
    return true;
  }

  /// Toggles like status for a track inside the active playlist.
  Future<bool?> toggleTrackLikeInSelectedPlaylist(String trackId) async {
    final details = _selectedDetails;
    if (details == null) return null;

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      return null;
    }

    final index = details.tracks.indexWhere((t) => t.id == trackId);
    if (index == -1) return null;

    final previous = details.tracks[index];
    final optimistic = previous.copyWith(isLiked: !previous.isLiked);
    final updatedTracks = List<PlaylistTrackItem>.from(details.tracks)
      ..[index] = optimistic;
    _selectedDetails = details.copyWith(tracks: updatedTracks);
    notifyListeners();

    try {
      final serverLiked = await _repository.toggleTrackLike(
        trackId: trackId,
        accessToken: accessToken,
      );
      final synced = List<PlaylistTrackItem>.from(
        _selectedDetails?.tracks ?? updatedTracks,
      );
      final idx = synced.indexWhere((t) => t.id == trackId);
      if (idx != -1) {
        synced[idx] = synced[idx].copyWith(isLiked: serverLiked);
        _selectedDetails = _selectedDetails?.copyWith(tracks: synced);
        notifyListeners();
      }
      return serverLiked;
    } catch (_) {
      final reverted = List<PlaylistTrackItem>.from(
        _selectedDetails?.tracks ?? updatedTracks,
      );
      final idx = reverted.indexWhere((t) => t.id == trackId);
      if (idx != -1) {
        reverted[idx] = previous;
        _selectedDetails = _selectedDetails?.copyWith(tracks: reverted);
        notifyListeners();
      }
      return null;
    }
  }

  /// Searches canonical catalogue tracks to add to the active playlist.
  Future<List<PlaylistTrackItem>> searchTracksToAdd(String query) async {
    final accessToken = await _readTokenSafely();
    return _repository.searchCatalogTracks(
      query: query,
      accessToken: accessToken,
    );
  }

  /// Best-effort listening history persistence when signed in.
  Future<void> recordTrackPlay(String trackId) async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) return;
    try {
      await _repository.recordTrackPlay(
        trackId: trackId,
        accessToken: accessToken,
      );
    } catch (_) {
      // Listening history recording must never interrupt audio playback.
    }
  }

  /// Loads a single playlist by ID (backward-compatible entry point).
  Future<void> loadPlaylist(String playlistId) {
    return loadPlaylistDetails(playlistId);
  }

  PlaylistDetailsPayload _mergeLocalTracksIntoDetails(
    PlaylistDetailsPayload payload,
  ) {
    final localMusic = _localMusicProvider;
    if (localMusic == null) return payload;
    final localItems = localMusic.localPlaylistTrackItems(payload.playlist.id);
    if (localItems.isEmpty) return payload;

    final existingIds = payload.tracks.map((t) => t.id).toSet();
    final appended = localItems
        .where((item) => !existingIds.contains(item.id))
        .toList(growable: false);
    if (appended.isEmpty) return payload;

    final mergedTracks = <PlaylistTrackItem>[...payload.tracks, ...appended];
    final extraSeconds = appended.fold<int>(
      0,
      (sum, item) => sum + item.durationSeconds,
    );
    return payload.copyWith(
      tracks: mergedTracks,
      totalDurationSeconds: payload.totalDurationSeconds + extraSeconds,
    );
  }

  void _applyDetailsPayload(PlaylistDetailsPayload payload) {
    _selectedDetails = payload;
    _selectedPlaylist = payload.playlist;
    _loadedPlaylistId = payload.playlist.id;
    _detailsErrorMessage = null;
    _isDetailsSessionExpired = false;
    _isDetailsForbidden = false;
    _isDetailsNotFound = false;

    // Keep hub list & featured highlight synchronized with updated metadata.
    final idx = _playlists.indexWhere((p) => p.id == payload.playlist.id);
    if (idx != -1) {
      final copy = List<PlaylistModel>.from(_playlists);
      copy[idx] = payload.playlist;
      _playlists = copy;
    }
    if (_featuredPlaylist?.id == payload.playlist.id) {
      _featuredPlaylist = payload.playlist;
    }
  }

  Future<String?> _readTokenSafely() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }
}
