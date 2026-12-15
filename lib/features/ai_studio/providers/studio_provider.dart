import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../../music_player/models/track_model.dart';
import '../models/studio_settings_model.dart';
import '../repositories/studio_repository.dart';

/// State provider for Cadence AI Studio (SRS Screen 04, Screen 45, §6.4–6.6,
/// §18.5). Connects strictly to the Dart backend `/api/v1/studio` endpoints and
/// never simulates successful audio generation when the audio-processing
/// backend is unconfigured or fails.
class StudioProvider extends ChangeNotifier {
  StudioProvider({
    StudioRepository? repository,
    this.readAccessToken,
    Random? random,
  }) : _repository = repository ?? StudioRepository(),
       _random = random ?? Random();

  final StudioRepository _repository;
  final Future<String?> Function()? readAccessToken;
  final Random _random;

  StudioSettingsModel _settings = const StudioSettingsModel();
  StudioCapabilitiesModel _capabilities = const StudioCapabilitiesModel();
  StudioTasteProfileModel _tasteProfile = const StudioTasteProfileModel();
  TrackModel? _hiddenGem;
  List<TrackModel> _availableTracks = const <TrackModel>[];
  TrackModel? _selectedSourceTrack;
  List<StudioTaskModel> _recentTasks = const <StudioTaskModel>[];
  StudioTaskModel? _lastTask;
  StudioTaskModel? _activeStemTask;

  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _hasLoaded = false;
  bool _isProcessing = false;
  bool _isSubmittingStemJob = false;
  bool _isPollingTask = false;
  bool _isAuthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  String? _actionErrorMessage;
  String? _successMessage;
  int _loadToken = 0;
  Timer? _pollTimer;
  int _pollAttempts = 0;
  bool _isDisposed = false;

  StudioSettingsModel get settings => _settings;
  StudioCapabilitiesModel get capabilities => _capabilities;
  StudioTasteProfileModel get tasteProfile => _tasteProfile;
  TrackModel? get hiddenGem => _hiddenGem;
  List<TrackModel> get availableTracks => List.unmodifiable(_availableTracks);
  TrackModel? get selectedSourceTrack => _selectedSourceTrack;
  List<StudioTaskModel> get recentTasks => List.unmodifiable(_recentTasks);
  List<StudioTaskModel> get stemTasks => _recentTasks
      .where((t) => t.taskType == 'stem_isolation')
      .toList(growable: false);
  StudioTaskModel? get lastTask => _lastTask;
  StudioTaskModel? get activeStemTask => _activeStemTask;

  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get hasLoaded => _hasLoaded;
  bool get isProcessing => _isProcessing;
  bool get isSubmittingStemJob => _isSubmittingStemJob;
  bool get isPollingTask => _isPollingTask;
  bool get isAuthenticated => _isAuthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;
  String? get actionErrorMessage => _actionErrorMessage;
  String? get successMessage => _successMessage;

  void updateSettings(StudioSettingsModel newSettings) {
    _settings = newSettings;
    notifyListeners();
  }

  void updatePrompt(String prompt) {
    _settings = _settings.copyWith(prompt: prompt);
    if (_actionErrorMessage != null) {
      _actionErrorMessage = null;
    }
    notifyListeners();
  }

  void toggleMood(String mood) {
    final next = List<String>.from(_settings.selectedMoods);
    if (next.contains(mood)) {
      next.remove(mood);
    } else {
      next.add(mood);
    }
    _settings = _settings.copyWith(selectedMoods: next);
    notifyListeners();
  }

  /// Toggles a stem channel in the Stem Isolation Matrix (at least 1 remains on).
  void toggleStem(String stem) {
    final normalized = stem.trim().toLowerCase();
    final next = List<String>.from(_settings.selectedStems);
    if (next.contains(normalized)) {
      if (next.length <= 1) return;
      next.remove(normalized);
    } else {
      next.add(normalized);
    }
    _settings = _settings.copyWith(selectedStems: next);
    notifyListeners();
  }

  void selectSourceTrack(TrackModel? track) {
    _selectedSourceTrack = track;
    if (_actionErrorMessage != null) {
      _actionErrorMessage = null;
    }
    notifyListeners();
  }

  void updateBpm(int bpm) {
    _settings = _settings.copyWith(bpm: bpm.clamp(60, 200));
    notifyListeners();
  }

  void updateMusicalKey(String musicalKey) {
    _settings = _settings.copyWith(musicalKey: musicalKey);
    notifyListeners();
  }

  void updateDurationSeconds(int seconds) {
    _settings = _settings.copyWith(durationSeconds: seconds.clamp(15, 300));
    notifyListeners();
  }

  void updateCoherence(int coherence) {
    _settings = _settings.copyWith(coherence: coherence.clamp(0, 100));
    notifyListeners();
  }

  void updateSaturation(int saturation) {
    _settings = _settings.copyWith(saturation: saturation.clamp(0, 100));
    notifyListeners();
  }

  void updateSpatialStage(String spatialStage) {
    _settings = _settings.copyWith(spatialStage: spatialStage);
    notifyListeners();
  }

  void updateAtmosphereSpace(String atmosphereSpace) {
    _settings = _settings.copyWith(atmosphereSpace: atmosphereSpace);
    notifyListeners();
  }

  void updateListeningContext(String listeningContext) {
    _settings = _settings.copyWith(listeningContext: listeningContext);
    notifyListeners();
  }

  /// Resets acoustic calibration parameters to clean defaults while keeping
  /// studio overview data intact.
  void resetAcousticCalibration() {
    _settings = const StudioSettingsModel();
    _actionErrorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  void updateStemVolume(String stem, double value) {
    final clamped = value.clamp(0.0, 1.0);
    switch (stem) {
      case 'vocals':
        _settings = _settings.copyWith(vocalsVolume: clamped);
      case 'drums':
        _settings = _settings.copyWith(drumsVolume: clamped);
      case 'bass':
        _settings = _settings.copyWith(bassVolume: clamped);
      case 'other':
        _settings = _settings.copyWith(otherVolume: clamped);
    }
    notifyListeners();
  }

  void applyPromptPreset(String prompt, {List<String>? moods, int? bpm}) {
    _settings = _settings.copyWith(
      prompt: prompt,
      selectedMoods: moods ?? _settings.selectedMoods,
      bpm: bpm ?? _settings.bpm,
    );
    _actionErrorMessage = null;
    notifyListeners();
  }

  /// Loads a previous synthesis task's parameters back into the composer.
  void remixTask(StudioTaskModel task) {
    _settings = _settings.copyWith(
      prompt: task.prompt,
      selectedMoods: task.moods.isNotEmpty
          ? List<String>.from(task.moods)
          : _settings.selectedMoods,
      bpm: task.bpm,
      musicalKey: task.musicalKey,
      durationSeconds: task.durationSeconds,
      coherence: task.coherence,
    );
    _actionErrorMessage = null;
    _successMessage = 'Loaded "${task.title}" parameters into the composer.';
    notifyListeners();
  }

  void clearActionMessages() {
    if (_actionErrorMessage == null && _successMessage == null) return;
    _actionErrorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  /// Loads Studio capabilities, hidden gem, taste profile, and recent tasks.
  Future<void> loadOverview({bool refresh = false}) async {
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
      final payload = await _repository.fetchOverview(accessToken: accessToken);
      if (token != _loadToken) return;

      _capabilities = payload.capabilities;
      _tasteProfile = payload.tasteProfile;
      _hiddenGem = payload.hiddenGem;
      _availableTracks = payload.availableTracks;
      if (_selectedSourceTrack == null && _availableTracks.isNotEmpty) {
        _selectedSourceTrack = _availableTracks.first;
      }
      _recentTasks = payload.recentTasks;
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
      _errorMessage = 'Unable to load Cadence AI Studio right now. Please check your connection.';
    } finally {
      if (token == _loadToken) {
        _isLoading = false;
        _isRefreshing = false;
        notifyListeners();
      }
    }
  }

  /// Submits a real soundscape synthesis job to `POST /api/v1/studio/synthesize`.
  ///
  /// Returns the persisted [StudioTaskModel] ONLY when the backend confirms a
  /// real synthesis/queued response; returns `null` and surfaces the truthful
  /// backend error when unconfigured, unauthorized, rate-limited, or failed.
  Future<StudioTaskModel?> synthesize() async {
    final prompt = _settings.prompt.trim();
    if (prompt.length < 3) {
      _actionErrorMessage = 'Describe the soundscape you want to synthesize (at least 3 characters).';
      _successMessage = null;
      notifyListeners();
      return null;
    }
    if (prompt.length > _capabilities.maxPromptLength) {
      _actionErrorMessage =
          'Prompt cannot exceed ${_capabilities.maxPromptLength} characters.';
      _successMessage = null;
      notifyListeners();
      return null;
    }
    if (_isProcessing) return null;

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _actionErrorMessage = 'Sign in to run AI Studio soundscape synthesis.';
      _successMessage = null;
      notifyListeners();
      return null;
    }

    _isProcessing = true;
    _actionErrorMessage = null;
    _successMessage = null;
    notifyListeners();

    try {
      final task = await _repository.runSynthesis(
        _settings,
        accessToken: accessToken,
        idempotencyKey: _generateIdempotencyKey(),
      );
      _lastTask = task;
      _recentTasks = <StudioTaskModel>[
        task,
        ..._recentTasks.where((t) => t.id != task.id),
      ];
      _isAuthenticated = true;
      _successMessage = task.isCompleted
          ? 'Soundscape "${task.title}" synthesized and ready to play.'
          : 'Synthesis job "${task.title}" queued (${task.status}).';
      return task;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _actionErrorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _actionErrorMessage = e.message;
      return null;
    } catch (_) {
      _actionErrorMessage = 'Audio synthesis request failed. Please verify the studio backend is reachable.';
      return null;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  /// Submits an asynchronous stem separation or prompt-stem generation job to
  /// `POST /api/v1/studio/stems`.
  ///
  /// When the backend returns `queued` or `processing_audio`, automatically
  /// starts bounded async polling against `GET /api/v1/studio/tasks/<taskId>`.
  /// Never simulates completion when the backend is unconfigured or fails.
  Future<StudioTaskModel?> submitStemIsolation({
    String? trackId,
    String? prompt,
  }) async {
    final resolvedTrackId = trackId?.trim();
    final resolvedPrompt = prompt?.trim();
    final hasTrack = resolvedTrackId != null && resolvedTrackId.isNotEmpty;
    final hasPrompt = resolvedPrompt != null && resolvedPrompt.isNotEmpty;

    if (!hasTrack && !hasPrompt) {
      _actionErrorMessage = 'Select a source track or enter an acoustic stem prompt (at least 3 characters).';
      _successMessage = null;
      notifyListeners();
      return null;
    }
    if (hasPrompt && resolvedPrompt.length < 3) {
      _actionErrorMessage = 'Stem prompt must be at least 3 characters long.';
      _successMessage = null;
      notifyListeners();
      return null;
    }
    if (_isSubmittingStemJob) return null;

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _actionErrorMessage = 'Sign in to submit stem isolation jobs.';
      _successMessage = null;
      notifyListeners();
      return null;
    }

    _stopPolling();
    _isSubmittingStemJob = true;
    _actionErrorMessage = null;
    _successMessage = null;
    notifyListeners();

    try {
      final task = await _repository.separateStems(
        hasTrack ? resolvedTrackId : null,
        prompt: hasPrompt ? resolvedPrompt : null,
        settings: _settings,
        accessToken: accessToken,
        idempotencyKey: _generateIdempotencyKey(),
      );
      _upsertTask(task, setActiveStem: true);
      _isAuthenticated = true;

      if (task.isCompleted) {
        _successMessage =
            'Isolated ${task.stems.length} stem channels for "${task.title}".';
      } else if (task.isInProgress) {
        _successMessage =
            'Stem job "${task.title}" accepted (${task.status}). Tracking status...';
        _startPollingTask(task.id);
      } else if (task.isFailed) {
        _actionErrorMessage =
            task.errorMessage ?? 'Stem isolation job failed on the backend.';
      }
      return task;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _actionErrorMessage = e.message;
      return null;
    } on NetworkException catch (e) {
      _actionErrorMessage = e.message;
      return null;
    } catch (_) {
      _actionErrorMessage = 'Stem isolation request failed. Verify the studio backend is reachable.';
      return null;
    } finally {
      _isSubmittingStemJob = false;
      _safeNotify();
    }
  }

  /// Refreshes a single task's live status from `GET /api/v1/studio/tasks/<taskId>`.
  Future<StudioTaskModel?> refreshTaskStatus(String taskId) async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) return null;

    try {
      final updated = await _repository.fetchTask(
        taskId: taskId,
        accessToken: accessToken,
      );
      _upsertTask(
        updated,
        setActiveStem:
            _activeStemTask?.id == updated.id ||
            updated.taskType == 'stem_isolation',
      );
      if (!updated.isInProgress) {
        _stopPolling();
        if (updated.isCompleted) {
          _successMessage =
              'Stem job "${updated.title}" completed (${updated.stems.length} stems ready).';
        } else if (updated.isFailed) {
          _actionErrorMessage =
              updated.errorMessage ?? 'Stem job failed during processing.';
        }
      }
      _safeNotify();
      return updated;
    } on UnauthorizedNetworkException catch (e) {
      _stopPolling();
      _isSessionExpired = true;
      _actionErrorMessage = e.message;
      _safeNotify();
      return null;
    } on NetworkException catch (e) {
      _stopPolling();
      _actionErrorMessage = e.message;
      _safeNotify();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Cancels the currently active in-progress stem task via
  /// `POST /api/v1/studio/tasks/<taskId>/cancel`.
  Future<bool> cancelActiveStemTask() async {
    final task = _activeStemTask;
    if (task == null || !task.isInProgress) return false;

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _actionErrorMessage = 'Sign in to cancel stem jobs.';
      notifyListeners();
      return false;
    }

    _stopPolling();
    try {
      final cancelled = await _repository.cancelTask(
        taskId: task.id,
        accessToken: accessToken,
      );
      _upsertTask(cancelled, setActiveStem: true);
      _successMessage = 'Cancelled stem job "${cancelled.title}".';
      _actionErrorMessage = null;
      _safeNotify();
      return true;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _actionErrorMessage = e.message;
      _safeNotify();
      return false;
    } on NetworkException catch (e) {
      _actionErrorMessage = e.message;
      _safeNotify();
      return false;
    } catch (_) {
      _actionErrorMessage = 'Unable to cancel stem job right now.';
      _safeNotify();
      return false;
    }
  }

  void _startPollingTask(String taskId) {
    _stopPolling();
    _isPollingTask = true;
    _pollAttempts = 0;
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_isDisposed) {
        _stopPolling();
        return;
      }
      _pollAttempts++;
      if (_pollAttempts > 20) {
        _stopPolling();
        _safeNotify();
        return;
      }
      unawaited(refreshTaskStatus(taskId));
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _isPollingTask = false;
  }

  void _upsertTask(StudioTaskModel task, {bool setActiveStem = false}) {
    _lastTask = task;
    if (setActiveStem) {
      _activeStemTask = task;
    }
    _recentTasks = <StudioTaskModel>[
      task,
      ..._recentTasks.where((t) => t.id != task.id),
    ];
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Deletes an owned studio task via `DELETE /api/v1/studio/tasks/<taskId>`.
  Future<bool> deleteTask(String taskId) async {
    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _actionErrorMessage = 'Sign in to manage your studio syntheses.';
      notifyListeners();
      return false;
    }

    _actionErrorMessage = null;
    try {
      await _repository.deleteTask(taskId: taskId, accessToken: accessToken);
      _recentTasks = _recentTasks
          .where((t) => t.id != taskId)
          .toList(growable: false);
      if (_lastTask?.id == taskId) {
        _lastTask = null;
      }
      if (_activeStemTask?.id == taskId) {
        _stopPolling();
        _activeStemTask = null;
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
      _actionErrorMessage = 'Could not delete studio session right now.';
      notifyListeners();
      return false;
    }
  }

  void clearForSignOut() {
    _loadToken++;
    _stopPolling();
    _tasteProfile = const StudioTasteProfileModel();
    _recentTasks = const <StudioTaskModel>[];
    _lastTask = null;
    _activeStemTask = null;
    _isAuthenticated = false;
    _isSessionExpired = false;
    _actionErrorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _stopPolling();
    super.dispose();
  }

  String _generateIdempotencyKey() {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final rand = _random.nextInt(1 << 24).toRadixString(16).padLeft(6, '0');
    return 'stu_${ts}_$rand';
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
