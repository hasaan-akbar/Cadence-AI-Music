import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../../../shared/enums/music_language.dart';
import '../models/lyrics_model.dart';
import '../repositories/lyrics_repository.dart';
import '../services/lyrics_sync_service.dart';

/// Manages lyrics loading, script/translation display mode, and real-time
/// timestamp synchronization via [LyricsSyncService] (SRS FR-LYR-01..11).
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
  int _activeLineIndex = -1;
  double _activeLineProgress = 0.0;
  bool _isLoading = false;
  bool _isNotFound = false;
  bool _isSessionExpired = false;
  bool _showDualTranslation = false;
  LyricsOutputMode _outputMode = LyricsOutputMode.source;
  double _fontScale = 1.0;
  String? _errorMessage;
  int _requestToken = 0;

  LyricsModel? get lyrics => _lyrics;
  String? get loadedTrackId => _loadedTrackId;
  int get activeLineIndex => _activeLineIndex;
  double get activeLineProgress => _activeLineProgress;
  bool get isLoading => _isLoading;
  bool get isNotFound => _isNotFound;
  bool get isSessionExpired => _isSessionExpired;
  bool get showDualTranslation => _showDualTranslation;
  LyricsOutputMode get outputMode => _outputMode;
  double get fontScale => _fontScale;
  String? get errorMessage => _errorMessage;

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
        // Honor SRS FR-LYR-05: default to Roman transliteration when available
        // for South Asian languages (Hindi/Urdu/Punjabi).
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
    _lyrics = null;
    _loadedTrackId = null;
    _activeLineIndex = -1;
    _activeLineProgress = 0.0;
    _isLoading = false;
    _isNotFound = false;
    _isSessionExpired = false;
    _errorMessage = null;
    notifyListeners();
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
