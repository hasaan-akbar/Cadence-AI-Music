import '../models/profile_model.dart';
import '../services/profile_service.dart';

/// Repository coordinating user profile reads and updates.
class ProfileRepository {
  ProfileRepository({ProfileService? service})
    : _service = service ?? ProfileService();

  final ProfileService _service;

  Future<ProfileModel?> getProfile(String userId) async {
    final data = await _service.fetchProfile(userId);
    if (data == null) return null;
    return ProfileModel.fromMap(data);
  }

  Future<void> saveProfile(ProfileModel profile) {
    return _service.updateProfile(profile.userId, profile.toMap());
  }
}
