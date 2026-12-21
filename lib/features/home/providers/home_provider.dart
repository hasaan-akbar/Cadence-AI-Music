import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../models/home_feed_model.dart';
import '../models/home_section_model.dart';
import '../repositories/home_repository.dart';

/// Optional callback returning the current authenticated Bearer token.
typedef ReadAccessTokenCallback = Future<String?> Function();

/// State provider for the Home / Music Discovery screen feed, category filters,
/// recently played tracking, and track like actions.
class HomeProvider extends ChangeNotifier {
  HomeProvider({HomeRepository? repository, this.readAccessToken})
    : _repository = repository ?? HomeRepository();

  final HomeRepository _repository;
  final ReadAccessTokenCallback? readAccessToken;

  HomeFeedModel? _feed;
  String _selectedCategory = 'All';
  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _hasLoadedOnce = false;
  bool _disposed = false;
  Failure? _failure;
  bool _sessionExpired = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  HomeFeedModel? get feed => _feed;
  List<HomeSectionModel> get sections =>
      _feed?.sections ?? const <HomeSectionModel>[];
  List<String> get categories =>
      _feed?.categories ?? HomeFeedModel.defaultCategories;
  String get selectedCategory => _selectedCategory;
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get hasLoadedOnce => _hasLoadedOnce;
  Failure? get failure => _failure;
  bool get sessionExpired => _sessionExpired;

  /// Loads the Home Discovery feed for [category] (or the current selection).
  Future<void> loadHomeFeed({String? category, bool refresh = false}) async {
    final targetCategory = category ?? _selectedCategory;
    _selectedCategory = targetCategory;
    _sessionExpired = false;

    if (refresh && _feed != null) {
      _isRefreshing = true;
    } else {
      _isLoading = true;
    }
    notifyListeners();

    try {
      _failure = null;
      final token = await readAccessToken?.call();
      _feed = await _repository.getHomeFeed(
        category: targetCategory,
        accessToken: token,
      );
      _hasLoadedOnce = true;
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
    } catch (e) {
      _failure = ErrorHandler.handle(e);
    } finally {
      _isLoading = false;
      _isRefreshing = false;
      notifyListeners();
    }
  }

  /// Legacy entrypoint delegating to [loadHomeFeed].
  Future<void> loadSections() => loadHomeFeed();

  /// Changes the active category filter chip and reloads feed content.
  Future<void> selectCategory(String category) async {
    if (category == _selectedCategory && _feed != null) return;
    await loadHomeFeed(category: category, refresh: _feed != null);
  }

  /// Prepends [item] to the local Recently Played list immediately and persists
  /// the play event to the backend when an authenticated token is present.
  Future<void> recordTrackPlay(HomeTrackItem item) async {
    final current = _feed;
    if (current != null) {
      final updatedRecent = <HomeTrackItem>[
        item,
        ...current.recentlyPlayed.where((t) => t.id != item.id),
      ].take(8).toList(growable: false);
      _feed = current.copyWith(recentlyPlayed: updatedRecent);
      notifyListeners();
    }

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return;

    try {
      await _repository.recordRecentlyPlayed(
        trackId: item.id,
        accessToken: token,
      );
    } catch (e) {
      AppLogger.warning('Could not record listening history: $e');
    }
  }

  /// Toggles like status for [item] against the Dart backend.
  ///
  /// Returns `null` when unauthenticated or on error so the UI can show
  /// appropriate feedback without leaving inconsistent state.
  Future<bool?> toggleTrackLike(HomeTrackItem item) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) {
      return null;
    }

    final optimistic = !item.isLiked;
    _updateTrackLikeState(item.id, optimistic);

    try {
      final persisted = await _repository.toggleTrackLike(
        trackId: item.id,
        accessToken: token,
      );
      _updateTrackLikeState(item.id, persisted);
      return persisted;
    } catch (e) {
      _updateTrackLikeState(item.id, item.isLiked);
      AppLogger.warning('Could not toggle track like: $e');
      return null;
    }
  }

  void _updateTrackLikeState(String trackId, bool isLiked) {
    final current = _feed;
    if (current == null) return;

    HomeTrackItem mapItem(HomeTrackItem t) =>
        t.id == trackId ? t.copyWith(isLiked: isLiked) : t;

    _feed = current.copyWith(
      featured: current.featured != null ? mapItem(current.featured!) : null,
      recentlyPlayed: current.recentlyPlayed
          .map(mapItem)
          .toList(growable: false),
      recommended: current.recommended.map(mapItem).toList(growable: false),
      trending: current.trending.map(mapItem).toList(growable: false),
    );
    notifyListeners();
  }
}
