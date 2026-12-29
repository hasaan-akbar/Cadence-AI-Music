import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/lyrics_generation_models.dart';
import '../models/lyrics_model.dart';
import '../models/lyrics_transliteration_models.dart';
import '../repositories/lyrics_repository.dart';

/// Focused provider managing Phase 5 Stage 3 session-scoped AI original lyrics
/// generation and Stage 5 Urdu <-> Roman Urdu transliteration & caching.
///
/// Designed to work both standalone and composed inside [LyricsProvider] as a
/// single source of truth with zero duplicated state.
class LyricsGenerationProvider extends ChangeNotifier {
  LyricsGenerationProvider({
    LyricsRepository? repository,
    this.readAccessToken,
    this.onSessionExpired,
  }) : _repository = repository ?? LyricsRepository();

  final LyricsRepository _repository;
  final Future<String?> Function()? readAccessToken;
  final VoidCallback? onSessionExpired;

  int _generationRequestToken = 0;
  int _transliterationToken = 0;

  // Stage 3: Session-scoped AI original lyrics generation state
  bool _isGenerating = false;
  String? _generatingTrackId;
  String? _generatingLanguage;
  LyricsGenerationResultModel? _generatedLyrics;
  String? _generatedForTrackId;
  LyricsGenerationStatus? _generationStatus;
  String? _generationErrorMessage;
  bool _isGenerationProviderUnavailable = false;
  bool _isGenerationRateLimited = false;
  bool _isGenerationInvalidRequest = false;

  // Stage 5 & 10.8: Bounded LRU Urdu <-> Roman Urdu transliteration cache
  static const int _maxTransliterationCacheEntries = 40;
  final LinkedHashMap<String, LyricsTransliterationResultModel>
  _transliterationCache =
      LinkedHashMap<String, LyricsTransliterationResultModel>();
  final LinkedHashMap<String, List<String>> _syncedRomanLinesByTrack =
      LinkedHashMap<String, List<String>>();
  bool _isTransliterating = false;
  bool _preferRomanUrduDisplay = false;
  bool _showGeneratedRomanUrdu = false;
  String? _generatedRomanUrduText;
  String? _transliterationErrorMessage;
  List<String> _transliterationWarnings = const <String>[];

  bool get isGenerating => _isGenerating;
  String? get generatingTrackId => _generatingTrackId;
  String? get generatingLanguage => _generatingLanguage;
  String? get generatedForTrackId => _generatedForTrackId;
  bool isGeneratingForTrack(String trackId, {String? displayLanguage}) {
    if (!_isGenerating || _generatingTrackId != trackId.trim()) return false;
    if (displayLanguage == null || displayLanguage.trim().isEmpty) return true;
    return _generatingLanguage == displayLanguage.trim().toLowerCase();
  }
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

  /// Returns derived Roman Urdu text for synchronized line [index] of [trackId]
  /// when transliterated in Stage 5, without mutating the original [LyricsModel].
  String? derivedRomanLineAt(String? trackId, int index) {
    if (trackId == null) return null;
    final lines = _syncedRomanLinesByTrack[trackId];
    if (lines == null || index < 0 || index >= lines.length) return null;
    return lines[index];
  }

  /// Generates original lyrics via `POST /api/v1/lyrics/generate`.
  ///
  /// Prevents duplicate concurrent submissions while a request is already in
  /// flight and keeps generated lyrics in session state only (no DB save).
  Future<LyricsGenerationResultModel?> generateOriginalLyrics(
    LyricsGenerationRequestModel request, {
    String? targetTrackId,
    bool isExplicitLanguageOverride = false,
  }) async {
    final normalizedTrackId =
        (targetTrackId ?? request.trackContext?.trackId)?.trim();
    final requestedLang = (request.displayLanguage ?? request.language)
        .trim()
        .toLowerCase();
    if (_isGenerating) {
      final sameTrack =
          normalizedTrackId == null ||
          normalizedTrackId.isEmpty ||
          _generatingTrackId == normalizedTrackId;
      final sameLang =
          _generatingLanguage == null || _generatingLanguage == requestedLang;
      if (sameTrack && sameLang) {
        return null;
      }
    }

    final trimmedTheme = request.theme?.trim() ?? '';
    if (!request.isAutoAnalyze && trimmedTheme.length < 3) {
      _generationStatus = null;
      _isGenerationInvalidRequest = true;
      _isGenerationProviderUnavailable = false;
      _isGenerationRateLimited = false;
      _generationErrorMessage =
          'Please enter a song theme (at least 3 characters).';
      notifyListeners();
      return null;
    }

    final token = ++_generationRequestToken;
    _isGenerating = true;
    _generatingTrackId = normalizedTrackId;
    _generatingLanguage = requestedLang.isNotEmpty ? requestedLang : null;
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
      if (token != _generationRequestToken) return null;
      if (accessToken == null || accessToken.isEmpty) {
        onSessionExpired?.call();
        _generationErrorMessage = 'Please sign in to generate original lyrics.';
        return null;
      }

      final result = await _repository.generateOriginalLyrics(
        request: request,
        accessToken: accessToken,
      );
      if (token != _generationRequestToken) return null;

      _generationStatus = result.status;
      switch (result.status) {
        case LyricsGenerationStatus.generated:
          if (result.hasGeneratedLyrics) {
            final requestedDisplay =
                request.displayLanguage?.trim().toLowerCase();
            final requestedSource =
                request.sourceLanguage?.trim().toLowerCase();
            final returnedDisplay =
                result.effectiveDisplayLanguage.trim().toLowerCase();
            if (requestedDisplay != null &&
                requestedDisplay.isNotEmpty &&
                returnedDisplay.isNotEmpty) {
              // When the user explicitly selected a language override, the
              // returned language MUST match it exactly (keeping `roman_ur`
              // strictly distinct from both `en` and `ur`).
              // When language was auto-detected (no explicit override), accept
              // either the resolved displayLanguage or the detected
              // sourceLanguage (e.g. `ur` for an Urdu track), while still
              // strictly rejecting silent English fallbacks or unrelated
              // languages.
              final allowedLanguages = isExplicitLanguageOverride
                  ? <String>{requestedDisplay}
                  : <String>{
                      requestedDisplay,
                      if (requestedSource != null && requestedSource.isNotEmpty)
                        requestedSource,
                    };
              if (!allowedLanguages.contains(returnedDisplay)) {
                final expectedLabel = LyricsGenerationPresets.findLanguage(
                  requestedDisplay,
                ).name;
                _generationStatus = LyricsGenerationStatus.generationFailed;
                _generationErrorMessage =
                    '$expectedLabel lyrics generation failed (received ${result.language} instead). Please try again.';
                return null;
              }
            }
            _generatedLyrics = result;
            _generatedForTrackId = normalizedTrackId;
            _generationErrorMessage = null;
            return result;
          } else {
            _generationErrorMessage =
                'Generated lyrics were empty. Please try again.';
            return null;
          }
        case LyricsGenerationStatus.providerUnavailable:
          _isGenerationProviderUnavailable = true;
          _generationErrorMessage =
              result.message ??
              'AI lyrics generation provider is temporarily unavailable.';
          return null;
        case LyricsGenerationStatus.providerRateLimited:
          _isGenerationRateLimited = true;
          _generationErrorMessage =
              result.message ??
              'Generation rate limit reached. Please wait a moment and try again.';
          return null;
        case LyricsGenerationStatus.policyRejected:
          _isGenerationInvalidRequest = true;
          _generationErrorMessage =
              result.message ??
              'Request was rejected by originality and copyright safeguards.';
          return null;
        case LyricsGenerationStatus.providerError:
        case LyricsGenerationStatus.generationFailed:
          _generationErrorMessage =
              result.message ??
              'Unable to generate lyrics right now. Please try again.';
          return null;
      }
    } on UnauthorizedNetworkException catch (e) {
      if (token != _generationRequestToken) return null;
      onSessionExpired?.call();
      _generationErrorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      if (token != _generationRequestToken) return null;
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
      return null;
    } catch (_) {
      if (token != _generationRequestToken) return null;
      _generationErrorMessage =
          'Unable to generate lyrics right now. Please try again.';
      return null;
    } finally {
      if (token == _generationRequestToken) {
        _isGenerating = false;
        _generatingTrackId = null;
        _generatingLanguage = null;
        notifyListeners();
      }
    }
  }

  /// Clears session-scoped generated lyrics and cancels any in-flight result.
  void clearGeneratedLyrics() {
    _generationRequestToken++;
    _transliterationToken++;
    _isGenerating = false;
    _generatingTrackId = null;
    _generatingLanguage = null;
    _isTransliterating = false;
    _generatedLyrics = null;
    _generatedForTrackId = null;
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

  /// Ensures synchronized Urdu lines for [current] have Roman Urdu equivalents
  /// cached without altering playback position, LRC timestamps, or [current].
  ///
  /// Returns `true` if Roman Urdu lines are ready for display (either pre-baked,
  /// cached, or newly transliterated).
  Future<bool> prepareSyncedRomanUrduLines(
    LyricsModel current, {
    required bool useRomanUrdu,
    required bool Function() isStillCurrentTrack,
    bool notifyOnComplete = true,
  }) async {
    _preferRomanUrduDisplay = useRomanUrdu;
    _transliterationErrorMessage = null;
    if (!useRomanUrdu) {
      if (notifyOnComplete) notifyListeners();
      return false;
    }

    if (current.hasRomanTransliteration ||
        _syncedRomanLinesByTrack.containsKey(current.trackId)) {
      if (notifyOnComplete) notifyListeners();
      return true;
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
    if (result == null) return false;
    if (!isStillCurrentTrack()) return false;

    final splitLines = result.transliteratedText.split('\n');
    if (splitLines.length == current.lines.length) {
      _syncedRomanLinesByTrack[current.trackId] = splitLines;
    } else {
      final aligned = List<String>.generate(
        current.lines.length,
        (i) => i < splitLines.length ? splitLines[i] : current.lines[i].text,
        growable: false,
      );
      _syncedRomanLinesByTrack[current.trackId] = aligned;
    }
    if (notifyOnComplete) notifyListeners();
    return true;
  }

  Future<LyricsTransliterationResultModel?> _performTransliteration(
    LyricsTransliterationRequestModel request,
  ) async {
    final cached = _transliterationCache.remove(request.cacheKey);
    if (cached != null) {
      _transliterationCache[request.cacheKey] = cached;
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

      _transliterationCache.remove(request.cacheKey);
      _transliterationCache[request.cacheKey] = result;
      while (_transliterationCache.length > _maxTransliterationCacheEntries) {
        _transliterationCache.remove(_transliterationCache.keys.first);
      }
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
