import '../../../core/services/storage_service.dart';

/// Handles downloading audio assets from Firebase Storage for offline playback.
class DownloadService {
  DownloadService({StorageService? storageService})
    : _storageService = storageService ?? StorageService();

  final StorageService _storageService;

  StorageService get storage => _storageService;

  Future<String> resolveTrackDownloadUrl(String storagePath) {
    return _storageService.getDownloadUrl(storagePath);
  }
}
