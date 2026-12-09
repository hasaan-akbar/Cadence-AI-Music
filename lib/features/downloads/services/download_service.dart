/// Service contract for resolving audio asset downloads for offline playback.
///
/// Pending integration with the custom Dart backend and MongoDB media storage.
class DownloadService {
  const DownloadService();

  Future<String> resolveTrackDownloadUrl(String storagePath) async {
    throw UnimplementedError(
      'DownloadService.resolveTrackDownloadUrl requires Dart backend and '
      'MongoDB media storage integration.',
    );
  }
}
