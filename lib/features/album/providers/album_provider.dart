import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../models/album_model.dart';
import '../repositories/album_repository.dart';

/// Result of an authenticated album or track mutation invoked from Album Details.
enum AlbumActionStatus { saved, removed, requiresAuth, sessionExpired, failed }

/// Manages state for the Cadence AI Album Details screen (SRS FR-ALB-01,
/// FR-LIB-01, FR-LIB-02, BR-001, BR-002).
class AlbumProvider extends ChangeNotifier {
  AlbumProvider({AlbumRepository? repository, this.readAccessToken})
    : _repository = repository ?? AlbumRepository();

  final AlbumRepository _repository;
  final Future<String?> Function()? readAccessToken;

  AlbumDetailsPayload? _details;
  String? _loadedAlbumId;
  bool _isLoading = false;
  bool _isSavingAlbum = false;
  bool _isShuffleEnabled = false;
  bool _notFound = false;
  bool _sessionExpired = false;
  Failure? _failure;

  AlbumDetailsPayload? get details => _details;
  AlbumModel? get album => _details?.album;
  AlbumArtistInfo? get artist => _details?.artist;
  List<AlbumTrackItem> get tracks =>
      _details?.tracks ?? const <AlbumTrackItem>[];
  bool get isSaved => _details?.isSaved ?? false;
  String? get loadedAlbumId => _loadedAlbumId;
  bool get isLoading => _isLoading;
  bool get isSavingAlbum => _isSavingAlbum;
  bool get isShuffleEnabled => _isShuffleEnabled;
  bool get notFound => _notFound;
  bool get sessionExpired => _sessionExpired;
  Failure? get failure => _failure;

  /// Loads album metadata, artist info, tracklist, and optional user save/like
  /// state from `GET /api/v1/albums/<albumId>`.
  Future<void> loadAlbum(String albumId) async {
    final trimmed = albumId.trim();
    if (trimmed.isEmpty) {
      _details = null;
      _loadedAlbumId = null;
      _notFound = true;
      _failure = null;
      notifyListeners();
      return;
    }

    _loadedAlbumId = trimmed;
    _isLoading = true;
    _notFound = false;
    _sessionExpired = false;
    _failure = null;
    notifyListeners();

    try {
      final token = await readAccessToken?.call();
      final payload = await _repository.getAlbumDetails(
        trimmed,
        accessToken: token,
      );
      if (payload == null) {
        _details = null;
        _notFound = true;
      } else {
        _details = payload;
      }
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
    } on NetworkException catch (e) {
      if (e.statusCode == 404) {
        _details = null;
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

  /// Toggles saved-album state for the active album via `/api/v1/library/albums/<id>`.
  Future<AlbumActionStatus> toggleSaveAlbum() async {
    final current = _details;
    if (current == null || _isSavingAlbum) return AlbumActionStatus.failed;

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) {
      return AlbumActionStatus.requiresAuth;
    }

    final targetSaved = !current.isSaved;
    _isSavingAlbum = true;
    _details = current.copyWith(isSaved: targetSaved);
    notifyListeners();

    try {
      if (targetSaved) {
        await _repository.saveAlbum(
          albumId: current.album.id,
          accessToken: token,
        );
        return AlbumActionStatus.saved;
      } else {
        await _repository.unsaveAlbum(
          albumId: current.album.id,
          accessToken: token,
        );
        return AlbumActionStatus.removed;
      }
    } on UnauthorizedNetworkException catch (e) {
      _details = current;
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
      return AlbumActionStatus.sessionExpired;
    } catch (e) {
      _details = current;
      AppLogger.warning('Unable to toggle album save: $e');
      return AlbumActionStatus.failed;
    } finally {
      _isSavingAlbum = false;
      notifyListeners();
    }
  }

  /// Toggles liked status for a track inside the album with optimistic update
  /// and rollback on error.
  Future<AlbumActionStatus> toggleTrackLike(String trackId) async {
    final current = _details;
    if (current == null || trackId.trim().isEmpty) {
      return AlbumActionStatus.failed;
    }

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) {
      return AlbumActionStatus.requiresAuth;
    }

    final idx = current.tracks.indexWhere((t) => t.track.id == trackId);
    if (idx < 0) return AlbumActionStatus.failed;

    final targetLiked = !current.tracks[idx].isLiked;
    final optimisticTracks = List<AlbumTrackItem>.of(current.tracks);
    optimisticTracks[idx] = optimisticTracks[idx].copyWith(
      isLiked: targetLiked,
    );
    _details = current.copyWith(tracks: optimisticTracks);
    notifyListeners();

    try {
      final serverLiked = await _repository.toggleTrackLike(
        trackId: trackId,
        accessToken: token,
      );
      if (serverLiked != targetLiked && _details != null) {
        final reconciled = List<AlbumTrackItem>.of(_details!.tracks);
        final currentIdx = reconciled.indexWhere((t) => t.track.id == trackId);
        if (currentIdx >= 0) {
          reconciled[currentIdx] = reconciled[currentIdx].copyWith(
            isLiked: serverLiked,
          );
          _details = _details!.copyWith(tracks: reconciled);
          notifyListeners();
        }
      }
      return serverLiked ? AlbumActionStatus.saved : AlbumActionStatus.removed;
    } on UnauthorizedNetworkException catch (e) {
      _details = current;
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
      notifyListeners();
      return AlbumActionStatus.sessionExpired;
    } catch (e) {
      _details = current;
      AppLogger.warning('Unable to toggle album track like: $e');
      notifyListeners();
      return AlbumActionStatus.failed;
    }
  }

  /// Persists an explicit track play in MongoDB `listening_history` when signed in.
  Future<void> recordTrackPlay(String trackId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty || trackId.trim().isEmpty) return;
    try {
      await _repository.recordPlay(trackId: trackId, accessToken: token);
    } catch (e) {
      AppLogger.warning('Unable to record album track play: $e');
    }
  }
}
