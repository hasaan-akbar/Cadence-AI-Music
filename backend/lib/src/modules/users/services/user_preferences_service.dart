import '../../../shared/exceptions/api_exception.dart';
import '../dto/update_preferences_dto.dart';
import '../models/user_preferences_model.dart';
import '../repositories/user_preferences_repository.dart';

/// Business service for reading and persisting authenticated user onboarding
/// and listening preferences.
class UserPreferencesService {
  const UserPreferencesService(this._repository);

  final UserPreferencesRepository _repository;

  Future<UserPreferencesModel> getPreferences(String userId) async {
    final preferences = await _repository.findPreferencesByUserId(userId);
    if (preferences == null) {
      throw const NotFoundException('User preferences record was not found.');
    }
    return preferences;
  }

  Future<UserPreferencesModel> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  }) async {
    final updated = await _repository.updatePreferences(
      userId: userId,
      update: update,
    );
    if (updated == null) {
      throw const NotFoundException('User account was not found.');
    }
    return updated;
  }
}
