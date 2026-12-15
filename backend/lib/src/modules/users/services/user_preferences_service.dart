import '../../../shared/exceptions/api_exception.dart';
import '../../subscriptions/models/subscription_models.dart';
import '../../subscriptions/services/subscriptions_service.dart';
import '../dto/update_preferences_dto.dart';
import '../models/user_preferences_model.dart';
import '../repositories/user_preferences_repository.dart';

/// Business service for reading and persisting authenticated user onboarding
/// and listening preferences, enforcing backend premium entitlements for
/// Hi-Res audio tiers (SRS FR-SUB-02, BR-016).
class UserPreferencesService {
  const UserPreferencesService(this._repository, {this.entitlementService});

  final UserPreferencesRepository _repository;
  final SubscriptionsService? entitlementService;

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
    final audio = update.audio;
    if (audio != null && entitlementService != null) {
      final requestsHires =
          audio.streamingQuality == 'hires' ||
          audio.wifiStreamingQuality == 'hires' ||
          audio.downloadQuality == 'hires';
      if (requestsHires) {
        await entitlementService!.requireFeature(
          userId: userId,
          feature: PremiumFeature.hiresAudio,
        );
      }
    }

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
