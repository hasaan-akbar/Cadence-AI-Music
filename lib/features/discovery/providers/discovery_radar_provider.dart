import 'package:flutter/foundation.dart';

import '../../../core/errors/error_handler.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../models/discovery_radar_model.dart';
import '../models/recommendation_model.dart';
import '../repositories/discovery_repository.dart';

/// Manages state for the Cadence AI Sonic Discovery Radar screen:
/// mode switching, interactive topology node selection, BPM acoustic filters,
/// user taste preference persistence, quick-bite shuffling, and explicit
/// playback/like persistence.
class DiscoveryRadarProvider extends ChangeNotifier {
  DiscoveryRadarProvider({
    DiscoveryRepository? repository,
    this.readAccessToken,
  }) : _repository = repository ?? DiscoveryRepository();

  final DiscoveryRepository _repository;
  final Future<String?> Function()? readAccessToken;

  DiscoveryRadarPayload _payload = const DiscoveryRadarPayload();
  List<RecommendationModel> _orderedBites = const <RecommendationModel>[];
  String _selectedMode = 'radar_feed';
  String? _activeCluster;
  String? _highlightedNodeId;
  int? _minBpm;
  int? _maxBpm;
  bool _isPolarRadarView = true;
  bool _isLoading = false;
  bool _isSavingPreferences = false;
  bool _hasLoadedOnce = false;
  bool _disposed = false;
  bool _sessionExpired = false;
  Failure? _failure;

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

  DiscoveryRadarPayload get payload => _payload;
  List<RadarModeOption> get availableModes => _payload.availableModes;
  DiscoveryRadarTelemetry get telemetry => _payload.telemetry;
  RadarFeaturedDrop? get featuredDrop => _payload.featuredDrop;
  List<RadarTopologyNode> get nodes => _payload.nodes;
  List<RadarTopologyEdge> get edges => _payload.edges;
  List<RadarCreatorItem> get creators => _payload.creators;
  List<RecommendationModel> get quickBites => _orderedBites;
  List<RadarSamplePrompt> get samplePrompts => _payload.samplePrompts;
  List<String> get favoriteGenres => _payload.favoriteGenres;
  List<String> get availableGenres => _payload.availableGenres;
  bool get isPersonalized => _payload.isPersonalized;

  String get selectedMode => _selectedMode;
  String? get activeCluster => _activeCluster;
  int? get minBpm => _minBpm;
  int? get maxBpm => _maxBpm;
  bool get hasActiveFilters =>
      _activeCluster != null || _minBpm != null || _maxBpm != null;
  bool get isPolarRadarView => _isPolarRadarView;
  bool get isLoading => _isLoading;
  bool get isSavingPreferences => _isSavingPreferences;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get sessionExpired => _sessionExpired;
  Failure? get failure => _failure;

  RadarTopologyNode? get highlightedNode {
    if (_payload.nodes.isEmpty) return null;
    if (_highlightedNodeId != null) {
      for (final node in _payload.nodes) {
        if (node.id == _highlightedNodeId) return node;
      }
    }
    return _payload.nodes.first;
  }

  /// Loads or reloads radar data from `GET /api/v1/discovery/radar`.
  Future<void> loadRadar({
    String? mode,
    String? cluster,
    bool clearCluster = false,
    int? minBpm,
    int? maxBpm,
    bool clearBpm = false,
  }) async {
    final targetMode = mode ?? _selectedMode;
    final targetCluster = clearCluster ? null : (cluster ?? _activeCluster);
    final targetMinBpm = clearBpm ? null : (minBpm ?? _minBpm);
    final targetMaxBpm = clearBpm ? null : (maxBpm ?? _maxBpm);

    _selectedMode = targetMode;
    _activeCluster = targetCluster;
    _minBpm = targetMinBpm;
    _maxBpm = targetMaxBpm;
    _isLoading = true;
    _sessionExpired = false;
    notifyListeners();

    try {
      _failure = null;
      final token = await readAccessToken?.call();
      final result = await _repository.getDiscoveryRadar(
        mode: targetMode,
        cluster: targetCluster,
        minBpm: targetMinBpm,
        maxBpm: targetMaxBpm,
        accessToken: token,
      );
      _payload = result;
      _orderedBites = List<RecommendationModel>.of(result.quickBites);
      _syncHighlightedNode(result.nodes, targetCluster);
      _hasLoadedOnce = true;
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
    } catch (e) {
      _failure = ErrorHandler.handle(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _syncHighlightedNode(
    List<RadarTopologyNode> nodes,
    String? activeCluster,
  ) {
    if (nodes.isEmpty) {
      _highlightedNodeId = null;
      return;
    }
    if (activeCluster != null && activeCluster.isNotEmpty) {
      final needle = activeCluster.toLowerCase();
      for (final node in nodes) {
        if (node.label.toLowerCase() == needle) {
          _highlightedNodeId = node.id;
          return;
        }
      }
    }
    if (_highlightedNodeId != null &&
        nodes.any((n) => n.id == _highlightedNodeId)) {
      return;
    }
    _highlightedNodeId = nodes.first.id;
  }

  Future<void> selectMode(String modeId) async {
    if (modeId == _selectedMode && _hasLoadedOnce) return;
    await loadRadar(mode: modeId);
  }

  /// Highlights a cluster node on the Sonic Topology Map without issuing an
  /// unnecessary network round-trip until the user taps "Explore Cluster".
  void highlightNode(String nodeId) {
    if (_highlightedNodeId == nodeId) return;
    _highlightedNodeId = nodeId;
    notifyListeners();
  }

  /// Toggles between concentric Polar Radar mode and Constellation Topology.
  void toggleTopologyView() {
    _isPolarRadarView = !_isPolarRadarView;
    notifyListeners();
  }

  /// Narrows the Discovery Radar feed to the selected cluster's tracks.
  Future<void> exploreCluster(String clusterLabel) async {
    await loadRadar(cluster: clusterLabel);
  }

  /// Clears active cluster and BPM filters and reloads the radar feed.
  Future<void> clearAllFilters() async {
    await loadRadar(clearCluster: true, clearBpm: true);
  }

  /// Applies acoustic BPM range filters and reloads the radar feed.
  Future<void> applyAcousticFilters({int? minBpm, int? maxBpm}) async {
    await loadRadar(
      minBpm: minBpm,
      maxBpm: maxBpm,
      clearBpm: minBpm == null && maxBpm == null,
    );
  }

  /// Persists updated favorite genres via `PATCH /api/v1/users/me/preferences`
  /// and reloads the radar so topology & ranking immediately recalibrate.
  ///
  /// Returns `true` if persisted to the backend, `false` if unauthenticated or
  /// the update failed.
  Future<bool> saveFavoriteGenres(List<String> favoriteGenres) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) {
      return false;
    }
    _isSavingPreferences = true;
    notifyListeners();
    try {
      await _repository.updateFavoriteGenres(
        favoriteGenres: favoriteGenres,
        accessToken: token,
      );
      _isSavingPreferences = false;
      notifyListeners();
      await loadRadar();
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _sessionExpired = true;
      _failure = ErrorHandler.handle(e);
      _isSavingPreferences = false;
      notifyListeners();
      return false;
    } catch (e) {
      AppLogger.warning('Unable to update radar preferences: $e');
      _isSavingPreferences = false;
      notifyListeners();
      return false;
    }
  }

  /// Rotates/shuffles the displayed Quick Sound Bites order locally without
  /// fabricating new tracks.
  void shuffleQuickBites() {
    if (_orderedBites.length < 2) return;
    final rotated = <RecommendationModel>[
      ..._orderedBites.skip(1),
      _orderedBites.first,
    ];
    _orderedBites = rotated;
    notifyListeners();
  }

  /// Persists an explicit track play in MongoDB `listening_history` when
  /// authenticated; skips silently for guest sessions.
  Future<void> recordTrackPlay(String trackId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty || trackId.isEmpty) return;
    try {
      await _repository.recordRadarPlay(trackId: trackId, accessToken: token);
    } catch (e) {
      AppLogger.warning('Unable to record radar play: $e');
    }
  }

  /// Optimistically toggles a track's liked status and persists to MongoDB
  /// `liked_tracks` when authenticated, rolling back on API failure.
  ///
  /// Returns `null` if the user is not signed in, `true`/`false` for the new
  /// liked state when authenticated.
  Future<bool?> toggleTrackLike(String trackId) async {
    final token = await readAccessToken?.call();
    if (token == null || token.isEmpty) return null;

    final previousFeatured = _payload.featuredDrop;
    final previousBites = List<RecommendationModel>.of(_orderedBites);

    bool? optimisticNext;
    if (previousFeatured != null && previousFeatured.trackId == trackId) {
      optimisticNext = !previousFeatured.isLiked;
    }
    final biteIdx = _orderedBites.indexWhere((b) => b.trackId == trackId);
    if (biteIdx >= 0) {
      optimisticNext ??= !_orderedBites[biteIdx].isLiked;
    }
    if (optimisticNext == null) return null;

    _applyLikeLocally(trackId, optimisticNext);
    notifyListeners();

    try {
      final serverLiked = await _repository.toggleTrackLike(
        trackId: trackId,
        accessToken: token,
      );
      _applyLikeLocally(trackId, serverLiked);
      notifyListeners();
      return serverLiked;
    } catch (e) {
      _payload = DiscoveryRadarPayload(
        mode: _payload.mode,
        availableModes: _payload.availableModes,
        activeCluster: _payload.activeCluster,
        dataSource: _payload.dataSource,
        isPersonalized: _payload.isPersonalized,
        favoriteGenres: _payload.favoriteGenres,
        preferredLanguage: _payload.preferredLanguage,
        availableGenres: _payload.availableGenres,
        minBpm: _payload.minBpm,
        maxBpm: _payload.maxBpm,
        telemetry: _payload.telemetry,
        featuredDrop: previousFeatured,
        nodes: _payload.nodes,
        edges: _payload.edges,
        creators: _payload.creators,
        quickBites: previousBites,
        samplePrompts: _payload.samplePrompts,
      );
      _orderedBites = previousBites;
      notifyListeners();
      AppLogger.warning('Unable to persist radar track like: $e');
      return null;
    }
  }

  void _applyLikeLocally(String trackId, bool isLiked) {
    final updatedFeatured =
        (_payload.featuredDrop != null &&
            _payload.featuredDrop!.trackId == trackId)
        ? _payload.featuredDrop!.copyWith(isLiked: isLiked)
        : _payload.featuredDrop;

    final updatedBites = _orderedBites
        .map((b) => b.trackId == trackId ? b.copyWith(isLiked: isLiked) : b)
        .toList(growable: false);

    _orderedBites = updatedBites;
    _payload = DiscoveryRadarPayload(
      mode: _payload.mode,
      availableModes: _payload.availableModes,
      activeCluster: _payload.activeCluster,
      dataSource: _payload.dataSource,
      isPersonalized: _payload.isPersonalized,
      favoriteGenres: _payload.favoriteGenres,
      preferredLanguage: _payload.preferredLanguage,
      availableGenres: _payload.availableGenres,
      minBpm: _payload.minBpm,
      maxBpm: _payload.maxBpm,
      telemetry: _payload.telemetry,
      featuredDrop: updatedFeatured,
      nodes: _payload.nodes,
      edges: _payload.edges,
      creators: _payload.creators,
      quickBites: updatedBites,
      samplePrompts: _payload.samplePrompts,
    );
  }
}
