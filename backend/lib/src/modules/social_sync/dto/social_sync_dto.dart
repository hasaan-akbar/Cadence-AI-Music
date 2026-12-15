import '../../../shared/exceptions/api_exception.dart';

/// Request DTO for `POST /api/v1/social-sync/sessions`.
class CreateSyncSessionDto {
  const CreateSyncSessionDto({
    required this.title,
    this.trackId,
    this.playlistId,
  });

  final String title;
  final String? trackId;
  final String? playlistId;

  static const Set<String> _allowedKeys = <String>{
    'title',
    'trackId',
    'playlistId',
  };

  factory CreateSyncSessionDto.fromJson(Map<String, Object?> json) {
    for (final key in json.keys) {
      if (!_allowedKeys.contains(key)) {
        throw BadRequestException('Unsupported field "$key".');
      }
    }
    final title = (json['title'] as String? ?? '').trim();
    if (title.length < 3 || title.length > 80) {
      throw const BadRequestException(
        'title must be between 3 and 80 characters.',
      );
    }
    final rawTrackId = json['trackId'];
    if (rawTrackId != null && rawTrackId is! String) {
      throw const BadRequestException('trackId must be a string.');
    }
    final rawPlaylistId = json['playlistId'];
    if (rawPlaylistId != null && rawPlaylistId is! String) {
      throw const BadRequestException('playlistId must be a string.');
    }
    final trackId = (rawTrackId as String?)?.trim();
    final playlistId = (rawPlaylistId as String?)?.trim();
    return CreateSyncSessionDto(
      title: title,
      trackId: (trackId == null || trackId.isEmpty) ? null : trackId,
      playlistId: (playlistId == null || playlistId.isEmpty)
          ? null
          : playlistId,
    );
  }
}

/// Request DTO for `POST /api/v1/social-sync/sessions/join`.
class JoinSyncSessionDto {
  const JoinSyncSessionDto({required this.inviteCode});

  final String inviteCode;

  static const Set<String> _allowedKeys = <String>{'inviteCode'};

  factory JoinSyncSessionDto.fromJson(Map<String, Object?> json) {
    for (final key in json.keys) {
      if (!_allowedKeys.contains(key)) {
        throw BadRequestException('Unsupported field "$key".');
      }
    }
    final code = (json['inviteCode'] as String? ?? '').trim().toUpperCase();
    if (code.length < 4 || code.length > 16) {
      throw const BadRequestException('inviteCode is invalid.');
    }
    return JoinSyncSessionDto(inviteCode: code);
  }
}

/// Request DTO for `PATCH /api/v1/social-sync/sessions/<sessionId>/playback`.
class UpdateSyncPlaybackDto {
  const UpdateSyncPlaybackDto({
    this.trackId,
    this.positionSeconds,
    this.isPlaying,
  });

  final String? trackId;
  final int? positionSeconds;
  final bool? isPlaying;

  static const Set<String> _allowedKeys = <String>{
    'trackId',
    'positionSeconds',
    'isPlaying',
  };

  factory UpdateSyncPlaybackDto.fromJson(Map<String, Object?> json) {
    if (json.isEmpty) {
      throw const BadRequestException(
        'Provide at least one playback field to update.',
      );
    }
    for (final key in json.keys) {
      if (!_allowedKeys.contains(key)) {
        throw BadRequestException('Unsupported field "$key".');
      }
    }

    final rawTrackId = json['trackId'];
    if (rawTrackId != null && rawTrackId is! String) {
      throw const BadRequestException('trackId must be a string.');
    }
    final rawPos = json['positionSeconds'];
    int? positionSeconds;
    if (rawPos != null) {
      if (rawPos is! num || rawPos.toInt() < 0 || rawPos.toInt() > 86400) {
        throw const BadRequestException(
          'positionSeconds must be an integer between 0 and 86400.',
        );
      }
      positionSeconds = rawPos.toInt();
    }
    final rawPlaying = json['isPlaying'];
    if (rawPlaying != null && rawPlaying is! bool) {
      throw const BadRequestException('isPlaying must be a boolean.');
    }

    final trackId = (rawTrackId as String?)?.trim();
    return UpdateSyncPlaybackDto(
      trackId: (trackId == null || trackId.isEmpty) ? null : trackId,
      positionSeconds: positionSeconds,
      isPlaying: rawPlaying as bool?,
    );
  }
}
