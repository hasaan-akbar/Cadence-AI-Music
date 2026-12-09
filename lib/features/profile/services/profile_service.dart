/// Service contract for reading and updating user profiles.
///
/// Pending integration with the custom Dart backend and MongoDB.
class ProfileService {
  const ProfileService();

  Future<Map<String, dynamic>?> fetchProfile(String userId) async {
    throw UnimplementedError(
      'ProfileService.fetchProfile requires Dart backend and MongoDB '
      'integration.',
    );
  }

  Future<void> updateProfile(String userId, Map<String, dynamic> data) async {
    throw UnimplementedError(
      'ProfileService.updateProfile requires Dart backend and MongoDB '
      'integration.',
    );
  }
}
