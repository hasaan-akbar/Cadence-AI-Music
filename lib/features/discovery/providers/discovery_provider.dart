import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../models/recommendation_model.dart';
import '../models/sound_archetype_model.dart';
import '../repositories/discovery_repository.dart';

/// Manages state for personalized discovery recommendations, Sound Archetypes
/// browsing & preference persistence, category & mood criteria, and explicit
/// user play/like persistence.
class DiscoveryProvider extends ChangeNotifier {
  DiscoveryProvider({DiscoveryRepository? repository, this.readAccessToken})
    : _repository = repository ?? DiscoveryRepository();

  final DiscoveryRepository _repository;
  final Future<String?> Function()? readAccessToken;

  List<RecommendationModel> _recommendations = const <RecommendationModel>[];
  List<String> _categories = DiscoveryRecommendationsPayload.defaultCategories;
  List<String> _favoriteGenres = const <String>[];
  RecommendedFlowSummary _flowSummary = const RecommendedFlowSummary();
  List<DailyArchetypeSummary> _dailyArchetypes =
      const <DailyArchetypeSummary>[];
  List<SimilarArtistRecommendation> _similarArtists =
      const <SimilarArtistRecommendation>[];
  List<RecommendedAlbumItem> _recommendedAlbums =
      const <RecommendedAlbumItem>[];
  String _selectedCategory = 'All';
  String? _selectedMood;
  bool _isLoading = false;
  bool _hasLoadedOnce = false;
  Failure? _failure;

  // Sound Archetypes state (SRS Screen 35)
  List<SoundArchetypeItem> _archetypes = const <SoundArchetypeItem>[];
  List<String> _archetypeTags = SoundArchetypesPayload.defaultTags;
  String _selectedArchetypeTag = 'All';
  Set<String> _selectedArchetypeIds = <String>{};
  Set<String> _savedArchetypeIds = <String>{};
  String? _focusedArchetypeId;
  ArchetypeEquilibriumSummary _archetypeEquilibrium =
      const ArchetypeEquilibriumSummary();
  int _archetypeCatalogTotal = 0;
  bool _isLoadingArchetypes = false;
  bool _isSavingArchetypes = false;
  bool _hasLoadedArchetypes = false;
  bool _archetypesSessionExpired = false;
  Failure? _archetypesFailure;

  List<RecommendationModel> get recommendations => _recommendations;
  List<RecommendationModel> get stemRecommendations =>
      _recommendations.where((r) => r.hasStemSupport).toList(growable: false);
  List<String> get categories => _categories;
  List<String> get favoriteGenres => _favoriteGenres;
  RecommendedFlowSummary get flowSummary => _flowSummary;
  List<DailyArchetypeSummary> get dailyArchetypes => _dailyArchetypes;
  List<SimilarArtistRecommendation> get similarArtists => _similarArtists;
  List<RecommendedAlbumItem> get recommendedAlbums => _recommendedAlbums;
  String get selectedCategory => _selectedCategory;
  String? get selectedMood => _selectedMood;
  bool get isLoading => _isLoading;
  bool get hasLoadedOnce => _hasLoadedOnce;
  Failure? get failure => _failure;

  // Sound Archetypes getters
  List<SoundArchetypeItem> get archetypes => _archetypes;
  List<String> get archetypeTags => _archetypeTags;
  String get selectedArchetypeTag => _selectedArchetypeTag;
  Set<String> get selectedArchetypeIds =>
      Set.unmodifiable(_selectedArchetypeIds);
  ArchetypeEquilibriumSummary get archetypeEquilibrium => _archetypeEquilibrium;
  int get archetypeCatalogTotal => _archetypeCatalogTotal;
  bool get isLoadingArchetypes => _isLoadingArchetypes;
  bool get isSavingArchetypes => _isSavingArchetypes;
  bool get hasLoadedArchetypes => _hasLoadedArchetypes;
  bool get archetypesSessionExpired => _archetypesSessionExpired;
  Failure? get archetypesFailure => _archetypesFailure;

  bool get hasUnsavedArchetypeChanges {
    if (_selectedArchetypeIds.length != _savedArchetypeIds.length) return true;
    return !_selectedArchetypeIds.containsAll(_savedArchetypeIds);
  }

  SoundArchetypeItem? get focusedArchetype {
    if (_archetypes.isEmpty) return null;
    if (_focusedArchetypeId != null) {
      for (final item in _archetypes) {
        if (item.id == _focusedArchetypeId) return item;
      }
    }
    for (final item in _archetypes) {
      if (_selectedArchetypeIds.contains(item.id)) return item;
    }
    return _archetypes.first;
  }

  Future<void> loadRecommendations({String? category, String? mood}) async {
    final targetCategory = category ?? _selectedCategory;
    final targetMood = mood ?? _selectedMood;
    _selectedCategory = targetCategory;
    _selectedMood = targetMood;
    _isLoading = true;
    notifyListeners();

    try {
      _failure = null;
      final token = await readAccessToken?.call();
      final payload = await _repository.getDiscoveryPayload(
        category: targetCategory,
        mood: targetMood,
        accessToken: token,
      );
      _recommendations = payload.recommendations;
      _categories = payload.categories;
      _favoriteGenres = payload.favoriteGenres;
      _flowSummary = payload.flowSummary;
      _dailyArchetypes = payload.dailyArchetypes;
      _similarArtists = payload.similarArtists;
      _recommendedAlbums = payload.recommendedAlbums;
      _hasLoadedOnce = true;
    } catch (e) {
      _failure = ErrorHandler.handle(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Loads documented Sound Archetypes enriched with MongoDB catalog tracks
  /// and the user's saved `favoriteGenres` from `GET /api/v1/discovery/archetypes`.
  Future<void> loadSoundArchetypes({String? tag}) async {
    final targetTag = tag ?? _selectedArchetypeTag;
    _selectedArchetypeTag = targetTag;
    _isLoadingArchetypes = true;
    _archetypesSessionExpired = false;
    notifyListeners();

    try {
      _archetypesFailure = null;
      final token = await readAccessToken?.call();
      final payload = await _repository.getSoundArchetypes(
        tag: targetTag,
        accessToken: token,
      );
      _archetypes = payload.archetypes;
      _archetypeTags = payload.availableTags;
      _favoriteGenres = payload.favoriteGenres;
      _savedArchetypeIds = Set<String>.from(payload.selectedArchetypeIds);
      _selectedArchetypeIds = Set<String>.from(payload.selectedArchetypeIds);
      _archetypeEquilibrium = payload.equilibrium;
      _archetypeCatalogTotal = payload.totalCatalogTracks;
      if (_focusedArchetypeId == null ||
          !_archetypes.any((a) => a.id == _focusedArchetypeId)) {
        _focusedArchetypeId = _archetypes.isNotEmpty
            ? _archetypes.first.id
            : null;
      }
      _hasLoadedArchetypes = true;
    } on UnauthorizedNetworkException catch (e) {
      _archetypesSessionExpired = true;
      _archetypesFailure = ErrorHandler.handle(e);
    } catch (e) {
      _archetypesFailure = ErrorHandler.handle(e);
    } finally {
      _isLoadingArchetypes = false;
      notifyListeners();
    }
  }

  Future<void> selectArchetypeTag(String tag) async {
    if (tag == _selectedArchetypeTag && _hasLoadedArchetypes) return;
    await loadSoundArchetypes(tag: tag);
  }

  void focusArchetype(String archetypeId) {
    if (_focusedArchetypeId == archetypeId) return;
    _focusedArchetypeId = archetypeId;
    notifyListeners();
  }

  void toggleArchetypeSelection(String archetypeId) {
    final next = Set<String>.from(_selectedArchetypeIds);
    if (!next.add(archetypeId)) {
      next.remove(archetypeId);
    }
    _selectedArchetypeIds = next;
    _archetypes = _archetypes
        .map((a) => a.copyWith(isSelected: next.contains(a.id)))
        .toList(growable: false);
    _focusedArchetypeId = archetypeId;
    notifyListeners();
  }

  void resetArchetypeSelection() {
    _selectedArchetypeIds = Set<String>.from(_savedArchetypeIds);
    _archetypes = _archetypes
        .map(
          (a) => a.copyWith(isSelected: _selectedArchetypeIds.contains(a.id)),
        )
        .toList(growable: false);
    notifyListeners();
  }

  /// Persists selected Sound Archetypes into existing `users.preferences.favoriteGenres`
  /// via `PATCH /api/v1/users/me/preferences` (preserving unrelated genres).
  ///
  /// Returns `true` on success, `false` if unauthenticated or failed.
  Future<bool> saveSelectedArchetypes() async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return false;

    // Collect canonical genre keys known to loaded archetypes so unselected
    // archetypes are removed cleanly while preserving non-archetype user genres.
    final knownArchetypeTokens = <String>{};
    for (final item in _archetypes) {
      knownArchetypeTokens.add(item.genreKey.toLowerCase());
      knownArchetypeTokens.add(item.name.toLowerCase());
      knownArchetypeTokens.add(item.archetypeTitle.toLowerCase());
    }

    final merged = <String>[];
    final seen = <String>{};
    for (final existing in _favoriteGenres) {
      final lower = existing.toLowerCase();
      if (!knownArchetypeTokens.contains(lower) && seen.add(lower)) {
        merged.add(existing);
      }
    }
    for (final item in _archetypes) {
      if (_selectedArchetypeIds.contains(item.id) &&
          seen.add(item.genreKey.toLowerCase())) {
        merged.add(item.genreKey);
      }
    }

    _isSavingArchetypes = true;
    notifyListeners();

    try {
      final updatedGenres = await _repository.updateFavoriteGenres(
        favoriteGenres: merged,
        accessToken: token,
      );
      _favoriteGenres = updatedGenres;
      _savedArchetypeIds = Set<String>.from(_selectedArchetypeIds);
      _isSavingArchetypes = false;
      notifyListeners();
      // Refresh archetypes so catalog equilibrium & match reasons reflect saved state.
      await loadSoundArchetypes(tag: _selectedArchetypeTag);
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _archetypesSessionExpired = true;
      _archetypesFailure = ErrorHandler.handle(e);
      _isSavingArchetypes = false;
      notifyListeners();
      return false;
    } catch (e) {
      AppLogger.warning('Unable to persist selected sound archetypes: $e');
      _isSavingArchetypes = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> selectCategory(String category) async {
    if (category == _selectedCategory &&
        _selectedMood == null &&
        _hasLoadedOnce) {
      return;
    }
    _selectedMood = null;
    await loadRecommendations(category: category);
  }

  Future<void> selectMood(String? mood) async {
    _selectedMood = mood;
    await loadRecommendations(category: _selectedCategory, mood: mood);
  }

  /// Persists an explicit track play in MongoDB `listening_history` when
  /// authenticated; skips silently for guest sessions.
  Future<void> recordTrackPlay(String trackId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty || trackId.isEmpty) return;
    try {
      await _repository.recordPlay(trackId: trackId, accessToken: token);
    } catch (e) {
      AppLogger.warning('Unable to record recommendation play: $e');
    }
  }

  /// Optimistically toggles a track's liked status and persists to MongoDB
  /// `liked_tracks` when authenticated, rolling back on API failure.
  Future<bool> toggleTrackLike(String trackId) async {
    final index = _recommendations.indexWhere((r) => r.trackId == trackId);
    if (index < 0) return false;

    final previous = _recommendations[index];
    final nextLiked = !previous.isLiked;
    _recommendations = List<RecommendationModel>.of(_recommendations)
      ..[index] = previous.copyWith(isLiked: nextLiked);
    notifyListeners();

    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return true;

    try {
      final serverLiked = await _repository.toggleTrackLike(
        trackId: trackId,
        accessToken: token,
      );
      final currentIdx = _recommendations.indexWhere(
        (r) => r.trackId == trackId,
      );
      if (currentIdx >= 0) {
        _recommendations = List<RecommendationModel>.of(_recommendations)
          ..[currentIdx] = _recommendations[currentIdx].copyWith(
            isLiked: serverLiked,
          );
        notifyListeners();
      }
      return true;
    } catch (e) {
      final rollbackIdx = _recommendations.indexWhere(
        (r) => r.trackId == trackId,
      );
      if (rollbackIdx >= 0) {
        _recommendations = List<RecommendationModel>.of(_recommendations)
          ..[rollbackIdx] = previous;
        notifyListeners();
      }
      AppLogger.warning('Unable to persist recommendation like: $e');
      return false;
    }
  }
}
