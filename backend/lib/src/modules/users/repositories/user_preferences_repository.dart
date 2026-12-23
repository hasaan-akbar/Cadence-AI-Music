import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../dto/update_preferences_dto.dart';
import '../models/user_preferences_model.dart';

/// Repository contract for reading and updating user onboarding & listening
/// preferences on the canonical `users` record.
abstract interface class UserPreferencesRepository {
  Future<UserPreferencesModel?> findPreferencesByUserId(String userId);

  Future<UserPreferencesModel?> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  });
}

/// MongoDB implementation reusing the existing `users` collection.
class MongoUserPreferencesRepository implements UserPreferencesRepository {
  const MongoUserPreferencesRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<UserPreferencesModel?> findPreferencesByUserId(String userId) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final doc = await users.findOne(where.eq('userId', userId));
    if (doc == null) return null;
    return _mapDocument(userId, doc);
  }

  @override
  Future<UserPreferencesModel?> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  }) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final now = DateTime.now().toUtc();
    var modifier = modify.set('updatedAt', now);

    if (update.favoriteGenres != null) {
      modifier = modifier.set(
        'preferences.favoriteGenres',
        update.favoriteGenres,
      );
    }
    if (update.preferredLanguage != null) {
      modifier = modifier.set(
        'preferences.preferredLanguage',
        update.preferredLanguage,
      );
    }
    if (update.darkMode != null) {
      modifier = modifier.set('preferences.darkMode', update.darkMode);
    }
    if (update.onboardingCompleted != null) {
      modifier = modifier.set(
        'onboardingCompleted',
        update.onboardingCompleted,
      );
    }
    if (update.pushNotificationsEnabled != null) {
      modifier = modifier.set(
        'preferences.pushNotificationsEnabled',
        update.pushNotificationsEnabled,
      );
    }
    if (update.dataSaverMode != null) {
      modifier = modifier.set(
        'preferences.dataSaverMode',
        update.dataSaverMode,
      );
    }
    if (update.wifiOnlyDownloads != null) {
      modifier = modifier.set(
        'preferences.wifiOnlyDownloads',
        update.wifiOnlyDownloads,
      );
    }
    if (update.aiCopilotEnabled != null) {
      modifier = modifier.set(
        'preferences.aiCopilotEnabled',
        update.aiCopilotEnabled,
      );
    }
    if (update.privateSession != null) {
      modifier = modifier.set(
        'preferences.privateSession',
        update.privateSession,
      );
    }
    if (update.personalizationEnabled != null) {
      modifier = modifier.set(
        'preferences.personalizationEnabled',
        update.personalizationEnabled,
      );
    }
    if (update.saveListeningHistory != null) {
      modifier = modifier.set(
        'preferences.saveListeningHistory',
        update.saveListeningHistory,
      );
    }
    if (update.analyticsEnabled != null) {
      modifier = modifier.set(
        'preferences.analyticsEnabled',
        update.analyticsEnabled,
      );
    }
    if (update.aiModelTrainingOptIn != null) {
      modifier = modifier.set(
        'preferences.aiModelTrainingOptIn',
        update.aiModelTrainingOptIn,
      );
    }
    final audio = update.audio;
    if (audio != null) {
      if (audio.streamingQuality != null) {
        modifier = modifier.set(
          'preferences.audio.streamingQuality',
          audio.streamingQuality,
        );
      }
      if (audio.wifiStreamingQuality != null) {
        modifier = modifier.set(
          'preferences.audio.wifiStreamingQuality',
          audio.wifiStreamingQuality,
        );
      }
      if (audio.downloadQuality != null) {
        modifier = modifier.set(
          'preferences.audio.downloadQuality',
          audio.downloadQuality,
        );
      }
      if (audio.crossfadeSeconds != null) {
        modifier = modifier.set(
          'preferences.audio.crossfadeSeconds',
          audio.crossfadeSeconds,
        );
      }
      if (audio.gaplessPlayback != null) {
        modifier = modifier.set(
          'preferences.audio.gaplessPlayback',
          audio.gaplessPlayback,
        );
      }
      if (audio.normalizeVolume != null) {
        modifier = modifier.set(
          'preferences.audio.normalizeVolume',
          audio.normalizeVolume,
        );
      }
      if (audio.monoAudio != null) {
        modifier = modifier.set('preferences.audio.monoAudio', audio.monoAudio);
      }
      if (audio.channelBalance != null) {
        modifier = modifier.set(
          'preferences.audio.channelBalance',
          audio.channelBalance,
        );
      }
      if (audio.bufferProfile != null) {
        modifier = modifier.set(
          'preferences.audio.bufferProfile',
          audio.bufferProfile,
        );
      }
      if (audio.equalizerEnabled != null) {
        modifier = modifier.set(
          'preferences.audio.equalizerEnabled',
          audio.equalizerEnabled,
        );
      }
      if (audio.equalizerPreset != null) {
        modifier = modifier.set(
          'preferences.audio.equalizerPreset',
          audio.equalizerPreset,
        );
      }
      if (audio.equalizerPreampDb != null) {
        modifier = modifier.set(
          'preferences.audio.equalizerPreampDb',
          audio.equalizerPreampDb,
        );
      }
      if (audio.equalizerBands != null) {
        modifier = modifier.set(
          'preferences.audio.equalizerBands',
          audio.equalizerBands,
        );
      }
    }

    final result = await users.updateOne(where.eq('userId', userId), modifier);
    if (result.nMatched == 0) {
      return null;
    }

    return findPreferencesByUserId(userId);
  }

  static UserPreferencesModel _mapDocument(
    String userId,
    Map<String, dynamic> doc,
  ) {
    final rawPrefs = doc['preferences'];
    final prefs = rawPrefs is Map<String, dynamic>
        ? rawPrefs
        : const <String, dynamic>{};

    final rawGenres = prefs['favoriteGenres'];
    final genres = rawGenres is List
        ? rawGenres.whereType<String>().toList(growable: false)
        : const <String>[];

    final rawUpdatedAt = doc['updatedAt'];
    final updatedAt = rawUpdatedAt is DateTime
        ? rawUpdatedAt.toUtc()
        : (rawUpdatedAt is String
              ? DateTime.tryParse(rawUpdatedAt)?.toUtc()
              : null);

    final rawAudio = prefs['audio'];
    final audioPrefs = AudioPreferencesModel.fromDocument(
      rawAudio is Map ? Map<String, dynamic>.from(rawAudio) : null,
    );

    return UserPreferencesModel(
      userId: (doc['userId'] as String?) ?? userId,
      favoriteGenres: genres,
      preferredLanguage: (prefs['preferredLanguage'] as String?) ?? 'en',
      darkMode: (prefs['darkMode'] as bool?) ?? true,
      onboardingCompleted: (doc['onboardingCompleted'] as bool?) ?? false,
      pushNotificationsEnabled:
          (prefs['pushNotificationsEnabled'] as bool?) ?? true,
      dataSaverMode: (prefs['dataSaverMode'] as bool?) ?? false,
      wifiOnlyDownloads: (prefs['wifiOnlyDownloads'] as bool?) ?? true,
      aiCopilotEnabled: (prefs['aiCopilotEnabled'] as bool?) ?? true,
      privateSession: (prefs['privateSession'] as bool?) ?? false,
      personalizationEnabled:
          (prefs['personalizationEnabled'] as bool?) ?? true,
      saveListeningHistory: (prefs['saveListeningHistory'] as bool?) ?? true,
      analyticsEnabled: (prefs['analyticsEnabled'] as bool?) ?? true,
      aiModelTrainingOptIn: (prefs['aiModelTrainingOptIn'] as bool?) ?? false,
      audio: audioPrefs,
      updatedAt: updatedAt,
    );
  }
}
