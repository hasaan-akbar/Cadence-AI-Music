import 'dart:math';

import '../../../shared/exceptions/api_exception.dart';
import '../dto/social_sync_dto.dart';
import '../models/social_sync_models.dart';
import '../repositories/social_sync_repository.dart';

/// Business service for strictly authenticated, private-by-default Social Sonic
/// Sync sessions, invite-code membership, host-only playback synchronization,
/// and real personal Sonic Summary aggregation (SRS Screen 41, §2.3, §12.4).
class SocialSyncService {
  SocialSyncService(this._repository, {Random? random})
    : _random = random ?? Random.secure();

  final SocialSyncRepository _repository;
  final Random _random;

  static const int maxMembersPerSession = 12;

  /// Returns the caller's active private sync sessions, real personal Sonic
  /// Summary, and owned playlists available to link to a session.
  Future<Map<String, Object?>> getOverview(String userId) async {
    final sessions = await _repository.listActiveSessionsForUser(userId);
    final hydratedSessions = <Map<String, Object?>>[];
    for (final s in sessions) {
      hydratedSessions.add(await _hydrateSession(s, callerUserId: userId));
    }

    final summary = await _repository.computePersonalSonicSummary(userId);
    final playlists = await _repository.listUserPlaylists(userId);

    return <String, Object?>{
      'activeSessions': hydratedSessions,
      'sonicSummary': summary.toApiJson(),
      'playlists': playlists.map((p) => p.toApiJson()).toList(growable: false),
    };
  }

  /// Creates a new private-by-default listening sync session hosted by [userId].
  Future<Map<String, Object?>> createSession({
    required String userId,
    required CreateSyncSessionDto dto,
  }) async {
    if (dto.trackId != null) {
      final track = await _repository.findTrackById(dto.trackId!);
      if (track == null) {
        throw const NotFoundException('Selected track was not found.');
      }
    }
    if (dto.playlistId != null) {
      final accessible = await _repository.isPlaylistAccessibleToUser(
        playlistId: dto.playlistId!,
        userId: userId,
      );
      if (!accessible) {
        throw const ForbiddenException(
          'You do not have permission to link this playlist.',
        );
      }
    }

    final now = DateTime.now().toUtc();
    final record = SyncSessionRecord(
      sessionId: _generateSessionId(),
      inviteCode: _generateInviteCode(),
      title: dto.title,
      hostUserId: userId,
      memberIds: <String>[userId],
      isPrivate: true,
      status: 'active',
      currentTrackId: dto.trackId,
      playlistId: dto.playlistId,
      positionSeconds: 0,
      isPlaying: dto.trackId != null,
      createdAt: now,
      updatedAt: now,
    );
    final created = await _repository.createSession(record);
    return _hydrateSession(created, callerUserId: userId);
  }

  /// Joins an active private session using its invite code.
  Future<Map<String, Object?>> joinByInviteCode({
    required String userId,
    required JoinSyncSessionDto dto,
  }) async {
    final session = await _repository.findActiveSessionByInviteCode(
      dto.inviteCode,
    );
    if (session == null || !session.isActive) {
      throw const NotFoundException(
        'No active sync session matches that invite code.',
      );
    }

    if (session.isMember(userId)) {
      return _hydrateSession(session, callerUserId: userId);
    }
    if (session.memberIds.length >= maxMembersPerSession) {
      throw const ConflictException(
        'This sync session has reached its maximum participant limit.',
      );
    }

    final updated = await _repository.updateSession(
      session.copyWith(
        memberIds: <String>[...session.memberIds, userId],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    return _hydrateSession(updated, callerUserId: userId);
  }

  /// Returns live session state strictly for verified session members (`403`
  /// for non-members).
  Future<Map<String, Object?>> getSession({
    required String userId,
    required String sessionId,
  }) async {
    final session = await _repository.findSessionById(sessionId.trim());
    if (session == null) {
      throw const NotFoundException('Sync session not found.');
    }
    if (!session.isMember(userId)) {
      throw const ForbiddenException(
        'Only invited members can view this private sync session.',
      );
    }
    return _hydrateSession(session, callerUserId: userId);
  }

  /// Updates synchronized playback state (strictly host-only).
  Future<Map<String, Object?>> updatePlayback({
    required String userId,
    required String sessionId,
    required UpdateSyncPlaybackDto dto,
  }) async {
    final session = await _repository.findSessionById(sessionId.trim());
    if (session == null) {
      throw const NotFoundException('Sync session not found.');
    }
    if (!session.isActive) {
      throw const ConflictException('This sync session has already ended.');
    }
    if (!session.isHost(userId)) {
      throw const ForbiddenException(
        'Only the session host can update synchronized playback.',
      );
    }
    if (dto.trackId != null) {
      final track = await _repository.findTrackById(dto.trackId!);
      if (track == null) {
        throw const NotFoundException('Selected track was not found.');
      }
    }

    final updated = await _repository.updateSession(
      session.copyWith(
        currentTrackId: dto.trackId ?? session.currentTrackId,
        positionSeconds: dto.positionSeconds ?? session.positionSeconds,
        isPlaying: dto.isPlaying ?? session.isPlaying,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    return _hydrateSession(updated, callerUserId: userId);
  }

  /// Allows a non-host participant to leave a private sync session.
  Future<Map<String, Object?>> leaveSession({
    required String userId,
    required String sessionId,
  }) async {
    final session = await _repository.findSessionById(sessionId.trim());
    if (session == null) {
      throw const NotFoundException('Sync session not found.');
    }
    if (!session.isMember(userId)) {
      throw const ForbiddenException(
        'You are not a member of this sync session.',
      );
    }
    if (session.isHost(userId)) {
      throw const BadRequestException(
        'Hosts cannot leave an active session; end the session instead.',
      );
    }

    final remaining = session.memberIds
        .where((id) => id != userId)
        .toList(growable: false);
    await _repository.updateSession(
      session.copyWith(memberIds: remaining, updatedAt: DateTime.now().toUtc()),
    );
    return <String, Object?>{'left': true, 'sessionId': session.sessionId};
  }

  /// Ends a private sync session (strictly host-only).
  Future<Map<String, Object?>> endSession({
    required String userId,
    required String sessionId,
  }) async {
    final session = await _repository.findSessionById(sessionId.trim());
    if (session == null) {
      throw const NotFoundException('Sync session not found.');
    }
    if (!session.isHost(userId)) {
      throw const ForbiddenException(
        'Only the session host can end this sync session.',
      );
    }
    await _repository.updateSession(
      session.copyWith(
        status: 'ended',
        isPlaying: false,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    return <String, Object?>{'ended': true, 'sessionId': session.sessionId};
  }

  Future<Map<String, Object?>> _hydrateSession(
    SyncSessionRecord session, {
    required String callerUserId,
  }) async {
    final members = await _repository.fetchMembers(
      userIds: session.memberIds,
      hostUserId: session.hostUserId,
    );
    SyncTrackSnapshot? track;
    if (session.currentTrackId != null &&
        session.currentTrackId!.trim().isNotEmpty) {
      track = await _repository.findTrackById(session.currentTrackId!);
    }
    return session.toApiJson(
      callerUserId: callerUserId,
      members: members,
      currentTrack: track,
    );
  }

  String _generateSessionId() {
    final buf = StringBuffer('syn_');
    for (var i = 0; i < 8; i++) {
      buf.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  String _generateInviteCode() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final buf = StringBuffer('CAD-');
    for (var i = 0; i < 4; i++) {
      buf.write(alphabet[_random.nextInt(alphabet.length)]);
    }
    return buf.toString();
  }
}
