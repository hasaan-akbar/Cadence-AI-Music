import '../../../shared/exceptions/api_exception.dart';

/// Validated partial update payload for `preferences.audio` under
/// `PATCH /api/v1/users/me/preferences` (SRS FR-AUDIO-01, Screen 08, US-13).
class UpdateAudioPreferencesDto {
  const UpdateAudioPreferencesDto({
    this.streamingQuality,
    this.wifiStreamingQuality,
    this.downloadQuality,
    this.crossfadeSeconds,
    this.gaplessPlayback,
    this.normalizeVolume,
    this.monoAudio,
    this.channelBalance,
    this.bufferProfile,
    this.equalizerEnabled,
    this.equalizerPreset,
    this.equalizerPreampDb,
    this.equalizerBands,
  });

  static const Set<String> supportedQualities = <String>{
    'standard',
    'high',
    'lossless',
    'hires',
  };

  static const Set<String> supportedBufferProfiles = <String>{
    'low',
    'standard',
    'eco',
  };

  static const Set<String> supportedEqualizerPresets = <String>{
    'flat',
    'bass_boost',
    'vocal_clarity',
    'electronic',
    'acoustic',
    'late_night',
    'custom',
  };

  final String? streamingQuality;
  final String? wifiStreamingQuality;
  final String? downloadQuality;
  final int? crossfadeSeconds;
  final bool? gaplessPlayback;
  final bool? normalizeVolume;
  final bool? monoAudio;
  final double? channelBalance;
  final String? bufferProfile;
  final bool? equalizerEnabled;
  final String? equalizerPreset;
  final double? equalizerPreampDb;
  final List<double>? equalizerBands;

  bool get isEmpty =>
      streamingQuality == null &&
      wifiStreamingQuality == null &&
      downloadQuality == null &&
      crossfadeSeconds == null &&
      gaplessPlayback == null &&
      normalizeVolume == null &&
      monoAudio == null &&
      channelBalance == null &&
      bufferProfile == null &&
      equalizerEnabled == null &&
      equalizerPreset == null &&
      equalizerPreampDb == null &&
      equalizerBands == null;

  factory UpdateAudioPreferencesDto.fromJson(Map<String, Object?> json) {
    String? parseQuality(String field) {
      if (!json.containsKey(field)) return null;
      final raw = json[field];
      if (raw is! String) {
        throw BadRequestException(
          '$field must be one of: ${supportedQualities.join(', ')}.',
          code: 'invalid_audio_quality',
        );
      }
      final normalized = raw.trim().toLowerCase();
      if (!supportedQualities.contains(normalized)) {
        throw BadRequestException(
          'Unsupported $field "$raw". Allowed values: ${supportedQualities.join(', ')}.',
          code: 'invalid_audio_quality',
        );
      }
      return normalized;
    }

    bool? parseBool(String field) {
      if (!json.containsKey(field)) return null;
      final raw = json[field];
      if (raw is! bool) {
        throw BadRequestException(
          '$field must be a boolean.',
          code: 'invalid_audio_preference',
        );
      }
      return raw;
    }

    int? crossfadeSeconds;
    if (json.containsKey('crossfadeSeconds')) {
      final raw = json['crossfadeSeconds'];
      if (raw is! num) {
        throw const BadRequestException(
          'crossfadeSeconds must be an integer between 0 and 12.',
          code: 'invalid_crossfade',
        );
      }
      crossfadeSeconds = raw.round();
      if (crossfadeSeconds < 0 || crossfadeSeconds > 12) {
        throw const BadRequestException(
          'crossfadeSeconds must be between 0 and 12.',
          code: 'invalid_crossfade',
        );
      }
    }

    double? channelBalance;
    if (json.containsKey('channelBalance')) {
      final raw = json['channelBalance'];
      if (raw is! num || raw.isNaN || raw < -1.0 || raw > 1.0) {
        throw const BadRequestException(
          'channelBalance must be a number between -1.0 and 1.0.',
          code: 'invalid_channel_balance',
        );
      }
      channelBalance = double.parse(raw.toDouble().toStringAsFixed(2));
    }

    String? bufferProfile;
    if (json.containsKey('bufferProfile')) {
      final raw = json['bufferProfile'];
      if (raw is! String ||
          !supportedBufferProfiles.contains(raw.trim().toLowerCase())) {
        throw BadRequestException(
          'bufferProfile must be one of: ${supportedBufferProfiles.join(', ')}.',
          code: 'invalid_buffer_profile',
        );
      }
      bufferProfile = raw.trim().toLowerCase();
    }

    List<double>? equalizerBands;
    if (json.containsKey('equalizerBands')) {
      final raw = json['equalizerBands'];
      if (raw is! List || raw.length != 5) {
        throw const BadRequestException(
          'equalizerBands must be a list of exactly 5 numeric gain values (-12.0 to 12.0 dB).',
          code: 'invalid_equalizer_bands',
        );
      }
      final parsed = <double>[];
      for (final item in raw) {
        if (item is! num || item.isNaN || item < -12.0 || item > 12.0) {
          throw const BadRequestException(
            'Each equalizer band gain must be between -12.0 and 12.0 dB.',
            code: 'invalid_equalizer_bands',
          );
        }
        parsed.add(double.parse(item.toDouble().toStringAsFixed(1)));
      }
      equalizerBands = parsed;
    }

    String? equalizerPreset;
    if (json.containsKey('equalizerPreset')) {
      final raw = json['equalizerPreset'];
      if (raw is! String ||
          !supportedEqualizerPresets.contains(raw.trim().toLowerCase())) {
        throw BadRequestException(
          'equalizerPreset must be one of: ${supportedEqualizerPresets.join(', ')}.',
          code: 'invalid_equalizer_preset',
        );
      }
      equalizerPreset = raw.trim().toLowerCase();
    }

    double? equalizerPreampDb;
    if (json.containsKey('equalizerPreampDb')) {
      final raw = json['equalizerPreampDb'];
      if (raw is! num || raw.isNaN || raw < 0.0 || raw > 6.0) {
        throw const BadRequestException(
          'equalizerPreampDb must be between 0.0 and 6.0 dB.',
          code: 'invalid_equalizer_preamp',
        );
      }
      equalizerPreampDb = double.parse(raw.toDouble().toStringAsFixed(1));
    }

    final dto = UpdateAudioPreferencesDto(
      streamingQuality: parseQuality('streamingQuality'),
      wifiStreamingQuality: parseQuality('wifiStreamingQuality'),
      downloadQuality: parseQuality('downloadQuality'),
      crossfadeSeconds: crossfadeSeconds,
      gaplessPlayback: parseBool('gaplessPlayback'),
      normalizeVolume: parseBool('normalizeVolume'),
      monoAudio: parseBool('monoAudio'),
      channelBalance: channelBalance,
      bufferProfile: bufferProfile,
      equalizerEnabled: parseBool('equalizerEnabled'),
      equalizerPreset: equalizerPreset,
      equalizerPreampDb: equalizerPreampDb,
      equalizerBands: equalizerBands,
    );
    if (dto.isEmpty) {
      throw const BadRequestException(
        'audio preferences update must contain at least one valid audio field.',
        code: 'empty_audio_preferences',
      );
    }
    return dto;
  }
}

/// Validated request payload for `PATCH /api/v1/users/me/preferences`.
class UpdatePreferencesDto {
  const UpdatePreferencesDto({
    this.favoriteGenres,
    this.preferredLanguage,
    this.darkMode,
    this.onboardingCompleted,
    this.pushNotificationsEnabled,
    this.dataSaverMode,
    this.wifiOnlyDownloads,
    this.aiCopilotEnabled,
    this.privateSession,
    this.personalizationEnabled,
    this.saveListeningHistory,
    this.analyticsEnabled,
    this.aiModelTrainingOptIn,
    this.audio,
  });

  static const Set<String> supportedLanguages = <String>{
    'en',
    'ur',
    'hi',
    'pa',
    'ar',
    'es',
    'ko',
    'ja',
    'inst',
  };

  static const int maxGenres = 20;
  static const int maxGenreLength = 40;

  final List<String>? favoriteGenres;
  final String? preferredLanguage;
  final bool? darkMode;
  final bool? onboardingCompleted;
  final bool? pushNotificationsEnabled;
  final bool? dataSaverMode;
  final bool? wifiOnlyDownloads;
  final bool? aiCopilotEnabled;
  final bool? privateSession;
  final bool? personalizationEnabled;
  final bool? saveListeningHistory;
  final bool? analyticsEnabled;
  final bool? aiModelTrainingOptIn;
  final UpdateAudioPreferencesDto? audio;

  bool get isEmpty =>
      favoriteGenres == null &&
      preferredLanguage == null &&
      darkMode == null &&
      onboardingCompleted == null &&
      pushNotificationsEnabled == null &&
      dataSaverMode == null &&
      wifiOnlyDownloads == null &&
      aiCopilotEnabled == null &&
      privateSession == null &&
      personalizationEnabled == null &&
      saveListeningHistory == null &&
      analyticsEnabled == null &&
      aiModelTrainingOptIn == null &&
      audio == null;

  factory UpdatePreferencesDto.fromJson(Map<String, Object?> json) {
    List<String>? parsedGenres;
    if (json.containsKey('favoriteGenres')) {
      final raw = json['favoriteGenres'];
      if (raw is! List) {
        throw const BadRequestException(
          'favoriteGenres must be a list of strings.',
          code: 'invalid_favorite_genres',
        );
      }
      final seen = <String>{};
      final sanitized = <String>[];
      for (final item in raw) {
        if (item is! String) {
          throw const BadRequestException(
            'Each item in favoriteGenres must be a string.',
            code: 'invalid_favorite_genres',
          );
        }
        final trimmed = item.trim();
        if (trimmed.isEmpty || trimmed.length > maxGenreLength) {
          throw const BadRequestException(
            'Each genre must be between 1 and 40 characters.',
            code: 'invalid_favorite_genres',
          );
        }
        if (seen.add(trimmed.toLowerCase())) {
          sanitized.add(trimmed);
        }
      }
      if (sanitized.length > maxGenres) {
        throw const BadRequestException(
          'At most 20 favorite genres may be selected.',
          code: 'too_many_genres',
        );
      }
      parsedGenres = sanitized;
    }

    String? parsedLanguage;
    if (json.containsKey('preferredLanguage')) {
      final raw = json['preferredLanguage'];
      if (raw is! String || !supportedLanguages.contains(raw.trim())) {
        throw const BadRequestException(
          'Unsupported preferredLanguage value.',
          code: 'invalid_preferred_language',
        );
      }
      parsedLanguage = raw.trim();
    }

    bool? parsedDarkMode;
    if (json.containsKey('darkMode')) {
      final raw = json['darkMode'];
      if (raw is! bool) {
        throw const BadRequestException(
          'darkMode must be a boolean.',
          code: 'invalid_dark_mode',
        );
      }
      parsedDarkMode = raw;
    }

    bool? parsedOnboarding;
    if (json.containsKey('onboardingCompleted')) {
      final raw = json['onboardingCompleted'];
      if (raw is! bool) {
        throw const BadRequestException(
          'onboardingCompleted must be a boolean.',
          code: 'invalid_onboarding_flag',
        );
      }
      parsedOnboarding = raw;
    }

    bool? parseOptionalBool(String field, String code) {
      if (!json.containsKey(field)) return null;
      final raw = json[field];
      if (raw is! bool) {
        throw BadRequestException('$field must be a boolean.', code: code);
      }
      return raw;
    }

    final parsedPushNotifications = parseOptionalBool(
      'pushNotificationsEnabled',
      'invalid_push_notifications',
    );
    final parsedDataSaver = parseOptionalBool(
      'dataSaverMode',
      'invalid_data_saver',
    );
    final parsedWifiOnlyDownloads = parseOptionalBool(
      'wifiOnlyDownloads',
      'invalid_wifi_only_downloads',
    );
    final parsedAiCopilot = parseOptionalBool(
      'aiCopilotEnabled',
      'invalid_ai_copilot',
    );
    final parsedPrivateSession = parseOptionalBool(
      'privateSession',
      'invalid_private_session',
    );
    final parsedPersonalization = parseOptionalBool(
      'personalizationEnabled',
      'invalid_personalization_enabled',
    );
    final parsedSaveHistory = parseOptionalBool(
      'saveListeningHistory',
      'invalid_save_listening_history',
    );
    final parsedAnalytics = parseOptionalBool(
      'analyticsEnabled',
      'invalid_analytics_enabled',
    );
    final parsedAiTrainingOptIn = parseOptionalBool(
      'aiModelTrainingOptIn',
      'invalid_ai_training_opt_in',
    );

    UpdateAudioPreferencesDto? parsedAudio;
    if (json.containsKey('audio')) {
      final raw = json['audio'];
      if (raw is! Map) {
        throw const BadRequestException(
          'audio must be a JSON object of audio preference settings.',
          code: 'invalid_audio_preferences',
        );
      }
      parsedAudio = UpdateAudioPreferencesDto.fromJson(
        Map<String, Object?>.from(raw),
      );
    }

    final dto = UpdatePreferencesDto(
      favoriteGenres: parsedGenres,
      preferredLanguage: parsedLanguage,
      darkMode: parsedDarkMode,
      onboardingCompleted: parsedOnboarding,
      pushNotificationsEnabled: parsedPushNotifications,
      dataSaverMode: parsedDataSaver,
      wifiOnlyDownloads: parsedWifiOnlyDownloads,
      aiCopilotEnabled: parsedAiCopilot,
      privateSession: parsedPrivateSession,
      personalizationEnabled: parsedPersonalization,
      saveListeningHistory: parsedSaveHistory,
      analyticsEnabled: parsedAnalytics,
      aiModelTrainingOptIn: parsedAiTrainingOptIn,
      audio: parsedAudio,
    );
    if (dto.isEmpty) {
      throw const BadRequestException(
        'At least one preference field must be provided.',
        code: 'empty_preferences_update',
      );
    }
    return dto;
  }
}
