import 'package:flutter/foundation.dart';

import '../models/radio_station_model.dart';
import '../repositories/radio_repository.dart';

/// State provider for AI Radio stations and active station playback.
class RadioProvider extends ChangeNotifier {
  RadioProvider({RadioRepository? repository})
    : _repository = repository ?? RadioRepository();

  final RadioRepository _repository;

  List<RadioStationModel> _stations = const <RadioStationModel>[];
  RadioStationModel? _activeStation;
  bool _isLoading = false;

  List<RadioStationModel> get stations => _stations;
  RadioStationModel? get activeStation => _activeStation;
  bool get isLoading => _isLoading;

  Future<void> loadStations() async {
    _isLoading = true;
    notifyListeners();
    try {
      _stations = await _repository.getStations();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void selectStation(RadioStationModel station) {
    _activeStation = station;
    notifyListeners();
  }
}
