import '../models/home_section_model.dart';
import '../services/home_service.dart';

/// Repository providing home feed sections.
class HomeRepository {
  HomeRepository({HomeService? service}) : _service = service ?? HomeService();

  final HomeService _service;

  Future<List<HomeSectionModel>> getHomeSections() async {
    final raw = await _service.fetchHomeSections();
    return raw.map(HomeSectionModel.fromMap).toList();
  }
}
