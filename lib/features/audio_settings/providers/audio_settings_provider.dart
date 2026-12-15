import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';
import '../models/audio_settings_model.dart';
import '../repositories/audio_settings_repository.dart';

/// State provider for Cadence AI audio quality, loudness normalization,
/// playback transitions, buffer profile, and equalizer configuration
/// (SRS FR-AUDIO-01, FR-AUDIO-02, FR-SET-01, Screen 08, US-13).
///
/// Persists changes to canonical MongoDB `users.preferences.audio` via
/// `/api/v1/users/me/preferences` when signed in and notifies [PlayerProvider]
/// immediately so supported playback settings take effect in real time.
class AudioSettingsProvider extends ChangeNotifier {
  AudioSettingsProvider({
    AudioSettingsRepository? repository,
    this.readAccessToken,
  }) : _repository = repository ?? AudioSettingsRepository();

  final AudioSettingsRepository _repository;
  final Future<String?> Function()? readAccessToken;

  AudioSettingsModel _settings = AudioSettingsModel.defaults;
  bool _isLoading = false;
  bool _isSaving = false;
  bool _hasLoaded = false;
  bool _isSyncedWithAccount = false;
  bool _isUnauthenticated = false;
  bool _isSessionExpired = false;
  String? _errorMessage;
  DateTime? _lastSavedAt;
  int _saveToken = 0;

  AudioSettingsModel get settings => _settings;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  bool get hasLoaded => _hasLoaded;
  bool get isSyncedWithAccount => _isSyncedWithAccount;
  bool get isUnauthenticated => _isUnauthenticated;
  bool get isSessionExpired => _isSessionExpired;
  String? get errorMessage => _errorMessage;
  DateTime? get lastSavedAt => _lastSavedAt;

  /// Loads persisted audio preferences from `/api/v1/users/me/preferences` when
  /// authenticated, or keeps safe local defaults for guest sessions.
  Future<void> load({bool forceRefresh = false}) async {
    if (_isLoading) return;
    if (_hasLoaded && !forceRefresh) return;

    final token = await _readTokenSafely();
    if (token == null || token.isEmpty) {
      _isUnauthenticated = true;
      _isSessionExpired = false;
      _isSyncedWithAccount = false;
      _hasLoaded = true;
      _errorMessage = null;
      notifyListeners();
      return;
    }

    _isLoading = true;
    _isUnauthenticated = false;
    _isSessionExpired = false;
    _errorMessage = null;
    notifyListeners();

    try {
      final loaded = await _repository.getSettings(accessToken: token);
      _settings = loaded;
      _hasLoaded = true;
      _isSyncedWithAccount = true;
      _errorMessage = null;
    } on UnauthorizedNetworkException catch (e) {
      _isSessionExpired = true;
      _isSyncedWithAccount = false;
      _errorMessage = e.message;
    } on NetworkException catch (e) {
      _isSyncedWithAccount = false;
      _errorMessage = e.message;
    } catch (_) {
      _isSyncedWithAccount = false;
      _errorMessage =
          'Could not load saved audio preferences. Showing current settings.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Applies [newSettings] immediately for live audio-player synchronization
  /// and persists to canonical `users.preferences.audio` when authenticated.
  Future<bool> update(AudioSettingsModel newSettings) async {
    final previous = _settings;
    _settings = newSettings;
    _errorMessage = null;
    final opToken = ++_saveToken;
    notifyListeners();

    final accessToken = await _readTokenSafely();
    if (accessToken == null || accessToken.isEmpty) {
      _isUnauthenticated = true;
      _isSyncedWithAccount = false;
      notifyListeners();
      return true;
    }

    _isSaving = true;
    _isUnauthenticated = false;
    _isSessionExpired = false;
    notifyListeners();

    try {
      final persisted = await _repository.updateSettings(
        newSettings,
        accessToken: accessToken,
      );
      if (opToken != _saveToken) return true;
      _settings = persisted;
      _isSyncedWithAccount = true;
      _lastSavedAt = DateTime.now();
      _errorMessage = null;
      return true;
    } on UnauthorizedNetworkException catch (e) {
      if (opToken != _saveToken) return false;
      _settings = previous;
      _isSessionExpired = true;
      _isSyncedWithAccount = false;
      _errorMessage = e.message;
      return false;
    } on NetworkException catch (e) {
      if (opToken != _saveToken) return false;
      _isSyncedWithAccount = false;
      _errorMessage = e.message;
      return false;
    } catch (_) {
      if (opToken != _saveToken) return false;
      _isSyncedWithAccount = false;
      _errorMessage =
          'Changes applied locally, but could not sync to your account.';
      return false;
    } finally {
      if (opToken == _saveToken) {
        _isSaving = false;
        notifyListeners();
      }
    }
  }

  Future<bool> setStreamingQuality(AudioQualityTier tier) =>
      update(_settings.copyWith(streamingQuality: tier.apiValue));

  Future<bool> setWifiStreamingQuality(AudioQualityTier tier) =>
      update(_settings.copyWith(wifiStreamingQuality: tier.apiValue));

  Future<bool> setDownloadQuality(AudioQualityTier tier) =>
      update(_settings.copyWith(downloadQuality: tier.apiValue));

  Future<bool> setNormalizeVolume(bool enabled) =>
      update(_settings.copyWith(normalizeVolume: enabled));

  Future<bool> setGaplessPlayback(bool enabled) =>
      update(_settings.copyWith(gaplessPlayback: enabled));

  Future<bool> setCrossfadeSeconds(int seconds) =>
      update(_settings.copyWith(crossfadeSeconds: seconds.clamp(0, 12)));

  Future<bool> setMonoAudio(bool enabled) =>
      update(_settings.copyWith(monoAudio: enabled));

  Future<bool> setChannelBalance(double balance) =>
      update(_settings.copyWith(channelBalance: balance.clamp(-1.0, 1.0)));

  Future<bool> setBufferProfile(AudioBufferProfile profile) =>
      update(_settings.copyWith(bufferProfile: profile.apiValue));

  Future<bool> setEqualizerEnabled(bool enabled) =>
      update(_settings.copyWith(equalizerEnabled: enabled));

  Future<bool> setEqualizerBands(List<double> bands, {String? preset}) {
    if (bands.length != 5) return Future<bool>.value(false);
    final sanitized = bands
        .map((v) => double.parse(v.clamp(-12.0, 12.0).toStringAsFixed(1)))
        .toList(growable: false);
    return update(
      _settings.copyWith(
        equalizerBands: sanitized,
        equalizerPreset: preset ?? EqualizerPreset.custom.apiValue,
      ),
    );
  }

  /// Updates a single band immediately in-memory and notifies [PlayerProvider]
  /// for zero-lag real-time audio engine updates while dragging a slider.
  void previewEqualizerBand(int index, double gainDb) {
    if (index < 0 || index >= 5) return;
    final next = List<double>.from(_settings.equalizerBands);
    while (next.length < 5) {
      next.add(0.0);
    }
    next[index] = double.parse(gainDb.clamp(-12.0, 12.0).toStringAsFixed(1));
    _settings = _settings.copyWith(
      equalizerBands: List<double>.unmodifiable(next),
      equalizerPreset: EqualizerPreset.custom.apiValue,
    );
    notifyListeners();
  }

  /// Updates loudness enhancer preamp gain immediately for real-time audio
  /// engine adjustment while dragging.
  void previewEqualizerPreamp(double preampDb) {
    _settings = _settings.copyWith(
      equalizerPreampDb: double.parse(
        preampDb.clamp(0.0, 6.0).toStringAsFixed(1),
      ),
    );
    notifyListeners();
  }

  Future<bool> setEqualizerPreampDb(double preampDb) {
    return update(
      _settings.copyWith(
        equalizerPreampDb: double.parse(
          preampDb.clamp(0.0, 6.0).toStringAsFixed(1),
        ),
      ),
    );
  }

  Future<bool> applyEqualizerPreset(EqualizerPreset preset) {
    if (preset == EqualizerPreset.custom) {
      return update(
        _settings.copyWith(
          equalizerPreset: EqualizerPreset.custom.apiValue,
          equalizerEnabled: true,
        ),
      );
    }
    return update(
      _settings.copyWith(
        equalizerEnabled: true,
        equalizerPreset: preset.apiValue,
        equalizerBands: List<double>.unmodifiable(preset.bands),
      ),
    );
  }

  Future<bool> resetEqualizerToFlat() {
    return update(
      _settings.copyWith(
        equalizerPreset: EqualizerPreset.flat.apiValue,
        equalizerPreampDb: 0.0,
        equalizerBands: const <double>[0.0, 0.0, 0.0, 0.0, 0.0],
      ),
    );
  }

  Future<bool> saveCurrentProfile() => update(_settings);

  Future<bool> resetToDefaults() => update(AudioSettingsModel.defaults);

  Future<bool> retrySync() => update(_settings);

  void clearForSignOut() {
    _saveToken++;
    _settings = AudioSettingsModel.defaults;
    _isLoading = false;
    _isSaving = false;
    _hasLoaded = false;
    _isSyncedWithAccount = false;
    _isUnauthenticated = true;
    _isSessionExpired = false;
    _errorMessage = null;
    _lastSavedAt = null;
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
