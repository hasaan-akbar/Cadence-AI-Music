import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../../../shared/enums/music_language.dart';
import '../../../shared/enums/playback_status.dart';
import '../../music_player/models/track_model.dart';
import '../models/lyrics_generation_models.dart';
import '../models/lyrics_identification_result.dart';
import '../models/lyrics_model.dart';
import '../models/lyrics_version_model.dart';
import '../models/user_lyrics_model.dart';
import '../repositories/lyrics_repository.dart';
import '../services/lyrics_sync_service.dart';
import '../services/track_lyrics_context_analyzer.dart';
import 'lyrics_generation_provider.dart';
import 'lyrics_playback_sync_provider.dart';
import 'personal_lyrics_library_provider.dart';

/// Backward-compatible facade and track-lyrics orchestrator for the Cadence AI
/// lyrics feature (SRS FR-LYR-01..11).
///
/// Delegates focused responsibilities with zero state duplication to:
/// - [LyricsPlaybackSyncProvider] (real-time playback synchronization & streams)
/// - [LyricsGenerationProvider] (AI original lyrics generation & transliteration)
/// - [PersonalLyricsLibraryProvider] (Stage 6 personal lyrics CRUD & pagination)
class LyricsProvider extends ChangeNotifier {
  LyricsProvider({
    LyricsRepository? repository,
    LyricsSyncService? syncService,
    this.readAccessToken,
    LyricsPlaybackSyncProvider? playbackSyncProvider,
    LyricsGenerationProvider? generationProvider,
    PersonalLyricsLibraryProvider? libraryProvider,
  }) : _repository = repository ?? LyricsRepository(),
       _ownsPlaybackSync = playbackSyncProvider == null,
       _ownsGeneration = generationProvider == null,
       _ownsLibrary = libraryProvider == null,
       _playbackSync =
           playbackSyncProvider ??
           LyricsPlaybackSyncProvider(syncService: syncService) {
    _generation =
        generationProvider ??
        LyricsGenerationProvider(
          repository: _repository,
          readAccessToken: readAccessToken,
          onSessionExpired: _markSessionExpired,
        );
    _library =
        libraryProvider ??
        PersonalLyricsLibraryProvider(
          repository: _repository,
          readAccessToken: readAccessToken,
          onSessionExpired: _markSessionExpired,
        );
    _playbackSync.addListener(_handleChildChanged);
    _generation.addListener(_handleChildChanged);
    _library.addListener(_handleChildChanged);
  }

  final LyricsRepository _repository;
  final Future<String?> Function()? readAccessToken;

  final bool _ownsPlaybackSync;
  final bool _ownsGeneration;
  final bool _ownsLibrary;
  final LyricsPlaybackSyncProvider _playbackSync;
  late final LyricsGenerationProvider _generation;
  late final PersonalLyricsLibraryProvider _library;
  bool _isDisposed = false;

  LyricsModel? _lyrics;
  String? _loadedTrackId;
  List<LyricsVersionModel> _personalVersions = const <LyricsVersionModel>[];
  String? _versionsTrackId;
  bool _isLoading = false;
  bool _isLoadingVersions = false;
  bool _isMutatingVersion = false;
  bool _isNotFound = false;
  bool _isSessionExpired = false;
  bool _isProviderUnavailable = false;
  bool _isInsufficientMetadata = false;
  LyricsIdentificationStatus? _identificationStatus;
  String? _identificationMessage;
  String? _attributionText;
  String? _externalLyricsUrl;
  bool _showDualTranslation = false;
  LyricsOutputMode _outputMode = LyricsOutputMode.source;
  double _fontScale = 1.0;
  String? _errorMessage;
  String? _versionErrorMessage;
  int _requestToken = 0;
  int _versionsRequestToken = 0;

  /// Focused child providers for callers that prefer narrow listening scopes.
  LyricsPlaybackSyncProvider get playbackSync => _playbackSync;
  LyricsGenerationProvider get generation => _generation;
  PersonalLyricsLibraryProvider get library => _library;

  // Track lyrics & versions getters
  LyricsModel? get lyrics => _lyrics;
  String? get loadedTrackId => _loadedTrackId;
  List<LyricsVersionModel> get personalVersions =>
      List.unmodifiable(_personalVersions);
  bool get isLoading => _isLoading;
  bool get isLoadingVersions => _isLoadingVersions;
  bool get isMutatingVersion => _isMutatingVersion;
  bool get isNotFound => _isNotFound;
  bool get isSessionExpired => _isSessionExpired;
  bool get isProviderUnavailable => _isProviderUnavailable;
  bool get isInsufficientMetadata => _isInsufficientMetadata;
  LyricsIdentificationStatus? get identificationStatus => _identificationStatus;
  String? get identificationMessage => _identificationMessage;
  String? get attributionText => _attributionText;
  String? get externalLyricsUrl => _externalLyricsUrl;
  bool get showDualTranslation => _showDualTranslation;
  LyricsOutputMode get outputMode => _outputMode;
  double get fontScale => _fontScale;
  String? get errorMessage => _errorMessage;
  String? get versionErrorMessage => _versionErrorMessage;
  bool get hasLyrics => _lyrics != null && _lyrics!.lines.isNotEmpty;

  // Delegated Phase 6 playback sync getters
  int get activeLineIndex => _playbackSync.activeLineIndex;
  double get activeLineProgress => _playbackSync.activeLineProgress;
  Duration get currentPlaybackPosition => _playbackSync.currentPlaybackPosition;
  int get nextLineIndex => _playbackSync.nextLineIndex;
  bool get hasValidTimestamps => _playbackSync.hasValidTimestamps;
  LyricsSyncStatus get syncStatus => _playbackSync.syncStatus;
  LyricsSyncSnapshot get syncSnapshot => _playbackSync.syncSnapshot;
  PlaybackStatus get playbackStatus => _playbackSync.playbackStatus;
  bool get isPlaybackPaused => _playbackSync.isPlaybackPaused;
  bool get hasPlaybackStreamBinding => _playbackSync.hasPlaybackStreamBinding;
  bool get isSynchronized => _playbackSync.isSynchronized;

  // Delegated Stage 3 & 5 generation & transliteration getters
  bool get isGenerating => _generation.isGenerating;
  String? get generatingTrackId => _generation.generatingTrackId;
  bool isGeneratingForTrack(String trackId) =>
      _generation.isGeneratingForTrack(trackId);
  LyricsGenerationResultModel? get generatedLyrics =>
      _generation.generatedLyrics;
  LyricsGenerationStatus? get generationStatus => _generation.generationStatus;
  String? get generationErrorMessage => _generation.generationErrorMessage;
  bool get isGenerationProviderUnavailable =>
      _generation.isGenerationProviderUnavailable;
  bool get isGenerationRateLimited => _generation.isGenerationRateLimited;
  bool get isGenerationInvalidRequest => _generation.isGenerationInvalidRequest;
  bool get hasGeneratedLyrics => _generation.hasGeneratedLyrics;

  bool get isTransliterating => _generation.isTransliterating;
  bool get preferRomanUrduDisplay => _generation.preferRomanUrduDisplay;
  bool get showGeneratedRomanUrdu => _generation.showGeneratedRomanUrdu;
  String? get generatedRomanUrduText => _generation.generatedRomanUrduText;
  String? get transliterationErrorMessage =>
      _generation.transliterationErrorMessage;
  List<String> get transliterationWarnings => _generation.transliterationWarnings;

  /// Returns derived Roman Urdu text for synchronized line [index] when
  /// transliterated in Stage 5, without mutating the original [LyricsModel].
  String? derivedRomanLineAt(int index) =>
      _generation.derivedRomanLineAt(_lyrics?.trackId, index);

  // Delegated Stage 6 personal lyrics library getters
  List<UserLyricsModel> get savedLyrics => _library.savedLyrics;
  bool get isLoadingSavedLyrics => _library.isLoadingSavedLyrics;
  bool get isLoadingMoreSavedLyrics => _library.isLoadingMoreSavedLyrics;
  bool get hasMoreSavedLyrics => _library.hasMoreSavedLyrics;
  int get savedLyricsTotal => _library.savedLyricsTotal;
  String get savedLyricsSearchQuery => _library.savedLyricsSearchQuery;
  String get savedLyricsSort => _library.savedLyricsSort;
  bool get favoritesOnlyFilter => _library.favoritesOnlyFilter;
  String? get savedLyricsErrorMessage => _library.savedLyricsErrorMessage;
  bool get isSavingUserLyrics => _library.isSavingUserLyrics;
  bool get isDeletingUserLyrics => _library.isDeletingUserLyrics;
  String? get userLyricsActionError => _library.userLyricsActionError;
  bool get versionConflictDetected => _library.versionConflictDetected;
  UserLyricsModel? get activeUserLyrics => _library.activeUserLyrics;

  void _handleChildChanged() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  void _markSessionExpired() {
    _isSessionExpired = true;
  }

  // ---------------------------------------------------------------------------
  // Track Lyrics Retrieval & Identification
  // ---------------------------------------------------------------------------

  /// Loads lyrics for [trackId] from the Dart backend and synchronizes the
  /// active line immediately when [initialPosition] is provided.
  Future<void> loadLyrics(
    String trackId, {
    Duration? initialPosition,
    bool force = false,
  }) async {
    final normalizedId = trackId.trim();
    if (normalizedId.isEmpty) {
      clear();
      return;
    }
    if (!force &&
        _loadedTrackId == normalizedId &&
        (_lyrics != null ||
            _isNotFound ||
            _isProviderUnavailable ||
            _isInsufficientMetadata) &&
        !_isLoading) {
      if (initialPosition != null) {
        syncToPosition(initialPosition);
      }
      return;
    }

    final token = ++_requestToken;
    final switchingTrack = _loadedTrackId != normalizedId;
    _loadedTrackId = normalizedId;
    _isLoading = true;
    _errorMessage = null;
    _isNotFound = false;
    _isSessionExpired = false;
    _isProviderUnavailable = false;
    _isInsufficientMetadata = false;
    _identificationStatus = null;
    _identificationMessage = null;
    _attributionText = null;
    _externalLyricsUrl = null;
    if (switchingTrack) {
      _lyrics = null;
      _personalVersions = const <LyricsVersionModel>[];
      _versionsTrackId = null;
      _playbackSync.setTrackLyrics(null, notify: false);
      if (_generation.isGenerating ||
          _generation.generationErrorMessage != null ||
          (_generation.generatedForTrackId != null &&
              _generation.generatedForTrackId != normalizedId)) {
        _generation.clearGeneratedLyrics();
      }
    }
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      final result = await _repository.getLyricsForTrack(
        normalizedId,
        accessToken: accessToken,
      );
      if (token != _requestToken) return;

      _lyrics = result;
      _isNotFound = result == null || result.lines.isEmpty;
      _errorMessage = null;
      _isSessionExpired = false;

      if (result != null) {
        _applyDefaultOutputMode(result);
      }
      _playbackSync.setTrackLyrics(
        result,
        initialPosition: result != null ? initialPosition : null,
        notify: false,
      );
    } on UnauthorizedNetworkException catch (e) {
      if (token != _requestToken) return;
      _isSessionExpired = true;
      _errorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _requestToken) return;
      _errorMessage = e.message;
    } catch (_) {
      if (token != _requestToken) return;
      _errorMessage = 'Unable to load lyrics right now. Please try again.';
    } finally {
      if (token == _requestToken) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Loads lyrics for the currently playing [track]: checks saved/canonical
  /// backend lyrics first, and if none exist and the user is authenticated,
  /// invokes Stage 2 song identification & retrieval (`POST /api/v1/lyrics/identify`).
  Future<void> loadLyricsForTrack(
    TrackModel track, {
    Duration? initialPosition,
    bool force = false,
  }) async {
    final normalizedId = track.id.trim();
    if (normalizedId.isEmpty) {
      clear();
      return;
    }
    if (!force &&
        _loadedTrackId == normalizedId &&
        (_lyrics != null ||
            _isNotFound ||
            _isProviderUnavailable ||
            _isInsufficientMetadata) &&
        !_isLoading) {
      if (initialPosition != null) {
        syncToPosition(initialPosition);
      }
      return;
    }

    await loadLyrics(
      normalizedId,
      initialPosition: initialPosition,
      force: force,
    );
    if (_loadedTrackId != normalizedId || hasLyrics || _isSessionExpired) {
      return;
    }

    if (_isNotFound && _errorMessage == null) {
      final accessToken = await _readTokenSafely();
      if (accessToken != null && accessToken.isNotEmpty) {
        await identifyLyricsForTrack(
          track,
          initialPosition: initialPosition,
          force: true,
        );
      }
    }
  }

  /// Identifies [track] and retrieves authorized lyrics via the Dart Shelf
  /// backend (`POST /api/v1/lyrics/identify`), deduplicating repeated requests
  /// for the same track and safely ignoring stale responses when the track changes.
  Future<void> identifyLyricsForTrack(
    TrackModel track, {
    Duration? initialPosition,
    bool force = false,
  }) async {
    final normalizedId = track.id.trim();
    if (normalizedId.isEmpty) {
      clear();
      return;
    }
    if (!force &&
        _loadedTrackId == normalizedId &&
        (_lyrics != null ||
            _identificationStatus != null ||
            _isProviderUnavailable ||
            _isInsufficientMetadata) &&
        !_isLoading) {
      if (initialPosition != null) {
        syncToPosition(initialPosition);
      }
      return;
    }

    final token = ++_requestToken;
    final switchingTrack = _loadedTrackId != normalizedId;
    _loadedTrackId = normalizedId;
    _isLoading = true;
    _errorMessage = null;
    _isNotFound = false;
    _isSessionExpired = false;
    _isProviderUnavailable = false;
    _isInsufficientMetadata = false;
    _identificationStatus = null;
    _identificationMessage = null;
    _attributionText = null;
    _externalLyricsUrl = null;
    if (switchingTrack) {
      _lyrics = null;
      _personalVersions = const <LyricsVersionModel>[];
      _versionsTrackId = null;
      _playbackSync.setTrackLyrics(null, notify: false);
      if (_generation.isGenerating ||
          _generation.generationErrorMessage != null ||
          (_generation.generatedForTrackId != null &&
              _generation.generatedForTrackId != normalizedId)) {
        _generation.clearGeneratedLyrics();
      }
    }

    if (!_hasUsableTrackMetadata(track)) {
      _isLoading = false;
      _isInsufficientMetadata = true;
      _identificationStatus = LyricsIdentificationStatus.insufficientMetadata;
      _identificationMessage =
          'Song title and artist metadata are incomplete for lyrics lookup.';
      notifyListeners();
      return;
    }

    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      if (token != _requestToken) return;
      if (accessToken == null || accessToken.isEmpty) {
        _isSessionExpired = true;
        _errorMessage = 'Please sign in to identify and retrieve lyrics.';
        return;
      }

      final result = await _repository.identifyLyricsForTrack(
        track: track,
        accessToken: accessToken,
      );
      if (token != _requestToken) return;

      _identificationStatus = result.status;
      _identificationMessage = result.message;
      _attributionText = result.attribution;
      _externalLyricsUrl = result.externalUrl;

      switch (result.status) {
        case LyricsIdentificationStatus.found:
          final model = result.toLyricsModel();
          if (model != null && model.lines.isNotEmpty) {
            _lyrics = model;
            _isNotFound = false;
            _applyDefaultOutputMode(model);
            _playbackSync.setTrackLyrics(
              model,
              initialPosition: initialPosition,
              notify: false,
            );
          } else {
            _lyrics = null;
            _playbackSync.setTrackLyrics(null, notify: false);
            _isNotFound = true;
          }
        case LyricsIdentificationStatus.notFound:
        case LyricsIdentificationStatus.languageMismatch:
        case LyricsIdentificationStatus.ambiguousMatch:
          _lyrics = null;
          _isNotFound = true;
        case LyricsIdentificationStatus.insufficientMetadata:
          _lyrics = null;
          _isInsufficientMetadata = true;
        case LyricsIdentificationStatus.providerUnavailable:
        case LyricsIdentificationStatus.providerRateLimited:
        case LyricsIdentificationStatus.providerError:
          _lyrics = null;
          _isProviderUnavailable = true;
          _errorMessage =
              result.message ??
              'Lyrics provider is temporarily unavailable. Please try again later.';
        case LyricsIdentificationStatus.notLicensed:
        case LyricsIdentificationStatus.notImplemented:
          _lyrics = null;
          _isNotFound = true;
      }
    } on UnauthorizedNetworkException catch (e) {
      if (token != _requestToken) return;
      _isSessionExpired = true;
      _errorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _requestToken) return;
      if (e.statusCode == 503 || e.statusCode == 504) {
        _isProviderUnavailable = true;
        _identificationStatus = LyricsIdentificationStatus.providerUnavailable;
      }
      _errorMessage = e.message;
    } catch (_) {
      if (token != _requestToken) return;
      _isProviderUnavailable = true;
      _errorMessage =
          'Lyrics provider is temporarily unavailable. Please try again.';
    } finally {
      if (token == _requestToken) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  static bool _hasUsableTrackMetadata(TrackModel track) {
    final title = track.title.trim().toLowerCase();
    final artist = track.artistName.trim().toLowerCase();
    const placeholders = <String>{
      '',
      'unknown',
      'unknown artist',
      'unknown title',
      'untitled',
      'untitled track',
    };
    return !placeholders.contains(title) && !placeholders.contains(artist);
  }

  // ---------------------------------------------------------------------------
  // Delegated Stage 3 & 5: AI Generation & Transliteration
  // ---------------------------------------------------------------------------

  Future<void> generateOriginalLyrics(LyricsGenerationRequestModel request) =>
      _generation.generateOriginalLyrics(request);

  /// One-click intelligent AI lyrics generation for the currently playing [track].
  ///
  /// Automatically analyzes track metadata (including local storage tracks) and
  /// optional lightweight local audio characteristics without asking the user
  /// any questions. Prevents duplicate simultaneous requests for the same track
  /// and discards stale results if the user switches tracks mid-generation.
  Future<LyricsModel?> generateLyricsForTrack(
    TrackModel track, {
    double? energy,
    double? tempoBpm,
    String? moodHint,
    Map<String, Object?>? audioFeatures,
  }) async {
    final normalizedId = track.id.trim();
    if (normalizedId.isEmpty) return null;
    if (_generation.isGeneratingForTrack(normalizedId)) return null;

    final token = ++_requestToken;
    _loadedTrackId = normalizedId;
    _errorMessage = null;
    _isProviderUnavailable = false;
    _isSessionExpired = false;

    final request = TrackLyricsContextAnalyzer.buildRequest(
      track,
      energy: energy,
      tempoBpm: tempoBpm,
      moodHint: moodHint,
      audioFeatures: audioFeatures,
    );

    final result = await _generation.generateOriginalLyrics(
      request,
      targetTrackId: normalizedId,
    );

    // Prevent lyrics from one song from ever appearing on another song.
    if (token != _requestToken || _loadedTrackId != normalizedId) {
      return null;
    }

    if (result == null || !result.hasGeneratedLyrics) {
      return null;
    }

    final model = result.toLyricsModel(trackId: normalizedId);
    if (model == null) return null;

    _lyrics = model;
    _isNotFound = false;
    _isInsufficientMetadata = false;
    _isProviderUnavailable = false;
    _errorMessage = null;
    _applyDefaultOutputMode(model);
    _playbackSync.setTrackLyrics(model, notify: false);
    notifyListeners();
    return model;
  }

  void clearGeneratedLyrics() => _generation.clearGeneratedLyrics();

  Future<void> setGeneratedRomanUrduMode(bool enableRoman) =>
      _generation.setGeneratedRomanUrduMode(enableRoman);

  /// Switches synchronized Urdu lyrics between Urdu script (`false`, RTL) and
  /// Roman Urdu (`true`, LTR) without altering playback position, LRC
  /// timestamps, or the original [LyricsModel].
  Future<void> setUrduSynchronizedScript({required bool useRomanUrdu}) async {
    final current = _lyrics;
    if (current == null || current.language.code != 'ur') return;

    if (!useRomanUrdu) {
      _outputMode = LyricsOutputMode.source;
      await _generation.prepareSyncedRomanUrduLines(
        current,
        useRomanUrdu: false,
        isStillCurrentTrack: () => _lyrics?.trackId == current.trackId,
        notifyOnComplete: false,
      );
      notifyListeners();
      return;
    }

    final ready = await _generation.prepareSyncedRomanUrduLines(
      current,
      useRomanUrdu: true,
      isStillCurrentTrack: () => _lyrics?.trackId == current.trackId,
      notifyOnComplete: false,
    );
    if (ready && _lyrics?.trackId == current.trackId) {
      _outputMode = LyricsOutputMode.roman;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Delegated Stage 6: Personal Lyrics Library (`user_lyrics`)
  // ---------------------------------------------------------------------------

  void clearUserLyricsErrors() => _library.clearUserLyricsErrors();

  Future<void> loadSavedLyrics({
    String? search,
    String? sort,
    bool? favoritesOnly,
    int limit = 20,
  }) => _library.loadSavedLyrics(
    search: search,
    sort: sort,
    favoritesOnly: favoritesOnly,
    limit: limit,
  );

  Future<void> loadMoreSavedLyrics({int limit = 20}) =>
      _library.loadMoreSavedLyrics(limit: limit);

  Future<UserLyricsModel?> fetchSavedLyricsById(String lyricsId) =>
      _library.fetchSavedLyricsById(lyricsId);

  Future<UserLyricsModel?> createUserLyrics(UserLyricsDraft draft) =>
      _library.createUserLyrics(draft);

  Future<UserLyricsModel?> updateUserLyrics({
    required String lyricsId,
    required UserLyricsDraft draft,
  }) => _library.updateUserLyrics(lyricsId: lyricsId, draft: draft);

  Future<bool> deleteUserLyrics(String lyricsId) =>
      _library.deleteUserLyrics(lyricsId);

  Future<UserLyricsModel?> toggleUserLyricsFavorite(
    String lyricsId, {
    required bool isFavorite,
  }) => _library.toggleUserLyricsFavorite(lyricsId, isFavorite: isFavorite);

  // ---------------------------------------------------------------------------
  // Track Personal Versions (`GET/POST/PUT/PATCH/DELETE .../versions`)
  // ---------------------------------------------------------------------------

  /// Loads saved personal lyric versions owned by the authenticated user for
  /// [trackId] (`GET /api/v1/lyrics/tracks/<trackId>/versions`).
  Future<void> loadPersonalVersions(
    String trackId, {
    bool force = false,
  }) async {
    final normalizedId = trackId.trim();
    if (normalizedId.isEmpty) return;
    if (!force && _versionsTrackId == normalizedId && !_isLoadingVersions) {
      return;
    }

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _versionsTrackId = normalizedId;
      _personalVersions = const <LyricsVersionModel>[];
      _versionErrorMessage = null;
      notifyListeners();
      return;
    }

    final token = ++_versionsRequestToken;
    _versionsTrackId = normalizedId;
    _isLoadingVersions = true;
    _versionErrorMessage = null;
    notifyListeners();

    try {
      final list = await _repository.listPersonalVersions(
        trackId: normalizedId,
        accessToken: accessToken,
      );
      if (token != _versionsRequestToken) return;
      _personalVersions = list;
      _versionErrorMessage = null;
    } on UnauthorizedNetworkException catch (e) {
      if (token != _versionsRequestToken) return;
      _isSessionExpired = true;
      _versionErrorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _versionsRequestToken) return;
      _versionErrorMessage = e.message;
    } catch (_) {
      if (token != _versionsRequestToken) return;
      _versionErrorMessage = 'Unable to load saved lyric versions.';
    } finally {
      if (token == _versionsRequestToken) {
        _isLoadingVersions = false;
        notifyListeners();
      }
    }
  }

  /// Reopens a previously saved personal [version] into the active viewer
  /// without duplicating any record in MongoDB (SRS FR-LYR-09).
  void selectPersonalVersion(
    LyricsVersionModel version, {
    Duration? currentPosition,
  }) {
    final snapshot = version.lyrics;
    if (snapshot == null) return;
    _lyrics = snapshot;
    _loadedTrackId = snapshot.trackId;
    _isNotFound = snapshot.lines.isEmpty;
    _applyDefaultOutputMode(snapshot);
    _playbackSync.setTrackLyrics(
      snapshot,
      initialPosition: currentPosition,
      notify: false,
    );
    notifyListeners();
  }

  /// Loads the preserved original/canonical lyrics for [trackId] (guest fetch
  /// without personal override) so the user can compare or revert from a
  /// personal version (SRS FR-LYR-08).
  Future<void> viewCanonicalLyrics(
    String trackId, {
    Duration? currentPosition,
  }) async {
    final normalizedId = trackId.trim();
    if (normalizedId.isEmpty) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final canonical = await _repository.getLyricsForTrack(normalizedId);
      if (canonical != null && canonical.lines.isNotEmpty) {
        _lyrics = canonical;
        _loadedTrackId = normalizedId;
        _isNotFound = false;
        _applyDefaultOutputMode(canonical);
        _playbackSync.setTrackLyrics(
          canonical,
          initialPosition: currentPosition,
          notify: false,
        );
      }
    } catch (_) {
      _errorMessage = 'Unable to load original lyrics right now.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Saves a new personal lyrics version (`POST /api/v1/lyrics/tracks/<trackId>/versions`).
  Future<LyricsModel?> saveNewPersonalVersion({
    required String trackId,
    required LyricsModel draft,
  }) async {
    if (_isMutatingVersion) return null;
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isSessionExpired = true;
      _versionErrorMessage = 'Sign in to save personal lyric versions.';
      notifyListeners();
      return null;
    }

    _isMutatingVersion = true;
    _versionErrorMessage = null;
    notifyListeners();
    try {
      final saved = await _repository.savePersonalVersion(
        trackId: trackId,
        draft: draft,
        accessToken: accessToken,
      );
      _lyrics = saved;
      _loadedTrackId = saved.trackId;
      _isNotFound = false;
      final versionEntry = LyricsVersionModel(
        versionId: saved.lyricsId,
        authorId: '',
        updatedAt: saved.updatedAt ?? DateTime.now().toUtc(),
        trackId: saved.trackId,
        versionName:
            saved.versionName ?? 'Personal Edit v${saved.versionNumber}',
        versionNumber: saved.versionNumber,
        lyrics: saved,
      );
      _personalVersions = <LyricsVersionModel>[
        versionEntry,
        ..._personalVersions.where((v) => v.versionId != saved.lyricsId),
      ];
      return saved;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _versionErrorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _versionErrorMessage = e.message;
      return null;
    } catch (_) {
      _versionErrorMessage =
          'Could not save personal lyrics version right now.';
      return null;
    } finally {
      _isMutatingVersion = false;
      notifyListeners();
    }
  }

  /// Updates an existing user-owned personal lyrics version in place
  /// (`PUT /api/v1/lyrics/tracks/<trackId>/versions/<lyricsId>`).
  Future<LyricsModel?> updateExistingPersonalVersion({
    required String trackId,
    required String lyricsId,
    required LyricsModel draft,
  }) async {
    if (_isMutatingVersion) return null;
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isSessionExpired = true;
      _versionErrorMessage = 'Sign in to update your personal lyric versions.';
      notifyListeners();
      return null;
    }

    _isMutatingVersion = true;
    _versionErrorMessage = null;
    notifyListeners();
    try {
      final updated = await _repository.updatePersonalVersion(
        trackId: trackId,
        lyricsId: lyricsId,
        draft: draft,
        accessToken: accessToken,
      );
      _lyrics = updated;
      _loadedTrackId = updated.trackId;
      _isNotFound = false;
      final versionEntry = LyricsVersionModel(
        versionId: updated.lyricsId,
        authorId: '',
        updatedAt: updated.updatedAt ?? DateTime.now().toUtc(),
        trackId: updated.trackId,
        versionName:
            updated.versionName ?? 'Personal Edit v${updated.versionNumber}',
        versionNumber: updated.versionNumber,
        lyrics: updated,
      );
      final exists = _personalVersions.any((v) => v.versionId == lyricsId);
      _personalVersions = exists
          ? _personalVersions
                .map((v) => v.versionId == lyricsId ? versionEntry : v)
                .toList(growable: false)
          : <LyricsVersionModel>[versionEntry, ..._personalVersions];
      return updated;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _versionErrorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _versionErrorMessage = e.message;
      return null;
    } catch (_) {
      _versionErrorMessage =
          'Could not update personal lyrics version right now.';
      return null;
    } finally {
      _isMutatingVersion = false;
      notifyListeners();
    }
  }

  /// Renames a user-owned personal lyric version via `PATCH`.
  Future<bool> renamePersonalVersion({
    required String trackId,
    required String lyricsId,
    required String newName,
  }) async {
    if (_isMutatingVersion) return false;
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isSessionExpired = true;
      _versionErrorMessage = 'Sign in to rename your saved lyric versions.';
      notifyListeners();
      return false;
    }

    _isMutatingVersion = true;
    _versionErrorMessage = null;
    notifyListeners();
    try {
      final updated = await _repository.renamePersonalVersion(
        trackId: trackId,
        lyricsId: lyricsId,
        versionName: newName.trim(),
        accessToken: accessToken,
      );
      _personalVersions = _personalVersions
          .map((v) => v.versionId == lyricsId ? updated : v)
          .toList(growable: false);
      if (_lyrics?.lyricsId == lyricsId && updated.lyrics != null) {
        _lyrics = updated.lyrics;
      }
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _versionErrorMessage = e.message;
      return false;
    } on NetworkException catch (e) {
      _versionErrorMessage = e.message;
      return false;
    } catch (_) {
      _versionErrorMessage = 'Could not rename lyric version right now.';
      return false;
    } finally {
      _isMutatingVersion = false;
      notifyListeners();
    }
  }

  /// Deletes a user-owned personal lyric version via `DELETE` and reloads
  /// canonical/next lyrics if the active version was deleted.
  Future<bool> deletePersonalVersion({
    required String trackId,
    required String lyricsId,
  }) async {
    if (_isMutatingVersion) return false;
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isSessionExpired = true;
      _versionErrorMessage = 'Sign in to delete your saved lyric versions.';
      notifyListeners();
      return false;
    }

    _isMutatingVersion = true;
    _versionErrorMessage = null;
    notifyListeners();
    try {
      await _repository.deletePersonalVersion(
        trackId: trackId,
        lyricsId: lyricsId,
        accessToken: accessToken,
      );
      final wasActive = _lyrics?.lyricsId == lyricsId;
      _personalVersions = _personalVersions
          .where((v) => v.versionId != lyricsId)
          .toList(growable: false);
      _isMutatingVersion = false;
      notifyListeners();

      if (wasActive) {
        await loadLyrics(trackId, force: true);
      }
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _versionErrorMessage = e.message;
      _isMutatingVersion = false;
      notifyListeners();
      return false;
    } on NetworkException catch (e) {
      _versionErrorMessage = e.message;
      _isMutatingVersion = false;
      notifyListeners();
      return false;
    } catch (_) {
      _versionErrorMessage = 'Could not delete lyric version right now.';
      _isMutatingVersion = false;
      notifyListeners();
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Delegated Phase 6: Playback Synchronization & Display Settings
  // ---------------------------------------------------------------------------

  void bindPlaybackStreams({
    required Stream<Duration> positionStream,
    Stream<PlaybackStatus>? statusStream,
    Stream<void>? completedStream,
  }) => _playbackSync.bindPlaybackStreams(
    positionStream: positionStream,
    statusStream: statusStream,
    completedStream: completedStream,
  );

  void unbindPlaybackStreams() => _playbackSync.unbindPlaybackStreams();

  /// Attaches a Stage 6 [UserLyricsModel] for real-time synchronization
  /// without mutating the source document.
  void attachUserLyricsForSync(
    UserLyricsModel userLyrics, {
    Duration? initialPosition,
  }) {
    _library.setActiveUserLyrics(userLyrics, notify: false);
    _playbackSync.attachUserLyricsForSync(
      userLyrics,
      initialPosition: initialPosition,
      notify: true,
    );
  }

  void onPlaybackStatusChanged(PlaybackStatus status) =>
      _playbackSync.onPlaybackStatusChanged(status);

  /// Resets synchronization state immediately when the active track changes
  /// and invalidates any in-flight async lyrics loads for the previous track.
  void onTrackChanged(String? nextTrackId) {
    final normalized = nextTrackId?.trim();
    if (normalized == _loadedTrackId && _loadedTrackId != null) return;
    _requestToken++;
    _lyrics = null;
    _loadedTrackId = normalized;
    _playbackSync.resetForTrackChange(notify: false);
    notifyListeners();
  }

  void syncToPosition(Duration position, {bool isSeek = false}) =>
      _playbackSync.syncToPosition(position, isSeek: isSeek);

  void updateActiveLine(int index) => _playbackSync.updateActiveLine(index);

  /// Toggles dual-line translation display when translations are available.
  void toggleDualTranslation() {
    if (_lyrics?.hasTranslations != true) return;
    _showDualTranslation = !_showDualTranslation;
    notifyListeners();
  }

  /// Selects script/output mode (`source`, `roman`, `translation`).
  void setOutputMode(LyricsOutputMode mode) {
    if (_outputMode == mode) return;
    _outputMode = mode;
    notifyListeners();
  }

  /// Adjusts lyrics font readability scale (`0.85` to `1.35`, SRS §18.5).
  void setFontScale(double scale) {
    final clamped = scale.clamp(0.85, 1.35);
    if ((_fontScale - clamped).abs() < 0.01) return;
    _fontScale = clamped;
    notifyListeners();
  }

  void clear() {
    _requestToken++;
    _versionsRequestToken++;
    _lyrics = null;
    _loadedTrackId = null;
    _personalVersions = const <LyricsVersionModel>[];
    _versionsTrackId = null;
    _playbackSync.resetForTrackChange(notify: false);
    _isLoading = false;
    _isLoadingVersions = false;
    _isMutatingVersion = false;
    _isNotFound = false;
    _isSessionExpired = false;
    _isProviderUnavailable = false;
    _isInsufficientMetadata = false;
    _identificationStatus = null;
    _identificationMessage = null;
    _attributionText = null;
    _externalLyricsUrl = null;
    _errorMessage = null;
    _versionErrorMessage = null;
    notifyListeners();
  }

  void _applyDefaultOutputMode(LyricsModel result) {
    final isSouthAsian =
        result.language == MusicLanguage.hindi ||
        result.language == MusicLanguage.urdu ||
        result.language == MusicLanguage.punjabi;
    if (isSouthAsian && result.hasRomanTransliteration) {
      _outputMode = LyricsOutputMode.roman;
    } else {
      _outputMode = result.outputMode;
    }
    if (!result.hasTranslations) {
      _showDualTranslation = false;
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

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _playbackSync.removeListener(_handleChildChanged);
    _generation.removeListener(_handleChildChanged);
    _library.removeListener(_handleChildChanged);
    if (_ownsPlaybackSync) _playbackSync.dispose();
    if (_ownsGeneration) _generation.dispose();
    if (_ownsLibrary) _library.dispose();
    super.dispose();
  }
}
