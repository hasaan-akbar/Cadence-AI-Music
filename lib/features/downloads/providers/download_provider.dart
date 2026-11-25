import 'package:flutter/foundation.dart';

import '../models/download_model.dart';
import '../repositories/download_repository.dart';

/// Manages active download tasks and offline vault tracks.
class DownloadProvider extends ChangeNotifier {
  DownloadProvider({DownloadRepository? repository})
    : _repository = repository ?? DownloadRepository();

  final DownloadRepository _repository;

  List<DownloadModel> _downloads = const <DownloadModel>[];
  bool _isLoading = false;

  List<DownloadModel> get downloads => _downloads;
  bool get isLoading => _isLoading;

  Future<void> loadDownloads() async {
    _isLoading = true;
    notifyListeners();
    try {
      _downloads = await _repository.getDownloadedTracks();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
