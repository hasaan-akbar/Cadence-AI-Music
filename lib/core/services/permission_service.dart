/// Coordinates runtime permission requests required by audio, storage, and notifications.
enum AppPermissionType { notifications, storage, microphone }

class PermissionService {
  const PermissionService();

  Future<bool> isPermissionGranted(AppPermissionType permission) async {
    return false;
  }

  Future<bool> requestPermission(AppPermissionType permission) async {
    return false;
  }
}
