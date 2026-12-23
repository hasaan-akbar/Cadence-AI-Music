import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../../../shared/enums/music_language.dart';
import '../../../shared/enums/playback_status.dart';
import '../../music_player/models/track_model.dart';
import '../models/lyrics_generation_models.dart';
import '../models/lyrics_identification_result.dart';
import '../models/lyrics_transliteration_models.dart';
import '../models/lyrics_model.dart';
import '../models/lyrics_version_model.dart';
import '../models/user_lyrics_model.dart';
import '../repositories/lyrics_repository.dart';
import '../services/lyrics_sync_service.dart';

/// Manages lyrics loading, script/translation display mode, personal lyric
/// version lifecycle (SRS FR-LYR-08, FR-LYR-09), and real-time timestamp
/// synchronization via [LyricsSyncService] (SRS FR-LYR-01..11).
class LyricsProvider extends ChangeNotifier {
  LyricsProvider({
    LyricsRepository? repository,
    LyricsSyncService? syncService,
    this.readAccessToken,
  }) : _repository = repository ?? LyricsRepository(),
       _syncService = syncService ?? const LyricsSyncService();

  final LyricsRepository _repository;
  final LyricsSyncService _syncService;
  final Future<String?> Function()? readAccessToken;

  LyricsModel? _lyrics;
  String? _loadedTrackId;
  List<LyricsVersionModel> _personalVersions = const <LyricsVersionModel>[];
  String? _versionsTrackId;
  int _activeLineIndex = -1;
  double _activeLineProgress = 0.0;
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
  int _generationRequestToken = 0;
  int _transliterationToken = 0;
  int _savedLyricsRequestToken = 0;

  // Phase 6 Stage 1: Real-time synchronization state & stream subscriptions
  LyricsTimingIndex _timingIndex = LyricsTimingIndex.empty();
  LyricsSyncSnapshot _syncSnapshot = const LyricsSyncSnapshot();
  PlaybackStatus _playbackStatus = PlaybackStatus.idle;
  bool _syncingUserLyrics = false;
  StreamSubscription<Duration>? _positionStreamSub;
  StreamSubscription<PlaybackStatus>? _statusStreamSub;
  StreamSubscription<void>? _completedStreamSub;

  // Stage 6: Personal Lyrics Library & Editor Persistence state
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

  // Stage 3: Session-scoped AI original lyrics generation state
  bool _isGenerating = false;
  LyricsGenerationResultModel? _generatedLyrics;
  LyricsGenerationStatus? _generationStatus;
  String? _generationErrorMessage;
  bool _isGenerationProviderUnavailable = false;
  bool _isGenerationRateLimited = false;
  bool _isGenerationInvalidRequest = false;

  // Stage 5: Session-scoped Urdu ↔ Roman Urdu transliteration state & memory cache
  final Map<String, LyricsTransliterationResultModel> _transliterationCache =
      <String, LyricsTransliterationResultModel>{};
  final Map<String, List<String>> _syncedRomanLinesByTrack =
      <String, List<String>>{};
  bool _isTransliterating = false;
  bool _preferRomanUrduDisplay = false;
  bool _showGeneratedRomanUrdu = false;
  String? _generatedRomanUrduText;
  String? _transliterationErrorMessage;
  List<String> _transliterationWarnings = const <String>[];

  LyricsModel? get lyrics => _lyrics;
  String? get loadedTrackId => _loadedTrackId;
  List<LyricsVersionModel> get personalVersions =>
      List.unmodifiable(_personalVersions);
  int get activeLineIndex => _activeLineIndex;
  double get activeLineProgress => _activeLineProgress;
  Duration get currentPlaybackPosition => _syncSnapshot.position;
  int get nextLineIndex => _syncSnapshot.nextLineIndex;
  bool get hasValidTimestamps => _timingIndex.hasValidTimestamps;
  LyricsSyncStatus get syncStatus => _syncSnapshot.status;
  LyricsSyncSnapshot get syncSnapshot => _syncSnapshot;
  PlaybackStatus get playbackStatus => _playbackStatus;
  bool get isPlaybackPaused => _playbackStatus == PlaybackStatus.paused;
  bool get hasPlaybackStreamBinding => _positionStreamSub != null;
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

  bool get isGenerating => _isGenerating;
  LyricsGenerationResultModel? get generatedLyrics => _generatedLyrics;
  LyricsGenerationStatus? get generationStatus => _generationStatus;
  String? get generationErrorMessage => _generationErrorMessage;
  bool get isGenerationProviderUnavailable => _isGenerationProviderUnavailable;
  bool get isGenerationRateLimited => _isGenerationRateLimited;
  bool get isGenerationInvalidRequest => _isGenerationInvalidRequest;
  bool get hasGeneratedLyrics =>
      _generatedLyrics?.hasGeneratedLyrics ?? false;

  bool get isTransliterating => _isTransliterating;
  bool get preferRomanUrduDisplay => _preferRomanUrduDisplay;
  bool get showGeneratedRomanUrdu => _showGeneratedRomanUrdu;
  String? get generatedRomanUrduText => _generatedRomanUrduText;
  String? get transliterationErrorMessage => _transliterationErrorMessage;
  List<String> get transliterationWarnings =>
      List.unmodifiable(_transliterationWarnings);

  // Stage 6 getters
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

  /// Returns derived Roman Urdu text for synchronized line [index] when
  /// transliterated in Stage 5, without mutating the original [LyricsModel].
  String? derivedRomanLineAt(int index) {
    final trackId = _lyrics?.trackId;
    if (trackId == null) return null;
    final lines = _syncedRomanLinesByTrack[trackId];
    if (lines == null || index < 0 || index >= lines.length) return null;
    return lines[index];
  }

  bool get hasLyrics => _lyrics != null && _lyrics!.lines.isNotEmpty;
  bool get isSynchronized =>
      (_syncingUserLyrics && _timingIndex.hasValidTimestamps) ||
      (_lyrics?.hasReliableTimestamps ?? false);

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
      _syncingUserLyrics = false;
      _timingIndex = LyricsTimingIndex.empty();
      _personalVersions = const <LyricsVersionModel>[];
      _versionsTrackId = null;
      _resetSyncState();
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
      _syncingUserLyrics = false;
      _rebuildTimingIndex();
      _isNotFound = result == null || result.lines.isEmpty;
      _errorMessage = null;
      _isSessionExpired = false;

      if (result != null) {
        _applyDefaultOutputMode(result);
        if (initialPosition != null) {
          _applySync(initialPosition);
        }
      }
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

    // If canonical/personal lyrics were not found in MongoDB and the user is
    // authenticated, attempt Stage 2 identification via Python Lyrics Service.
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
      _syncingUserLyrics = false;
      _timingIndex = LyricsTimingIndex.empty();
      _personalVersions = const <LyricsVersionModel>[];
      _versionsTrackId = null;
      _resetSyncState();
    }

    // Check metadata completeness locally before hitting the network.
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
            _syncingUserLyrics = false;
            _rebuildTimingIndex();
            _isNotFound = false;
            _applyDefaultOutputMode(model);
            if (initialPosition != null) {
              _applySync(initialPosition);
            }
          } else {
            _lyrics = null;
            _syncingUserLyrics = false;
            _timingIndex = LyricsTimingIndex.empty();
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

  /// Generates original AI lyrics via the Dart Shelf backend
  /// (`POST /api/v1/lyrics/generate`) for Stage 3.
  ///
  /// Prevents duplicate concurrent submissions while a request is already in
  /// flight and keeps generated lyrics in session state only (no DB save).
  Future<void> generateOriginalLyrics(
    LyricsGenerationRequestModel request,
  ) async {
    if (_isGenerating) return;

    final trimmedTheme = request.theme.trim();
    if (trimmedTheme.length < 3) {
      _generationStatus = null;
      _isGenerationInvalidRequest = true;
      _isGenerationProviderUnavailable = false;
      _isGenerationRateLimited = false;
      _generationErrorMessage =
          'Please enter a song theme (at least 3 characters).';
      notifyListeners();
      return;
    }

    final token = ++_generationRequestToken;
    _isGenerating = true;
    _generationErrorMessage = null;
    _isGenerationProviderUnavailable = false;
    _isGenerationRateLimited = false;
    _isGenerationInvalidRequest = false;
    _generationStatus = null;
    _showGeneratedRomanUrdu = false;
    _generatedRomanUrduText = null;
    _transliterationErrorMessage = null;
    _transliterationWarnings = const <String>[];
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      if (token != _generationRequestToken) return;
      if (accessToken == null || accessToken.isEmpty) {
        _isSessionExpired = true;
        _generationErrorMessage = 'Please sign in to generate original lyrics.';
        return;
      }

      final result = await _repository.generateOriginalLyrics(
        request: request,
        accessToken: accessToken,
      );
      if (token != _generationRequestToken) return;

      _generationStatus = result.status;
      switch (result.status) {
        case LyricsGenerationStatus.generated:
          if (result.hasGeneratedLyrics) {
            _generatedLyrics = result;
            _generationErrorMessage = null;
          } else {
            _generationErrorMessage =
                'Generated lyrics were empty. Please try again.';
          }
        case LyricsGenerationStatus.providerUnavailable:
          _isGenerationProviderUnavailable = true;
          _generationErrorMessage =
              result.message ??
              'AI lyrics generation provider is temporarily unavailable.';
        case LyricsGenerationStatus.providerRateLimited:
          _isGenerationRateLimited = true;
          _generationErrorMessage =
              result.message ??
              'Generation rate limit reached. Please wait a moment and try again.';
        case LyricsGenerationStatus.policyRejected:
          _isGenerationInvalidRequest = true;
          _generationErrorMessage =
              result.message ??
              'Request was rejected by originality and copyright safeguards.';
        case LyricsGenerationStatus.providerError:
        case LyricsGenerationStatus.generationFailed:
          _generationErrorMessage =
              result.message ??
              'Unable to generate lyrics right now. Please try again.';
      }
    } on UnauthorizedNetworkException catch (e) {
      if (token != _generationRequestToken) return;
      _isSessionExpired = true;
      _generationErrorMessage = e.message;
    } on NetworkException catch (e) {
      if (token != _generationRequestToken) return;
      if (e.statusCode == 503 || e.statusCode == 504) {
        _isGenerationProviderUnavailable = true;
        _generationStatus = LyricsGenerationStatus.providerUnavailable;
      } else if (e.statusCode == 429) {
        _isGenerationRateLimited = true;
        _generationStatus = LyricsGenerationStatus.providerRateLimited;
      } else if (e.statusCode == 400 || e.statusCode == 422) {
        _isGenerationInvalidRequest = true;
      }
      _generationErrorMessage = e.message;
    } catch (_) {
      if (token != _generationRequestToken) return;
      _generationErrorMessage =
          'Unable to generate lyrics right now. Please try again.';
    } finally {
      if (token == _generationRequestToken) {
        _isGenerating = false;
        notifyListeners();
      }
    }
  }

  /// Clears session-scoped generated lyrics and cancels any in-flight result.
  void clearGeneratedLyrics() {
    _generationRequestToken++;
    _transliterationToken++;
    _isGenerating = false;
    _isTransliterating = false;
    _generatedLyrics = null;
    _generationStatus = null;
    _generationErrorMessage = null;
    _isGenerationProviderUnavailable = false;
    _isGenerationRateLimited = false;
    _isGenerationInvalidRequest = false;
    _showGeneratedRomanUrdu = false;
    _generatedRomanUrduText = null;
    _transliterationErrorMessage = null;
    _transliterationWarnings = const <String>[];
    notifyListeners();
  }

  /// Switches display of generated Urdu lyrics between Urdu script (`false`)
  /// and Roman Urdu (`true`) without modifying the original Urdu lyrics.
  Future<void> setGeneratedRomanUrduMode(bool enableRoman) async {
    final current = _generatedLyrics;
    if (current == null ||
        current.languageCode != 'ur' ||
        !current.hasGeneratedLyrics) {
      return;
    }

    _preferRomanUrduDisplay = enableRoman;
    _transliterationErrorMessage = null;
    if (!enableRoman) {
      _showGeneratedRomanUrdu = false;
      notifyListeners();
      return;
    }

    if (_generatedRomanUrduText != null &&
        _generatedRomanUrduText!.trim().isNotEmpty) {
      _showGeneratedRomanUrdu = true;
      notifyListeners();
      return;
    }

    final result = await _performTransliteration(
      LyricsTransliterationRequestModel(
        text: current.lyrics!,
        sourceLanguage: 'ur',
        sourceScript: 'Urdu',
        targetScript: 'Roman Urdu',
      ),
    );
    if (result != null && result.transliteratedText.trim().isNotEmpty) {
      _generatedRomanUrduText = result.transliteratedText;
      _showGeneratedRomanUrdu = true;
      notifyListeners();
    }
  }

  /// Switches synchronized Urdu lyrics between Urdu script (`false`, RTL) and
  /// Roman Urdu (`true`, LTR) without altering playback position, LRC
  /// timestamps, or the original [LyricsModel].
  Future<void> setUrduSynchronizedScript({required bool useRomanUrdu}) async {
    final current = _lyrics;
    if (current == null || current.language.code != 'ur') return;

    _preferRomanUrduDisplay = useRomanUrdu;
    _transliterationErrorMessage = null;
    if (!useRomanUrdu) {
      _outputMode = LyricsOutputMode.source;
      notifyListeners();
      return;
    }

    // Use existing pre-baked Roman text or already-cached derived lines if present.
    if (current.hasRomanTransliteration ||
        _syncedRomanLinesByTrack.containsKey(current.trackId)) {
      _outputMode = LyricsOutputMode.roman;
      notifyListeners();
      return;
    }

    final joinedLines = current.lines.map((line) => line.text).join('\n');
    final result = await _performTransliteration(
      LyricsTransliterationRequestModel(
        text: joinedLines,
        sourceLanguage: 'ur',
        sourceScript: 'Urdu',
        targetScript: 'Roman Urdu',
      ),
    );
    if (result == null) return;
    if (_lyrics?.trackId != current.trackId) return;

    final splitLines = result.transliteratedText.split('\n');
    if (splitLines.length == current.lines.length) {
      _syncedRomanLinesByTrack[current.trackId] = splitLines;
      _outputMode = LyricsOutputMode.roman;
      notifyListeners();
    } else {
      // Preserve line-count safety: pad or map cleanly without breaking LRC indices.
      final aligned = List<String>.generate(
        current.lines.length,
        (i) => i < splitLines.length ? splitLines[i] : current.lines[i].text,
        growable: false,
      );
      _syncedRomanLinesByTrack[current.trackId] = aligned;
      _outputMode = LyricsOutputMode.roman;
      notifyListeners();
    }
  }

  Future<LyricsTransliterationResultModel?> _performTransliteration(
    LyricsTransliterationRequestModel request,
  ) async {
    final cached = _transliterationCache[request.cacheKey];
    if (cached != null) {
      _transliterationWarnings = cached.warnings;
      _transliterationErrorMessage = null;
      return cached;
    }
    if (_isTransliterating) return null;

    final token = ++_transliterationToken;
    _isTransliterating = true;
    _transliterationErrorMessage = null;
    _transliterationWarnings = const <String>[];
    notifyListeners();

    try {
      final accessToken = await _readTokenSafely();
      if (token != _transliterationToken) return null;
      if (accessToken == null || accessToken.isEmpty) {
        _transliterationErrorMessage =
            'Sign in to transliterate Urdu lyrics into Roman Urdu.';
        return null;
      }

      final result = await _repository.transliterateText(
        request: request,
        accessToken: accessToken,
      );
      if (token != _transliterationToken) return null;

      _transliterationCache[request.cacheKey] = result;
      _transliterationWarnings = result.warnings;
      _transliterationErrorMessage = null;
      return result;
    } on NetworkException catch (e) {
      if (token != _transliterationToken) return null;
      _transliterationErrorMessage = e.message;
      return null;
    } catch (_) {
      if (token != _transliterationToken) return null;
      _transliterationErrorMessage =
          'Unable to transliterate lyrics right now. Showing original Urdu.';
      return null;
    } finally {
      if (token == _transliterationToken) {
        _isTransliterating = false;
        notifyListeners();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Stage 6: Personal Lyrics Library & Editor Persistence (`user_lyrics`)
  // ---------------------------------------------------------------------------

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
        _isSessionExpired = true;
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
      _isSessionExpired = true;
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
        _isSessionExpired = true;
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
      _isSessionExpired = true;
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
        _isSessionExpired = true;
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
      _isSessionExpired = true;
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
        _isSessionExpired = true;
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
      _isSessionExpired = true;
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
        _isSessionExpired = true;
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
      _isSessionExpired = true;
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
        _isSessionExpired = true;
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
      _isSessionExpired = true;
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
        _isSessionExpired = true;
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
      _isSessionExpired = true;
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

  /// Loads saved personal lyric versions owned by the authenticated user for
  /// [trackId] (`GET /api/v1/lyrics/tracks/<trackId>/versions`).
  ///
  /// When unauthenticated (guest), clears [personalVersions] without error.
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
    _syncingUserLyrics = false;
    _rebuildTimingIndex();
    _loadedTrackId = snapshot.trackId;
    _isNotFound = snapshot.lines.isEmpty;
    _applyDefaultOutputMode(snapshot);
    if (currentPosition != null) {
      _applySync(currentPosition);
    }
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
        _syncingUserLyrics = false;
        _rebuildTimingIndex();
        _loadedTrackId = normalizedId;
        _isNotFound = false;
        _applyDefaultOutputMode(canonical);
        if (currentPosition != null) {
          _applySync(currentPosition);
        }
      }
    } catch (_) {
      _errorMessage = 'Unable to load original lyrics right now.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Saves a new personal lyrics version (`POST /api/v1/lyrics/tracks/<trackId>/versions`)
  /// preserving canonical original lyrics unmodified (SRS FR-LYR-07..09, §6.3).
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
  ///
  /// Protected canonical lyrics are rejected both here and on the backend.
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

  /// Binds real audio playback streams directly to this provider, cancelling
  /// any previous subscriptions first so duplicate listeners or leaks never occur.
  void bindPlaybackStreams({
    required Stream<Duration> positionStream,
    Stream<PlaybackStatus>? statusStream,
    Stream<void>? completedStream,
  }) {
    unbindPlaybackStreams();
    _positionStreamSub = positionStream.listen((position) {
      syncToPosition(position);
    });
    if (statusStream != null) {
      _statusStreamSub = statusStream.listen(onPlaybackStatusChanged);
    }
    if (completedStream != null) {
      _completedStreamSub = completedStream.listen((_) {
        onPlaybackStatusChanged(PlaybackStatus.completed);
      });
    }
  }

  /// Cancels any active playback stream subscriptions cleanly.
  void unbindPlaybackStreams() {
    unawaited(_positionStreamSub?.cancel());
    unawaited(_statusStreamSub?.cancel());
    unawaited(_completedStreamSub?.cancel());
    _positionStreamSub = null;
    _statusStreamSub = null;
    _completedStreamSub = null;
  }

  /// Attaches a Stage 6 [UserLyricsModel] for real-time synchronization
  /// without mutating the source document.
  void attachUserLyricsForSync(
    UserLyricsModel userLyrics, {
    Duration? initialPosition,
  }) {
    _activeUserLyrics = userLyrics;
    _syncingUserLyrics = true;
    _timingIndex = _syncService.buildIndexFromUserLyrics(userLyrics);
    _resetSyncState();
    if (initialPosition != null) {
      _applySync(initialPosition);
    }
    notifyListeners();
  }

  /// Handles playback state transitions (`playing`, `paused`, `completed`, etc.)
  /// from [PlayerProvider] or a bound playback stream.
  void onPlaybackStatusChanged(PlaybackStatus status) {
    if (_playbackStatus == status) return;
    _playbackStatus = status;

    final prevSnapshot = _syncSnapshot;
    if (status == PlaybackStatus.paused) {
      if (_timingIndex.hasValidTimestamps && isSynchronized) {
        _syncSnapshot = _syncSnapshot.copyWith(status: LyricsSyncStatus.paused);
      }
    } else if (status == PlaybackStatus.completed) {
      _applySync(_syncSnapshot.position, isCompleted: true);
    } else if (status == PlaybackStatus.playing) {
      _applySync(_syncSnapshot.position);
    }

    if (_syncSnapshot.hasMeaningfulChangeFrom(prevSnapshot)) {
      notifyListeners();
    }
  }

  /// Resets synchronization state immediately when the active track changes
  /// and invalidates any in-flight async lyrics loads for the previous track.
  void onTrackChanged(String? nextTrackId) {
    final normalized = nextTrackId?.trim();
    if (normalized == _loadedTrackId && _loadedTrackId != null) return;
    _requestToken++;
    _lyrics = null;
    _loadedTrackId = normalized;
    _syncingUserLyrics = false;
    _timingIndex = LyricsTimingIndex.empty();
    _playbackStatus = PlaybackStatus.idle;
    _resetSyncState();
    notifyListeners();
  }

  /// Synchronizes [activeLineIndex], [nextLineIndex], [syncStatus], and
  /// [activeLineProgress] to the real audio playback [position] using
  /// `O(log n)` binary search in [LyricsSyncService].
  ///
  /// When playback is paused and [isSeek] is `false`, keeps the current line
  /// selected and ignores stray position ticks without notifying listeners.
  void syncToPosition(Duration position, {bool isSeek = false}) {
    if (_playbackStatus == PlaybackStatus.paused && !isSeek) {
      return;
    }
    final prevSnapshot = _syncSnapshot;
    _applySync(
      position,
      isPaused: _playbackStatus == PlaybackStatus.paused,
      isCompleted: _playbackStatus == PlaybackStatus.completed && !isSeek,
    );
    if (_syncSnapshot.hasMeaningfulChangeFrom(prevSnapshot)) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unbindPlaybackStreams();
    super.dispose();
  }

  /// Direct setter kept backward-compatible for callers/tests.
  void updateActiveLine(int index) {
    if (_activeLineIndex != index) {
      _activeLineIndex = index;
      notifyListeners();
    }
  }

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
    _syncingUserLyrics = false;
    _timingIndex = LyricsTimingIndex.empty();
    _playbackStatus = PlaybackStatus.idle;
    _personalVersions = const <LyricsVersionModel>[];
    _versionsTrackId = null;
    _resetSyncState();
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

  void _rebuildTimingIndex() {
    final current = _lyrics;
    if (current == null || current.lines.isEmpty) {
      _timingIndex = LyricsTimingIndex.empty();
    } else {
      _timingIndex = _syncService.buildIndex(current.lines);
    }
  }

  void _resetSyncState() {
    _activeLineIndex = -1;
    _activeLineProgress = 0.0;
    _syncSnapshot = LyricsSyncSnapshot(
      hasValidTimestamps: _timingIndex.hasValidTimestamps,
      isSynchronized: isSynchronized,
      status: _timingIndex.hasValidTimestamps
          ? LyricsSyncStatus.waitingForFirstLine
          : LyricsSyncStatus.idle,
    );
  }

  void _applySync(
    Duration position, {
    bool isPaused = false,
    bool isCompleted = false,
  }) {
    final current = _lyrics;
    if (!_syncingUserLyrics &&
        (current == null || !current.hasReliableTimestamps)) {
      _activeLineIndex = -1;
      _activeLineProgress = 0.0;
      _syncSnapshot = LyricsSyncSnapshot(
        position: position.isNegative ? Duration.zero : position,
        activeLineIndex: -1,
        nextLineIndex: -1,
        lineProgress: 0.0,
        hasValidTimestamps: false,
        isSynchronized: false,
        status: current == null
            ? LyricsSyncStatus.idle
            : LyricsSyncStatus.unsynchronized,
      );
      return;
    }

    if (!_syncingUserLyrics &&
        current != null &&
        _timingIndex.lineCount != current.lines.length) {
      _rebuildTimingIndex();
    }

    final snapshot = _syncService.evaluate(
      index: _timingIndex,
      position: position,
      isSynchronized: isSynchronized,
      isPaused: isPaused,
      isCompleted: isCompleted,
    );
    _syncSnapshot = snapshot;
    _activeLineIndex = snapshot.activeLineIndex;
    _activeLineProgress = snapshot.lineProgress;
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
