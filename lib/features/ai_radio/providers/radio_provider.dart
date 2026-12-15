import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../../music_player/models/track_model.dart';
import '../models/radio_station_model.dart';
import '../repositories/radio_repository.dart';

/// State provider for AI Radio stations, category filtering, custom station
/// synthesis, and station queue resolution (SRS Screen 03, FR-PLAY-01..06).
class RadioProvider extends ChangeNotifier {
  RadioProvider({RadioRepository? repository, this.readAccessToken})
    : _repository = repository ?? RadioRepository();

  final RadioRepository _repository;
  final Future<String?> Function()? readAccessToken;

  List<RadioStationModel> _stations = const <RadioStationModel>[];
  RadioStationModel? _featuredStation;
  List<RadioCategorySummary> _categories = const <RadioCategorySummary>[];
  String _activeCategory = 'all';

  RadioStationModel? _activeStation;
  List<TrackModel> _activeStationTracks = const <TrackModel>[];

  RadioStationModel? _detailStation;
  List<TrackModel> _detailTracks = const <TrackModel>[];
  String? _loadedDetailStationId;
  bool _isDetailLoading = false;
  bool _isDetailRefreshing = false;
  bool _isDetailSessionExpired = false;
  String? _detailErrorMessage;
  int _detailLoadToken = 0;

  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _hasLoaded = false;
  bool _isTuning = false;
  String? _tuningStationId;
  bool _isCreating = false;
  bool _isAuthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  String? _actionErrorMessage;
  int _loadToken = 0;

  List<RadioStationModel> get stations => List.unmodifiable(_stations);
  RadioStationModel? get featuredStation => _featuredStation;
  List<RadioCategorySummary> get categories => List.unmodifiable(_categories);
  String get activeCategory => _activeCategory;
  RadioStationModel? get activeStation => _activeStation;
  List<TrackModel> get activeStationTracks =>
      List.unmodifiable(_activeStationTracks);

  RadioStationModel? get detailStation => _detailStation;
  List<TrackModel> get detailTracks => List.unmodifiable(_detailTracks);
  String? get loadedDetailStationId => _loadedDetailStationId;
  bool get isDetailLoading => _isDetailLoading;
  bool get isDetailRefreshing => _isDetailRefreshing;
  bool get isDetailSessionExpired => _isDetailSessionExpired;
  String? get detailErrorMessage => _detailErrorMessage;

  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get hasLoaded => _hasLoaded;
  bool get isTuning => _isTuning;
  String? get tuningStationId => _tuningStationId;
  bool get isCreating => _isCreating;
  bool get isAuthenticated => _isAuthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;
  String? get actionErrorMessage => _actionErrorMessage;

  List<RadioStationModel> get artistStations => _stations
      .where((s) => s.category == 'artist_radio')
      .toList(growable: false);

  List<RadioStationModel> get customStations => _stations
      .where((s) => s.category == 'custom' || s.isOwned)
      .toList(growable: false);

  List<RadioStationModel> get curatedStations => _stations
      .where((s) => s.category != 'artist_radio' && s.category != 'custom')
      .toList(growable: false);

  /// Loads AI Radio stations for the active category from the Dart backend.
  Future<void> loadStations({bool refresh = false}) async {
    final token = ++_loadToken;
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
      final payload = await _repository.fetchStationsHub(
        category: _activeCategory,
        accessToken: accessToken,
      );
      if (token != _loadToken) return;

      _stations = payload.stations;
      _featuredStation = payload.featured;
      _categories = payload.categories;
      _isAuthenticated = payload.isAuthenticated;
      _hasLoaded = true;
      _errorMessage = null;
      _isSessionExpired = false;
    } on UnauthorizedNetworkException catch (e) {
      if (token != _loadToken) return;
      _isSessionExpired = true;
      _errorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _loadToken) return;
      _errorMessage = e.message;
    } catch (_) {
      if (token != _loadToken) return;
      _errorMessage = 'Unable to load radio stations right now. Please check your connection.';
    } finally {
      if (token == _loadToken) {
        _isLoading = false;
        _isRefreshing = false;
        notifyListeners();
      }
    }
  }

  /// Switches the selected station category filter and refreshes from backend.
  Future<void> selectCategory(String categoryKey) async {
    if (_activeCategory == categoryKey && _hasLoaded) return;
    _activeCategory = categoryKey;
    await loadStations(refresh: _hasLoaded);
  }

  /// Updates the locally selected station reference.
  void selectStation(RadioStationModel station) {
    _activeStation = station;
    notifyListeners();
  }

  /// Marks [station] and its resolved [tracks] as the active playing radio
  /// station without triggering a duplicate backend request.
  void markStationActive(
    RadioStationModel station, {
    List<TrackModel>? tracks,
  }) {
    _activeStation = station;
    if (tracks != null) {
      _activeStationTracks = List<TrackModel>.unmodifiable(tracks);
    }
    notifyListeners();
  }

  /// Loads full station metadata and playable canonical track rotation from
  /// `GET /api/v1/radio/stations/<stationId>` for the Radio Station Details
  /// screen without disrupting the currently playing station.
  Future<void> loadStationDetails(
    String stationId, {
    RadioStationModel? initialStation,
    bool refresh = false,
  }) async {
    final trimmedId = stationId.trim();
    if (trimmedId.isEmpty) {
      _detailErrorMessage = 'Invalid radio station identifier.';
      _isDetailLoading = false;
      _isDetailRefreshing = false;
      notifyListeners();
      return;
    }

    final token = ++_detailLoadToken;
    final isSameStation = _loadedDetailStationId == trimmedId;

    if (!isSameStation) {
      _detailStation = initialStation ?? _findCachedStationById(trimmedId);
      _detailTracks = _activeStation?.id == trimmedId
          ? _activeStationTracks
          : const <TrackModel>[];
    } else if (initialStation != null && _detailStation == null) {
      _detailStation = initialStation;
    }

    _detailErrorMessage = null;
    _isDetailSessionExpired = false;
    if (refresh && isSameStation && _detailStation != null) {
      _isDetailRefreshing = true;
    } else {
      _isDetailLoading = true;
    }
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      final payload = await _repository.fetchStationTracks(
        trimmedId,
        accessToken: accessToken,
      );
      if (token != _detailLoadToken) return;

      _detailStation = payload.station;
      _detailTracks = payload.tracks;
      _loadedDetailStationId = payload.station.id.isNotEmpty
          ? payload.station.id
          : trimmedId;
      _detailErrorMessage = null;
      _isDetailSessionExpired = false;
    } on UnauthorizedNetworkException catch (e) {
      if (token != _detailLoadToken) return;
      _isDetailSessionExpired = true;
      _detailErrorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _detailLoadToken) return;
      _detailErrorMessage = e.message;
    } catch (_) {
      if (token != _detailLoadToken) return;
      _detailErrorMessage = 'Unable to load station details right now. Please check your connection.';
    } finally {
      if (token == _detailLoadToken) {
        _isDetailLoading = false;
        _isDetailRefreshing = false;
        notifyListeners();
      }
    }
  }

  RadioStationModel? _findCachedStationById(String stationId) {
    if (_activeStation?.id == stationId) return _activeStation;
    if (_featuredStation?.id == stationId) return _featuredStation;
    for (final s in _stations) {
      if (s.id == stationId) return s;
    }
    return null;
  }

  /// Fetches the playable canonical track queue for [station] from
  /// `GET /api/v1/radio/stations/<stationId>` and updates [activeStation] and
  /// [activeStationTracks].
  ///
  /// Returns the resolved playback payload on success or `null` on failure.
  Future<RadioStationPlaybackPayload?> tuneInStation(
    RadioStationModel station,
  ) async {
    if (_isTuning) return null;
    _isTuning = true;
    _tuningStationId = station.id;
    _actionErrorMessage = null;
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      final payload = await _repository.fetchStationTracks(
        station.id,
        accessToken: accessToken,
      );
      _activeStation = payload.station;
      _activeStationTracks = payload.tracks;
      if (payload.tracks.isEmpty) {
        _actionErrorMessage =
            'No playable tracks are currently available for "${station.name}".';
      }
      return payload;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _actionErrorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _actionErrorMessage = e.message;
      return null;
    } catch (_) {
      _actionErrorMessage =
          'Unable to tune into "${station.name}" right now. Please try again.';
      return null;
    } finally {
      _isTuning = false;
      _tuningStationId = null;
      notifyListeners();
    }
  }

  /// Synthesizes and persists a private custom prompt radio station via
  /// `POST /api/v1/radio/stations` (requires authenticated session).
  Future<RadioStationPlaybackPayload?> createCustomStation({
    required String prompt,
    String? name,
    int noveltyRatio = 68,
    int minBpm = 90,
    int maxBpm = 130,
  }) async {
    final trimmed = prompt.trim();
    if (trimmed.length < 3) {
      _actionErrorMessage =
          'Enter at least 3 characters to synthesize a station.';
      notifyListeners();
      return null;
    }
    if (_isCreating) return null;

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _actionErrorMessage =
          'Sign in to synthesize and save custom radio stations.';
      notifyListeners();
      return null;
    }

    _isCreating = true;
    _actionErrorMessage = null;
    notifyListeners();

    try {
      final payload = await _repository.createCustomStation(
        prompt: trimmed,
        name: name,
        noveltyRatio: noveltyRatio,
        minBpm: minBpm,
        maxBpm: maxBpm,
        accessToken: accessToken,
      );
      _activeStation = payload.station;
      _activeStationTracks = payload.tracks;
      _stations = <RadioStationModel>[
        payload.station,
        ..._stations.where((s) => s.id != payload.station.id),
      ];
      _isAuthenticated = true;
      return payload;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _actionErrorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _actionErrorMessage = e.message;
      return null;
    } catch (_) {
      _actionErrorMessage =
          'Could not synthesize a custom station right now. Please try again.';
      return null;
    } finally {
      _isCreating = false;
      notifyListeners();
    }
  }

  /// Deletes an owned custom radio station via `DELETE /api/v1/radio/stations/<id>`.
  Future<bool> deleteCustomStation(String stationId) async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _actionErrorMessage = 'Sign in to manage your custom radio stations.';
      notifyListeners();
      return false;
    }

    _actionErrorMessage = null;
    try {
      await _repository.deleteCustomStation(
        stationId: stationId,
        accessToken: accessToken,
      );
      _stations = _stations
          .where((s) => s.id != stationId)
          .toList(growable: false);
      if (_activeStation?.id == stationId) {
        _activeStation = null;
        _activeStationTracks = const <TrackModel>[];
      }
      if (_detailStation?.id == stationId ||
          _loadedDetailStationId == stationId) {
        _detailStation = null;
        _detailTracks = const <TrackModel>[];
        _loadedDetailStationId = null;
      }
      notifyListeners();
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _actionErrorMessage = e.message;
      notifyListeners();
      return false;
    } on NetworkException catch (e) {
      _actionErrorMessage = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      _actionErrorMessage = 'Could not delete station right now.';
      notifyListeners();
      return false;
    }
  }

  void clearForSignOut() {
    _loadToken++;
    _stations = _stations.where((s) => !s.isOwned).toList(growable: false);
    if (_activeStation?.isOwned == true) {
      _activeStation = null;
      _activeStationTracks = const <TrackModel>[];
    }
    if (_detailStation?.isOwned == true) {
      _detailLoadToken++;
      _detailStation = null;
      _detailTracks = const <TrackModel>[];
      _loadedDetailStationId = null;
      _detailErrorMessage = null;
      _isDetailSessionExpired = false;
    }
    _isAuthenticated = false;
    _isSessionExpired = false;
    _activeCategory = 'all';
    _actionErrorMessage = null;
    notifyListeners();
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
