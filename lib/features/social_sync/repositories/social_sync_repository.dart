import '../models/social_sync_model.dart';
import '../services/social_sync_service.dart';

/// Repository coordinating private Sonic Sync sessions, playback sync updates,
/// personal Sonic Summary, and owned playlist links.
class SocialSyncRepository {
  SocialSyncRepository({SocialSyncService? service})
    : _service = service ?? SocialSyncService();

  final SocialSyncService _service;

  Future<SocialSyncOverviewModel> getOverview({
    required String accessToken,
  }) async {
    final data = await _service.fetchOverview(accessToken: accessToken);
    final rawSessions = data['activeSessions'];
    final sessions = rawSessions is List
        ? rawSessions
              .whereType<Map>()
              .map(
                (s) => SyncSessionModel.fromMap(Map<String, dynamic>.from(s)),
              )
              .toList(growable: false)
        : const <SyncSessionModel>[];
    final rawSummary = data['sonicSummary'];
    final summary = rawSummary is Map
        ? PersonalSonicSummaryModel.fromMap(
            Map<String, dynamic>.from(rawSummary),
          )
        : const PersonalSonicSummaryModel();
    final rawPlaylists = data['playlists'];
    final playlists = rawPlaylists is List
        ? rawPlaylists
              .whereType<Map>()
              .map(
                (p) =>
                    SyncablePlaylistModel.fromMap(Map<String, dynamic>.from(p)),
              )
              .toList(growable: false)
        : const <SyncablePlaylistModel>[];

    return SocialSyncOverviewModel(
      activeSessions: sessions,
      sonicSummary: summary,
      playlists: playlists,
    );
  }

  Future<SyncSessionModel> createSession({
    required String accessToken,
    required String title,
    String? trackId,
    String? playlistId,
  }) async {
    final data = await _service.createSession(
      accessToken: accessToken,
      title: title,
      trackId: trackId,
      playlistId: playlistId,
    );
    return SyncSessionModel.fromMap(data);
  }

  Future<SyncSessionModel> joinSession({
    required String accessToken,
    required String inviteCode,
  }) async {
    final data = await _service.joinSession(
      accessToken: accessToken,
      inviteCode: inviteCode,
    );
    return SyncSessionModel.fromMap(data);
  }

  Future<SyncSessionModel> refreshSession({
    required String accessToken,
    required String sessionId,
  }) async {
    final data = await _service.fetchSession(
      accessToken: accessToken,
      sessionId: sessionId,
    );
    return SyncSessionModel.fromMap(data);
  }

  Future<SyncSessionModel> updatePlayback({
    required String accessToken,
    required String sessionId,
    String? trackId,
    int? positionSeconds,
    bool? isPlaying,
  }) async {
    final data = await _service.updatePlayback(
      accessToken: accessToken,
      sessionId: sessionId,
      trackId: trackId,
      positionSeconds: positionSeconds,
      isPlaying: isPlaying,
    );
    return SyncSessionModel.fromMap(data);
  }

  Future<void> leaveSession({
    required String accessToken,
    required String sessionId,
  }) async {
    await _service.leaveSession(accessToken: accessToken, sessionId: sessionId);
  }

  Future<void> endSession({
    required String accessToken,
    required String sessionId,
  }) async {
    await _service.endSession(accessToken: accessToken, sessionId: sessionId);
  }
}
