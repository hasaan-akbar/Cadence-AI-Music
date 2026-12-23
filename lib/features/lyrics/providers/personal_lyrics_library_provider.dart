import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/user_lyrics_model.dart';
import '../repositories/lyrics_repository.dart';

/// Focused provider managing Phase 5 Stage 6 Personal Lyrics Library CRUD,
/// pagination, search/sort/favorites filtering, and optimistic concurrency
/// (`HTTP 409`) conflict detection.
class PersonalLyricsLibraryProvider extends ChangeNotifier {
  PersonalLyricsLibraryProvider({
    LyricsRepository? repository,
    this.readAccessToken,
    this.onSessionExpired,
  }) : _repository = repository ?? LyricsRepository();

  final LyricsRepository _repository;
  final Future<String?> Function()? readAccessToken;
  final VoidCallback? onSessionExpired;

  int _savedLyricsRequestToken = 0;

  List<UserLyricsModel> _savedLyrics = const <UserLyricsModel>[];
  bool _isLoadingSavedLyrics = false;
  bool _isLoadingMoreSavedLyrics = false;
  bool _hasMoreSavedLyrics = false;
  int _savedLyricsPage = 1;
  int _savedLyricsTotal = 0;
  String _savedLyricsSearchQuery = '';
  String _savedLyricsSort = 'updated_desc';
  bool _favoritesOnlyFilter = false;
  String? _savedLyricsErrorMessage;
  bool _isSavingUserLyrics = false;
  bool _isDeletingUserLyrics = false;
  String? _userLyricsActionError;
  bool _versionConflictDetected = false;
  UserLyricsModel? _activeUserLyrics;

  List<UserLyricsModel> get savedLyrics => List.unmodifiable(_savedLyrics);
  bool get isLoadingSavedLyrics => _isLoadingSavedLyrics;
  bool get isLoadingMoreSavedLyrics => _isLoadingMoreSavedLyrics;
  bool get hasMoreSavedLyrics => _hasMoreSavedLyrics;
  int get savedLyricsTotal => _savedLyricsTotal;
  String get savedLyricsSearchQuery => _savedLyricsSearchQuery;
  String get savedLyricsSort => _savedLyricsSort;
  bool get favoritesOnlyFilter => _favoritesOnlyFilter;
  String? get savedLyricsErrorMessage => _savedLyricsErrorMessage;
  bool get isSavingUserLyrics => _isSavingUserLyrics;
  bool get isDeletingUserLyrics => _isDeletingUserLyrics;
  String? get userLyricsActionError => _userLyricsActionError;
  bool get versionConflictDetected => _versionConflictDetected;
  UserLyricsModel? get activeUserLyrics => _activeUserLyrics;

  void setActiveUserLyrics(UserLyricsModel? userLyrics, {bool notify = false}) {
    _activeUserLyrics = userLyrics;
    if (notify) {
      notifyListeners();
    }
  }

  void clearUserLyricsErrors() {
    _userLyricsActionError = null;
    _versionConflictDetected = false;
    notifyListeners();
  }

  /// Loads page 1 of the authenticated user's personal lyrics library
  /// (`GET /api/v1/lyrics`), safely cancelling stale out-of-order responses.
  Future<void> loadSavedLyrics({
    String? search,
    String? sort,
    bool? favoritesOnly,
    int limit = 20,
  }) async {
    if (search != null) _savedLyricsSearchQuery = search.trim();
    if (sort != null) _savedLyricsSort = sort;
    if (favoritesOnly != null) _favoritesOnlyFilter = favoritesOnly;

    final token = ++_savedLyricsRequestToken;
    _isLoadingSavedLyrics = true;
    _savedLyricsErrorMessage = null;
    _savedLyricsPage = 1;
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      if (token != _savedLyricsRequestToken) return;
      if (accessToken == null || accessToken.isEmpty) {
        onSessionExpired?.call();
        _savedLyricsErrorMessage = 'Please sign in to view your saved lyrics.';
        _savedLyrics = const <UserLyricsModel>[];
        _hasMoreSavedLyrics = false;
        _savedLyricsTotal = 0;
        return;
      }

      final pageResult = await _repository.listUserLyrics(
        accessToken: accessToken,
        page: 1,
        limit: limit,
        search: _savedLyricsSearchQuery.isEmpty ? null : _savedLyricsSearchQuery,
        sort: _savedLyricsSort,
        favoritesOnly: _favoritesOnlyFilter,
      );
      if (token != _savedLyricsRequestToken) return;

      _savedLyrics = pageResult.items;
      _savedLyricsPage = pageResult.page;
      _savedLyricsTotal = pageResult.total;
      _hasMoreSavedLyrics = pageResult.hasMore;
      _savedLyricsErrorMessage = null;
    } on UnauthorizedNetworkException catch (e) {
      if (token != _savedLyricsRequestToken) return;
      onSessionExpired?.call();
      _savedLyricsErrorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _savedLyricsRequestToken) return;
      _savedLyricsErrorMessage = e.message;
    } catch (_) {
      if (token != _savedLyricsRequestToken) return;
      _savedLyricsErrorMessage =
          'Unable to load your personal lyrics library right now.';
    } finally {
      if (token == _savedLyricsRequestToken) {
        _isLoadingSavedLyrics = false;
        notifyListeners();
      }
    }
  }

  /// Incrementally loads the next page of saved lyrics when [hasMoreSavedLyrics]
  /// is true.
  Future<void> loadMoreSavedLyrics({int limit = 20}) async {
    if (_isLoadingSavedLyrics ||
        _isLoadingMoreSavedLyrics ||
        !_hasMoreSavedLyrics) {
      return;
    }

    final token = _savedLyricsRequestToken;
    _isLoadingMoreSavedLyrics = true;
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      if (token != _savedLyricsRequestToken) return;
      if (accessToken == null || accessToken.isEmpty) {
        onSessionExpired?.call();
        return;
      }

      final nextPage = _savedLyricsPage + 1;
      final pageResult = await _repository.listUserLyrics(
        accessToken: accessToken,
        page: nextPage,
        limit: limit,
        search: _savedLyricsSearchQuery.isEmpty ? null : _savedLyricsSearchQuery,
        sort: _savedLyricsSort,
        favoritesOnly: _favoritesOnlyFilter,
      );
      if (token != _savedLyricsRequestToken) return;

      final existingIds = _savedLyrics.map((e) => e.id).toSet();
      final appended = <UserLyricsModel>[
        ..._savedLyrics,
        ...pageResult.items.where((item) => !existingIds.contains(item.id)),
      ];
      _savedLyrics = appended;
      _savedLyricsPage = pageResult.page;
      _savedLyricsTotal = pageResult.total;
      _hasMoreSavedLyrics = pageResult.hasMore;
    } on UnauthorizedNetworkException catch (e) {
      if (token != _savedLyricsRequestToken) return;
      onSessionExpired?.call();
      _savedLyricsErrorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _savedLyricsRequestToken) return;
      _savedLyricsErrorMessage = e.message;
    } catch (_) {
      if (token != _savedLyricsRequestToken) return;
      _savedLyricsErrorMessage = 'Unable to load more saved lyrics.';
    } finally {
      if (token == _savedLyricsRequestToken) {
        _isLoadingMoreSavedLyrics = false;
        notifyListeners();
      }
    }
  }

  /// Fetches the latest version of a single saved lyrics document
  /// (`GET /api/v1/lyrics/:id`).
  Future<UserLyricsModel?> fetchSavedLyricsById(String lyricsId) async {
    _userLyricsActionError = null;
    _versionConflictDetected = false;
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      if (accessToken == null || accessToken.isEmpty) {
        onSessionExpired?.call();
        _userLyricsActionError = 'Please sign in to open saved lyrics.';
        notifyListeners();
        return null;
      }

      final record = await _repository.getUserLyricsById(
        lyricsId: lyricsId,
        accessToken: accessToken,
      );
      _activeUserLyrics = record;
      _savedLyrics = _savedLyrics
          .map((e) => e.id == record.id ? record : e)
          .toList(growable: false);
      notifyListeners();
      return record;
    } on UnauthorizedNetworkException catch (e) {
      onSessionExpired?.call();
      _userLyricsActionError = e.message;
      notifyListeners();
      return null;
    } on NetworkException catch (e) {
      _userLyricsActionError = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      _userLyricsActionError = 'Unable to load this lyrics document.';
      notifyListeners();
      return null;
    }
  }

  /// Creates and persists a new personal lyrics document (`POST /api/v1/lyrics`).
  /// Guards against duplicate concurrent submissions.
  Future<UserLyricsModel?> createUserLyrics(UserLyricsDraft draft) async {
    if (_isSavingUserLyrics) return null;

    _isSavingUserLyrics = true;
    _userLyricsActionError = null;
    _versionConflictDetected = false;
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      if (accessToken == null || accessToken.isEmpty) {
        onSessionExpired?.call();
        _userLyricsActionError = 'Please sign in to save your lyrics.';
        return null;
      }

      final created = await _repository.createUserLyrics(
        draft: draft,
        accessToken: accessToken,
      );
      _activeUserLyrics = created;
      _savedLyrics = <UserLyricsModel>[
        created,
        ..._savedLyrics.where((e) => e.id != created.id),
      ];
      _savedLyricsTotal = _savedLyricsTotal + 1;
      return created;
    } on UnauthorizedNetworkException catch (e) {
      onSessionExpired?.call();
      _userLyricsActionError = e.message;
      return null;
    } on NetworkException catch (e) {
      _userLyricsActionError = e.message;
      return null;
    } catch (_) {
      _userLyricsActionError =
          'Could not save lyrics right now. Please try again.';
      return null;
    } finally {
      _isSavingUserLyrics = false;
      notifyListeners();
    }
  }

  /// Updates an existing personal lyrics document (`PUT /api/v1/lyrics/:id`)
  /// with optimistic concurrency conflict detection (`HTTP 409`).
  Future<UserLyricsModel?> updateUserLyrics({
    required String lyricsId,
    required UserLyricsDraft draft,
  }) async {
    if (_isSavingUserLyrics) return null;

    _isSavingUserLyrics = true;
    _userLyricsActionError = null;
    _versionConflictDetected = false;
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      if (accessToken == null || accessToken.isEmpty) {
        onSessionExpired?.call();
        _userLyricsActionError = 'Please sign in to update your lyrics.';
        return null;
      }

      final updated = await _repository.updateUserLyrics(
        lyricsId: lyricsId,
        draft: draft,
        accessToken: accessToken,
      );
      _activeUserLyrics = updated;
      final exists = _savedLyrics.any((e) => e.id == updated.id);
      _savedLyrics = exists
          ? _savedLyrics
                .map((e) => e.id == updated.id ? updated : e)
                .toList(growable: false)
          : <UserLyricsModel>[updated, ..._savedLyrics];
      return updated;
    } on UnauthorizedNetworkException catch (e) {
      onSessionExpired?.call();
      _userLyricsActionError = e.message;
      return null;
    } on NetworkException catch (e) {
      if (e.statusCode == 409) {
        _versionConflictDetected = true;
      }
      _userLyricsActionError = e.message;
      return null;
    } catch (_) {
      _userLyricsActionError =
          'Could not update lyrics right now. Please try again.';
      return null;
    } finally {
      _isSavingUserLyrics = false;
      notifyListeners();
    }
  }

  /// Deletes a saved personal lyrics document (`DELETE /api/v1/lyrics/:id`).
  Future<bool> deleteUserLyrics(String lyricsId) async {
    if (_isDeletingUserLyrics) return false;

    _isDeletingUserLyrics = true;
    _userLyricsActionError = null;
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      if (accessToken == null || accessToken.isEmpty) {
        onSessionExpired?.call();
        _userLyricsActionError = 'Please sign in to delete your lyrics.';
        return false;
      }

      await _repository.deleteUserLyrics(
        lyricsId: lyricsId,
        accessToken: accessToken,
      );
      final removedCount = _savedLyrics.where((e) => e.id == lyricsId).length;
      _savedLyrics = _savedLyrics
          .where((e) => e.id != lyricsId)
          .toList(growable: false);
      if (removedCount > 0 && _savedLyricsTotal > 0) {
        _savedLyricsTotal -= 1;
      }
      if (_activeUserLyrics?.id == lyricsId) {
        _activeUserLyrics = null;
      }
      return true;
    } on UnauthorizedNetworkException catch (e) {
      onSessionExpired?.call();
      _userLyricsActionError = e.message;
      return false;
    } on NetworkException catch (e) {
      _userLyricsActionError = e.message;
      return false;
    } catch (_) {
      _userLyricsActionError =
          'Could not delete lyrics right now. Please try again.';
      return false;
    } finally {
      _isDeletingUserLyrics = false;
      notifyListeners();
    }
  }

  /// Toggles or updates favorite status (`PATCH /api/v1/lyrics/:id/favorite`).
  Future<UserLyricsModel?> toggleUserLyricsFavorite(
    String lyricsId, {
    required bool isFavorite,
  }) async {
    _userLyricsActionError = null;
    try {
      final accessToken = await _readTokenSafely();
      if (accessToken == null || accessToken.isEmpty) {
        onSessionExpired?.call();
        _userLyricsActionError = 'Please sign in to update favorites.';
        notifyListeners();
        return null;
      }

      final updated = await _repository.updateUserLyricsFavorite(
        lyricsId: lyricsId,
        isFavorite: isFavorite,
        accessToken: accessToken,
      );
      if (_activeUserLyrics?.id == updated.id) {
        _activeUserLyrics = updated;
      }
      if (_favoritesOnlyFilter && !updated.isFavorite) {
        _savedLyrics = _savedLyrics
            .where((e) => e.id != updated.id)
            .toList(growable: false);
      } else {
        _savedLyrics = _savedLyrics
            .map((e) => e.id == updated.id ? updated : e)
            .toList(growable: false);
      }
      notifyListeners();
      return updated;
    } on UnauthorizedNetworkException catch (e) {
      onSessionExpired?.call();
      _userLyricsActionError = e.message;
      notifyListeners();
      return null;
    } on NetworkException catch (e) {
      _userLyricsActionError = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      _userLyricsActionError = 'Unable to update favorite status right now.';
      notifyListeners();
      return null;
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
