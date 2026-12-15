import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/social_sync_model.dart';
import '../repositories/social_sync_repository.dart';

/// `ChangeNotifier` state provider managing private-by-default Social Sonic
/// Sync sessions, invite-code joining, host playback synchronization, and real
/// personal Sonic Summary (SRS Screen 41, §2.3, §12.4).
class SocialSyncProvider extends ChangeNotifier {
  SocialSyncProvider({SocialSyncRepository? repository, this.readAccessToken})
    : _repository = repository ?? SocialSyncRepository();

  final SocialSyncRepository _repository;
  final Future<String?> Function()? readAccessToken;

  List<SyncSessionModel> _activeSessions = const <SyncSessionModel>[];
  PersonalSonicSummaryModel _sonicSummary = const PersonalSonicSummaryModel();
  List<SyncablePlaylistModel> _playlists = const <SyncablePlaylistModel>[];

  bool _isLoading = false;
  bool _isMutating = false;
  bool _hasLoadedOnce = false;
  bool _isUnauthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  bool _isDisposed = false;
  int _requestToken = 0;

  List<SyncSessionModel> get activeSessions => _activeSessions;
  SyncSessionModel? get primarySession =>
      _activeSessions.isNotEmpty ? _activeSessions.first : null;
  PersonalSonicSummaryModel get sonicSummary => _sonicSummary;
  List<SyncablePlaylistModel> get playlists => _playlists;
  bool get isLoading => _isLoading;
  bool get isMutating => _isMutating;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isUnauthenticated => _isUnauthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;

  Future<String?> _getToken() async {
    final reader = readAccessToken;
    if (reader == null) return null;
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  Future<void> loadOverview({bool silent = false}) async {
    final tokenId = ++_requestToken;
    final token = await _getToken();
    if (tokenId != _requestToken || _isDisposed) return;

    if (token == null || token.trim().isEmpty) {
      _activeSessions = const <SyncSessionModel>[];
      _playlists = const <SyncablePlaylistModel>[];
      _isUnauthenticated = true;
      _isSessionExpired = false;
      _hasLoadedOnce = true;
      _isLoading = false;
      _errorMessage = null;
      _safeNotify();
      return;
    }

    if (!silent) _isLoading = true;
    _isUnauthenticated = false;
    _isSessionExpired = false;
    _errorMessage = null;
    _safeNotify();

    try {
      final overview = await _repository.getOverview(accessToken: token);
      if (tokenId != _requestToken || _isDisposed) return;
      _activeSessions = overview.activeSessions;
      _sonicSummary = overview.sonicSummary;
      _playlists = overview.playlists;
      _hasLoadedOnce = true;
    } on NetworkException catch (e) {
      if (tokenId != _requestToken || _isDisposed) return;
      _handleError(e);
      _hasLoadedOnce = true;
    } catch (_) {
      if (tokenId != _requestToken || _isDisposed) return;
      _errorMessage = 'Unable to load Sonic Sync sessions right now.';
      _hasLoadedOnce = true;
    } finally {
      if (tokenId == _requestToken && !_isDisposed) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  Future<SyncSessionModel?> createSession({
    required String title,
    String? trackId,
    String? playlistId,
  }) async {
    final token = await _getToken();
    if (_isDisposed || token == null || token.trim().isEmpty) return null;

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final created = await _repository.createSession(
        accessToken: token,
        title: title,
        trackId: trackId,
        playlistId: playlistId,
      );
      if (_isDisposed) return null;
      _upsertLocalSession(created);
      _safeNotify();
      return created;
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      _handleError(e);
      return null;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  Future<SyncSessionModel?> joinByInviteCode(String inviteCode) async {
    final token = await _getToken();
    if (_isDisposed || token == null || token.trim().isEmpty) return null;

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final joined = await _repository.joinSession(
        accessToken: token,
        inviteCode: inviteCode,
      );
      if (_isDisposed) return null;
      _upsertLocalSession(joined);
      _safeNotify();
      return joined;
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      _handleError(e);
      return null;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  Future<SyncSessionModel?> refreshSession(String sessionId) async {
    final token = await _getToken();
    if (_isDisposed || token == null || token.trim().isEmpty) return null;

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final fresh = await _repository.refreshSession(
        accessToken: token,
        sessionId: sessionId,
      );
      if (_isDisposed) return null;
      _upsertLocalSession(fresh);
      _safeNotify();
      return fresh;
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      _handleError(e);
      return null;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  Future<SyncSessionModel?> pushPlayback({
    required String sessionId,
    String? trackId,
    int? positionSeconds,
    bool? isPlaying,
  }) async {
    final token = await _getToken();
    if (_isDisposed || token == null || token.trim().isEmpty) return null;

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final updated = await _repository.updatePlayback(
        accessToken: token,
        sessionId: sessionId,
        trackId: trackId,
        positionSeconds: positionSeconds,
        isPlaying: isPlaying,
      );
      if (_isDisposed) return null;
      _upsertLocalSession(updated);
      _safeNotify();
      return updated;
    } on NetworkException catch (e) {
      if (_isDisposed) return null;
      _handleError(e);
      return null;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  Future<bool> leaveSession(String sessionId) async {
    final token = await _getToken();
    if (_isDisposed || token == null || token.trim().isEmpty) return false;

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      await _repository.leaveSession(accessToken: token, sessionId: sessionId);
      if (_isDisposed) return false;
      _activeSessions = _activeSessions
          .where((s) => s.sessionId != sessionId)
          .toList(growable: false);
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _handleError(e);
      return false;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  Future<bool> endSession(String sessionId) async {
    final token = await _getToken();
    if (_isDisposed || token == null || token.trim().isEmpty) return false;

    _isMutating = true;
    _errorMessage = null;
    _safeNotify();

    try {
      await _repository.endSession(accessToken: token, sessionId: sessionId);
      if (_isDisposed) return false;
      _activeSessions = _activeSessions
          .where((s) => s.sessionId != sessionId)
          .toList(growable: false);
      _safeNotify();
      return true;
    } on NetworkException catch (e) {
      if (_isDisposed) return false;
      _handleError(e);
      return false;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _safeNotify();
      }
    }
  }

  void _upsertLocalSession(SyncSessionModel session) {
    _activeSessions = <SyncSessionModel>[
      session,
      ..._activeSessions.where((s) => s.sessionId != session.sessionId),
    ];
  }

  void clearForSignOut() {
    _requestToken++;
    _activeSessions = const <SyncSessionModel>[];
    _sonicSummary = const PersonalSonicSummaryModel();
    _playlists = const <SyncablePlaylistModel>[];
    _isUnauthenticated = true;
    _isSessionExpired = false;
    _hasLoadedOnce = false;
    _errorMessage = null;
    _safeNotify();
  }

  void _handleError(NetworkException e) {
    if (e is UnauthorizedNetworkException || e.statusCode == 401) {
      _activeSessions = const <SyncSessionModel>[];
      _isUnauthenticated = true;
      _isSessionExpired = true;
      _errorMessage = 'Your session expired. Sign in again to use Sonic Sync.';
    } else {
      _errorMessage = e.message;
    }
    _safeNotify();
  }

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
