import '../models/download_model.dart';
import '../services/download_service.dart';

/// Repository coordinating offline downloads and local vault entries.
class DownloadRepository {
  DownloadRepository({DownloadService? service})
    : _service = service ?? DownloadService();

  final DownloadService _service;

  DownloadService get service => _service;

  Future<List<DownloadModel>> getDownloadedTracks() async {
    return const <DownloadModel>[];
  }
}
