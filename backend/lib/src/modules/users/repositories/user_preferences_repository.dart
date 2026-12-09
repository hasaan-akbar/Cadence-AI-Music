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
    final users = _connection.collection(DatabaseCollections.users);
    final doc = await users.findOne(where.eq('userId', userId));
    if (doc == null) return null;
    return _mapDocument(userId, doc);
  }

  @override
  Future<UserPreferencesModel?> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  }) async {
    final users = _connection.collection(DatabaseCollections.users);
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

    return UserPreferencesModel(
      userId: (doc['userId'] as String?) ?? userId,
      favoriteGenres: genres,
      preferredLanguage: (prefs['preferredLanguage'] as String?) ?? 'en',
      darkMode: (prefs['darkMode'] as bool?) ?? true,
      onboardingCompleted: (doc['onboardingCompleted'] as bool?) ?? false,
      updatedAt: updatedAt,
    );
  }
}
