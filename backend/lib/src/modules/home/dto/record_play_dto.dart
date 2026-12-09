import '../../../shared/exceptions/api_exception.dart';

/// Validated request payload for `POST /api/v1/home/recently-played`.
class RecordPlayDto {
  const RecordPlayDto({
    required this.trackId,
    this.listenedSeconds = 0,
    this.source = 'home_discovery',
  });

  final String trackId;
  final int listenedSeconds;
  final String source;

  factory RecordPlayDto.fromJson(Map<String, Object?> json) {
    final rawTrackId = json['trackId'];
    if (rawTrackId is! String || rawTrackId.trim().isEmpty) {
      throw const BadRequestException(
        'trackId is required.',
        code: 'invalid_track_id',
      );
    }
    final trackId = rawTrackId.trim();
    if (trackId.length > 120) {
      throw const BadRequestException(
        'trackId is invalid.',
        code: 'invalid_track_id',
      );
    }

    var listenedSeconds = 0;
    final rawSeconds = json['listenedSeconds'];
    if (rawSeconds != null) {
      if (rawSeconds is! num || rawSeconds < 0) {
        throw const BadRequestException(
          'listenedSeconds must be a non-negative number.',
          code: 'invalid_listened_seconds',
        );
      }
      listenedSeconds = rawSeconds.toInt();
    }

    var source = 'home_discovery';
    final rawSource = json['source'];
    if (rawSource is String && rawSource.trim().isNotEmpty) {
      source = rawSource.trim().substring(
        0,
        rawSource.trim().length > 40 ? 40 : rawSource.trim().length,
      );
    }

    return RecordPlayDto(
      trackId: trackId,
      listenedSeconds: listenedSeconds,
      source: source,
    );
  }
}
