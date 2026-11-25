import 'package:flutter/foundation.dart';

import '../models/studio_settings_model.dart';
import '../repositories/studio_repository.dart';

/// State provider for AI Studio synthesis and stem isolation controls.
class StudioProvider extends ChangeNotifier {
  StudioProvider({StudioRepository? repository})
    : _repository = repository ?? StudioRepository();

  final StudioRepository _repository;

  StudioSettingsModel _settings = const StudioSettingsModel();
  bool _isProcessing = false;

  StudioSettingsModel get settings => _settings;
  bool get isProcessing => _isProcessing;

  void updateSettings(StudioSettingsModel newSettings) {
    _settings = newSettings;
    notifyListeners();
  }

  Future<void> synthesize() async {
    _isProcessing = true;
    notifyListeners();
    try {
      await _repository.runSynthesis(_settings);
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }
}
