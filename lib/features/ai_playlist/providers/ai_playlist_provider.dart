import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/playlist_generation_model.dart';
import '../repositories/ai_playlist_repository.dart';

/// Manages generation configuration, parameter validation, backend proposal
/// requests, and pre-save curation state for the AI Playlist Generator
/// (SRS Screen 02, FR-PL-04, BR-013).
class AiPlaylistProvider extends ChangeNotifier {
  AiPlaylistProvider({AiPlaylistRepository? repository, this.readAccessToken})
    : _repository = repository ?? AiPlaylistRepository();

  final AiPlaylistRepository _repository;
  final Future<String?> Function()? readAccessToken;

  static const int maxPromptLength = 400;
  static const int minPromptLength = 3;

  String _prompt = '';
  String _mood = 'Focus';
  final List<String> _selectedMoods = <String>['Focus'];
  int _targetDurationMinutes = 60;
  int? _targetTrackCount = 16;
  PlaylistEnergyArc _energyArc = PlaylistEnergyArc.steady;
  int _noveltyRatio = 70;
  bool _losslessOnly = false;
  bool _instrumentalOnly = false;
  bool _includeLikedArtists = false;
  bool _customStemsOnly = false;
  int? _targetBpm;
  int _harmonicSaturation = 68;
  String _spatialMode = 'binaural_3d';
  String _atmosphereSpace = 'ethereal_cathedral';
  String _listeningContext = 'Deep Work';
  bool _hasCustomAcousticCalibration = false;

  PlaylistGenerationModel? _result;
  bool _isGenerating = false;
  bool _isSaved = false;
  String? _savedPlaylistId;
  bool _isUnauthenticated = false;
  bool _isSessionExpired = false;
  String? _validationError;
  String? _errorMessage;
  int _requestToken = 0;

  String get prompt => _prompt;
  String get mood => _mood;
  List<String> get selectedMoods => List<String>.unmodifiable(_selectedMoods);
  List<String> get secondaryMoods => _selectedMoods
      .where((m) => m.toLowerCase() != _mood.toLowerCase())
      .toList(growable: false);
  int get targetDurationMinutes => _targetDurationMinutes;
  int? get targetTrackCount => _targetTrackCount;
  PlaylistEnergyArc get energyArc => _energyArc;
  int get noveltyRatio => _noveltyRatio;
  bool get losslessOnly => _losslessOnly;
  bool get instrumentalOnly => _instrumentalOnly;
  bool get includeLikedArtists => _includeLikedArtists;
  bool get customStemsOnly => _customStemsOnly;
  int? get targetBpm => _targetBpm;
  int get harmonicSaturation => _harmonicSaturation;
  String get spatialMode => _spatialMode;
  String get atmosphereSpace => _atmosphereSpace;
  String get listeningContext => _listeningContext;
  bool get hasCustomAcousticCalibration => _hasCustomAcousticCalibration;

  PlaylistGenerationModel? get result => _result;
  bool get hasResult => _result != null;
  bool get isGenerating => _isGenerating;
  bool get isSaved => _isSaved;
  String? get savedPlaylistId => _savedPlaylistId;
  bool get isUnauthenticated => _isUnauthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get validationError => _validationError;
  String? get errorMessage => _errorMessage;

  void setPrompt(String value) {
    _prompt = value;
    if (_validationError != null && value.trim().length >= minPromptLength) {
      _validationError = null;
    }
    notifyListeners();
  }

  void setMood(String mood) {
    final trimmed = mood.trim();
    if (trimmed.isEmpty) return;
    final oldPrimary = _mood.toLowerCase();
    _mood = trimmed;
    _selectedMoods.removeWhere(
      (m) =>
          m.toLowerCase() == trimmed.toLowerCase() ||
          m.toLowerCase() == oldPrimary,
    );
    _selectedMoods.insert(0, trimmed);
    notifyListeners();
  }

  /// Toggles a mood node inside the Mood & Acoustic Selection multi-mood blend
  /// while ensuring at least one primary mood remains selected.
  void toggleMood(String mood) {
    final trimmed = mood.trim();
    if (trimmed.isEmpty) return;
    final existingIdx = _selectedMoods.indexWhere(
      (m) => m.toLowerCase() == trimmed.toLowerCase(),
    );
    if (existingIdx >= 0) {
      if (_selectedMoods.length <= 1) return;
      _selectedMoods.removeAt(existingIdx);
      _mood = _selectedMoods.first;
    } else {
      if (_selectedMoods.length >= 4) {
        _selectedMoods.removeAt(0);
      }
      _selectedMoods.add(trimmed);
      _mood = _selectedMoods.first;
    }
    _hasCustomAcousticCalibration = true;
    notifyListeners();
  }

  void setTargetBpm(int? bpm) {
    final normalized = bpm?.clamp(60, 180);
    if (_targetBpm == normalized) return;
    _targetBpm = normalized;
    _hasCustomAcousticCalibration = true;
    notifyListeners();
  }

  void setHarmonicSaturation(int value) {
    final clamped = value.clamp(0, 100);
    if (_harmonicSaturation == clamped && _hasCustomAcousticCalibration) return;
    _harmonicSaturation = clamped;
    _hasCustomAcousticCalibration = true;
    notifyListeners();
  }

  void setSpatialMode(String mode) {
    if (mode != 'binaural_3d' && mode != 'nearfield_studio') return;
    if (_spatialMode == mode && _hasCustomAcousticCalibration) return;
    _spatialMode = mode;
    _hasCustomAcousticCalibration = true;
    notifyListeners();
  }

  void setAtmosphereSpace(String space) {
    if (space != 'ethereal_cathedral' && space != 'punchy_drum_room') return;
    if (_atmosphereSpace == space && _hasCustomAcousticCalibration) return;
    _atmosphereSpace = space;
    _hasCustomAcousticCalibration = true;
    notifyListeners();
  }

  void setListeningContext(String contextLabel, {int? suggestedBpm}) {
    final trimmed = contextLabel.trim();
    if (trimmed.isEmpty) return;
    _listeningContext = trimmed;
    if (suggestedBpm != null) {
      _targetBpm = suggestedBpm.clamp(60, 180);
    }
    _hasCustomAcousticCalibration = true;
    notifyListeners();
  }

  /// Resets Mood & Acoustic Selection parameters to defaults while preserving
  /// any typed custom prompt unless [clearPrompt] is set.
  void resetAcousticSelection({bool clearPrompt = false}) {
    _mood = 'Focus';
    _selectedMoods
      ..clear()
      ..add('Focus');
    _targetBpm = null;
    _harmonicSaturation = 68;
    _spatialMode = 'binaural_3d';
    _atmosphereSpace = 'ethereal_cathedral';
    _listeningContext = 'Deep Work';
    _hasCustomAcousticCalibration = false;
    if (clearPrompt) {
      _prompt = '';
    }
    _validationError = null;
    _errorMessage = null;
    notifyListeners();
  }

  /// Composes a descriptive playlist prompt from the current Mood & Acoustic
  /// Selection when the user triggers generation directly from calibration controls.
  String composePromptFromSelection() {
    final moodText = _selectedMoods.join(', ');
    final warmthLabel = _harmonicSaturation <= 35
        ? 'clean acoustic texture'
        : (_harmonicSaturation <= 70
              ? 'warm analog texture'
              : 'gritty high-drive texture');
    final spaceLabel = _atmosphereSpace == 'ethereal_cathedral'
        ? 'spacious ambient atmosphere'
        : 'tight rhythmic drum room';
    final stageLabel = _spatialMode == 'binaural_3d'
        ? 'wide spatial stage'
        : 'nearfield studio focus';
    final bpmPart = _targetBpm != null ? ', around $_targetBpm BPM' : '';
    final composed =
        '$_listeningContext session blending $moodText with $warmthLabel, '
        '$spaceLabel, and $stageLabel$bpmPart';
    return composed.length > maxPromptLength
        ? composed.substring(0, maxPromptLength)
        : composed;
  }

  void setDurationPreset({required int minutes, int? trackCount}) {
    _targetDurationMinutes = minutes.clamp(10, 180);
    _targetTrackCount = trackCount?.clamp(3, 40);
    notifyListeners();
  }

  void setTargetDurationMinutes(int minutes) {
    final clamped = minutes.clamp(10, 180);
    _targetDurationMinutes = clamped;
    _targetTrackCount = (clamped / 3.75).round().clamp(3, 40);
    notifyListeners();
  }

  void setEnergyArc(PlaylistEnergyArc arc) {
    if (_energyArc == arc) return;
    _energyArc = arc;
    notifyListeners();
  }

  void setNoveltyRatio(int ratio) {
    final clamped = ratio.clamp(0, 100);
    if (_noveltyRatio == clamped) return;
    _noveltyRatio = clamped;
    notifyListeners();
  }

  void toggleLosslessOnly() {
    _losslessOnly = !_losslessOnly;
    notifyListeners();
  }

  void toggleInstrumentalOnly() {
    _instrumentalOnly = !_instrumentalOnly;
    notifyListeners();
  }

  void toggleIncludeLikedArtists() {
    _includeLikedArtists = !_includeLikedArtists;
    notifyListeners();
  }

  void toggleCustomStemsOnly() {
    _customStemsOnly = !_customStemsOnly;
    notifyListeners();
  }

  /// Validates the current configuration before calling the backend.
  String? validateCurrentParameters() {
    final trimmed = _prompt.trim();
    if (trimmed.isEmpty) {
      return 'Describe the mood, genre, or vibe for your playlist.';
    }
    if (trimmed.length < minPromptLength) {
      return 'Prompt must be at least $minPromptLength characters.';
    }
    if (trimmed.length > maxPromptLength) {
      return 'Prompt must be $maxPromptLength characters or fewer.';
    }
    if (_targetDurationMinutes < 10 || _targetDurationMinutes > 180) {
      return 'Target duration must be between 10 and 180 minutes.';
    }
    if (_noveltyRatio < 0 || _noveltyRatio > 100) {
      return 'Discovery balance must be between 0% and 100%.';
    }
    return null;
  }

  /// Builds a request model from the current provider configuration.
  PlaylistGenerationModel buildCurrentRequest({String? promptOverride}) {
    final effectivePrompt = (promptOverride ?? _prompt).trim();
    return PlaylistGenerationModel(
      prompt: effectivePrompt,
      mood: _mood,
      secondaryMoods: secondaryMoods,
      targetDurationMinutes: _targetDurationMinutes,
      targetTrackCount: _targetTrackCount,
      energyArc: _energyArc,
      noveltyRatio: _noveltyRatio,
      losslessOnly: _losslessOnly,
      instrumentalOnly: _instrumentalOnly,
      includeLikedArtists: _includeLikedArtists,
      customStemsOnly: _customStemsOnly,
      targetBpm: _targetBpm,
      harmonicSaturation: _harmonicSaturation,
      spatialMode: _spatialMode,
      atmosphereSpace: _atmosphereSpace,
      listeningContext: _listeningContext,
    );
  }

  /// Validates parameters and requests a real backend playlist proposal via
  /// `POST /api/v1/playlists/ai-proposals`.
  Future<bool> generateFromCurrentOptions() {
    final validation = validateCurrentParameters();
    if (validation != null) {
      _validationError = validation;
      notifyListeners();
      return Future<bool>.value(false);
    }
    _validationError = null;
    return generatePlaylist(buildCurrentRequest());
  }

  /// Generates a playlist proposal directly from the Mood & Acoustic Selection
  /// screen, automatically composing a descriptive prompt if none was entered.
  Future<bool> generateFromMoodAndAcoustics() {
    _hasCustomAcousticCalibration = true;
    final effectivePrompt = _prompt.trim().length >= minPromptLength
        ? _prompt.trim()
        : composePromptFromSelection();
    _prompt = effectivePrompt;
    _validationError = null;
    return generatePlaylist(
      buildCurrentRequest(promptOverride: effectivePrompt),
    );
  }

  /// Sends [request] to the Dart backend and stores the validated proposal.
  Future<bool> generatePlaylist(PlaylistGenerationModel request) async {
    final trimmedPrompt = request.prompt.trim();
    if (trimmedPrompt.length < minPromptLength ||
        trimmedPrompt.length > maxPromptLength) {
      _validationError =
          'Prompt must be between $minPromptLength and $maxPromptLength characters.';
      notifyListeners();
      return false;
    }

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      _errorMessage = 'Sign in to generate personalized AI playlist proposals.';
      notifyListeners();
      return false;
    }

    final token = ++_requestToken;
    _isGenerating = true;
    _isSaved = false;
    _savedPlaylistId = null;
    _isUnauthenticated = false;
    _isSessionExpired = false;
    _validationError = null;
    _errorMessage = null;
    notifyListeners();

    try {
      final proposal = await _repository.generate(
        request,
        accessToken: accessToken,
      );
      if (token != _requestToken) return false;
      _result = proposal;
      // Keep generator configuration synchronized with the active proposal.
      if (proposal.prompt.trim().isNotEmpty) {
        _prompt = proposal.prompt.trim();
      }
      if (proposal.mood.trim().isNotEmpty) {
        _mood = proposal.mood.trim();
        _selectedMoods
          ..clear()
          ..add(_mood)
          ..addAll(
            proposal.secondaryMoods.where(
              (m) => m.toLowerCase() != _mood.toLowerCase(),
            ),
          );
      }
      _targetDurationMinutes = proposal.targetDurationMinutes.clamp(10, 180);
      _energyArc = proposal.energyArc;
      _noveltyRatio = proposal.noveltyRatio.clamp(0, 100);
      if (proposal.targetBpm != null) {
        _targetBpm = proposal.targetBpm!.clamp(60, 180);
      }
      if (proposal.harmonicSaturation != null) {
        _harmonicSaturation = proposal.harmonicSaturation!.clamp(0, 100);
      }
      if (proposal.spatialMode != null && proposal.spatialMode!.isNotEmpty) {
        _spatialMode = proposal.spatialMode!;
      }
      if (proposal.atmosphereSpace != null &&
          proposal.atmosphereSpace!.isNotEmpty) {
        _atmosphereSpace = proposal.atmosphereSpace!;
      }
      if (proposal.listeningContext != null &&
          proposal.listeningContext!.isNotEmpty) {
        _listeningContext = proposal.listeningContext!;
      }
      _errorMessage = null;
      return true;
    } on UnauthorizedNetworkException catch (e) {
      if (token != _requestToken) return false;
      _isSessionExpired = true;
      _errorMessage = e.message;
      return false;
    } on NetworkException catch (e) {
      if (token != _requestToken) return false;
      _errorMessage = e.message;
      return false;
    } catch (_) {
      if (token != _requestToken) return false;
      _errorMessage =
          'Unable to generate a playlist proposal right now. Please try again.';
      return false;
    } finally {
      if (token == _requestToken) {
        _isGenerating = false;
        notifyListeners();
      }
    }
  }

  /// Allows the user to prune tracks from the proposed list before confirming
  /// save (SRS US-11: preview, modify, and confirm before saving).
  void removeTrackFromProposal(String trackId) {
    final current = _result;
    if (current == null) return;
    final remaining = current.tracks
        .where((t) => t.id != trackId)
        .toList(growable: false);
    final totalSeconds = remaining.fold<int>(
      0,
      (sum, t) => sum + (t.durationSeconds > 0 ? t.durationSeconds : 0),
    );
    _result = current.copyWith(
      tracks: remaining,
      generatedTrackIds: remaining.map((t) => t.id).toList(growable: false),
      totalDurationSeconds: totalSeconds,
      hasApproximateDuration: remaining.any((t) => t.durationSeconds <= 0),
    );
    _isSaved = false;
    _savedPlaylistId = null;
    notifyListeners();
  }

  /// Updates the proposal's editable title or description prior to saving
  /// (maintained across both Generator and Result screens).
  void updateProposalMetadata({String? title, String? description}) {
    final current = _result;
    if (current == null) return;
    _result = current.copyWith(
      title: title?.trim().isNotEmpty == true ? title!.trim() : current.title,
      description: description != null
          ? description.trim()
          : current.description,
    );
    _isSaved = false;
    _savedPlaylistId = null;
    notifyListeners();
  }

  /// Re-runs generation using the current (or latest proposal's) parameters.
  Future<bool> regenerate() {
    if (_prompt.trim().isEmpty && _result != null) {
      _prompt = _result!.prompt;
    }
    return generateFromCurrentOptions();
  }

  /// Marks the active proposal as saved after `POST /api/v1/playlists` succeeds.
  void markSaved({String? playlistId}) {
    _isSaved = true;
    if (playlistId != null && playlistId.trim().isNotEmpty) {
      _savedPlaylistId = playlistId.trim();
    }
    notifyListeners();
  }

  /// Clears restrictive acoustic filters and regenerates when strict filters
  /// yielded zero catalogue matches.
  Future<bool> relaxFiltersAndRetry() {
    _losslessOnly = false;
    _instrumentalOnly = false;
    _customStemsOnly = false;
    notifyListeners();
    return regenerate();
  }

  /// Resets all parameters and clears the current unsaved proposal.
  void resetParameters() {
    _prompt = '';
    _mood = 'Focus';
    _selectedMoods
      ..clear()
      ..add('Focus');
    _targetDurationMinutes = 60;
    _targetTrackCount = 16;
    _energyArc = PlaylistEnergyArc.steady;
    _noveltyRatio = 70;
    _losslessOnly = false;
    _instrumentalOnly = false;
    _includeLikedArtists = false;
    _customStemsOnly = false;
    _targetBpm = null;
    _harmonicSaturation = 68;
    _spatialMode = 'binaural_3d';
    _atmosphereSpace = 'ethereal_cathedral';
    _listeningContext = 'Deep Work';
    _hasCustomAcousticCalibration = false;
    _result = null;
    _isSaved = false;
    _savedPlaylistId = null;
    _validationError = null;
    _errorMessage = null;
    notifyListeners();
  }

  void clearForSignOut() {
    _requestToken++;
    _result = null;
    _isGenerating = false;
    _isSaved = false;
    _savedPlaylistId = null;
    _isUnauthenticated = true;
    _isSessionExpired = false;
    _errorMessage = null;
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
