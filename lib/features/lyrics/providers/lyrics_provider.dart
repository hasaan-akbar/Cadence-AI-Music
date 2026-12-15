import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../../../shared/enums/music_language.dart';
import '../models/lyrics_model.dart';
import '../models/lyrics_version_model.dart';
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
  bool _showDualTranslation = false;
  LyricsOutputMode _outputMode = LyricsOutputMode.source;
  double _fontScale = 1.0;
  String? _errorMessage;
  String? _versionErrorMessage;
  int _requestToken = 0;
  int _versionsRequestToken = 0;

  LyricsModel? get lyrics => _lyrics;
  String? get loadedTrackId => _loadedTrackId;
  List<LyricsVersionModel> get personalVersions =>
      List.unmodifiable(_personalVersions);
  int get activeLineIndex => _activeLineIndex;
  double get activeLineProgress => _activeLineProgress;
  bool get isLoading => _isLoading;
  bool get isLoadingVersions => _isLoadingVersions;
  bool get isMutatingVersion => _isMutatingVersion;
  bool get isNotFound => _isNotFound;
  bool get isSessionExpired => _isSessionExpired;
  bool get showDualTranslation => _showDualTranslation;
  LyricsOutputMode get outputMode => _outputMode;
  double get fontScale => _fontScale;
  String? get errorMessage => _errorMessage;
  String? get versionErrorMessage => _versionErrorMessage;

  bool get hasLyrics => _lyrics != null && _lyrics!.lines.isNotEmpty;
  bool get isSynchronized => _lyrics?.hasReliableTimestamps ?? false;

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
        (_lyrics != null || _isNotFound) &&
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
    if (switchingTrack) {
      _lyrics = null;
      _personalVersions = const <LyricsVersionModel>[];
      _versionsTrackId = null;
      _activeLineIndex = -1;
      _activeLineProgress = 0.0;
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

  /// Synchronizes [activeLineIndex] and [activeLineProgress] to the real audio
  /// playback [position] using [LyricsSyncService].
  void syncToPosition(Duration position) {
    final prevIdx = _activeLineIndex;
    final prevProgress = _activeLineProgress;
    _applySync(position);
    if (_activeLineIndex != prevIdx ||
        (_activeLineProgress - prevProgress).abs() >= 0.02) {
      notifyListeners();
    }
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
    _personalVersions = const <LyricsVersionModel>[];
    _versionsTrackId = null;
    _activeLineIndex = -1;
    _activeLineProgress = 0.0;
    _isLoading = false;
    _isLoadingVersions = false;
    _isMutatingVersion = false;
    _isNotFound = false;
    _isSessionExpired = false;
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

  void _applySync(Duration position) {
    final current = _lyrics;
    if (current == null || !current.hasReliableTimestamps) {
      _activeLineIndex = -1;
      _activeLineProgress = 0.0;
      return;
    }
    final nextIdx = _syncService.findActiveLineIndex(
      current.lines,
      position,
      isSynchronized: current.isSynchronized,
    );
    _activeLineIndex = nextIdx;
    _activeLineProgress = nextIdx >= 0
        ? _syncService.computeLineProgress(current.lines, nextIdx, position)
        : 0.0;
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
