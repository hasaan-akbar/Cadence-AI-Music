import '../models/home_feed_model.dart';
import '../models/home_section_model.dart';
import '../services/home_service.dart';

/// Repository coordinating Home Discovery feed data and user listening actions.
class HomeRepository {
  HomeRepository({HomeService? service}) : _service = service ?? HomeService();

  final HomeService _service;

  Future<HomeFeedModel> getHomeFeed({
    String? category,
    String? accessToken,
  }) async {
    final raw = await _service.fetchHomeFeed(
      category: category,
      accessToken: accessToken,
    );
    return HomeFeedModel.fromResponse(raw);
  }

  Future<List<HomeSectionModel>> getHomeSections({String? accessToken}) async {
    final raw = await _service.fetchHomeSections(accessToken: accessToken);
    return raw.map(HomeSectionModel.fromMap).toList(growable: false);
  }

  Future<void> recordRecentlyPlayed({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 0,
    String source = 'home_discovery',
  }) {
    return _service.recordRecentlyPlayed(
      trackId: trackId,
      accessToken: accessToken,
      listenedSeconds: listenedSeconds,
      source: source,
    );
  }

  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) {
    return _service.toggleTrackLike(trackId: trackId, accessToken: accessToken);
  }
}
