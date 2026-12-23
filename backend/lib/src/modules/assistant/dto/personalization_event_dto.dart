import '../../../shared/exceptions/api_exception.dart';
import '../models/personalization_models.dart';

/// Validated single listening interaction item inside a batch ingestion payload.
class RecordListeningEventItemDto {
  const RecordListeningEventItemDto({
    required this.eventType,
    this.trackId,
    this.trackTitle,
    this.artistId,
    this.artistName,
    this.genres = const <String>[],
    this.category,
    this.searchQuery,
    this.listenedSeconds,
    this.occurredAt,
  });

  final String eventType;
  final String? trackId;
  final String? trackTitle;
  final String? artistId;
  final String? artistName;
  final List<String> genres;
  final String? category;
  final String? searchQuery;
  final int? listenedSeconds;
  final DateTime? occurredAt;

  factory RecordListeningEventItemDto.fromJson(Map<String, dynamic> json) {
    final rawType = json['eventType'];
    if (rawType is! String ||
        !ListeningEventType.all.contains(rawType.trim().toLowerCase())) {
      throw const BadRequestException(
        'Invalid or unsupported eventType.',
        code: 'invalid_event_type',
      );
    }
    final eventType = rawType.trim().toLowerCase();

    final genres = <String>[];
    final rawGenres = json['genres'];
    if (rawGenres is List) {
      for (final g in rawGenres.take(6)) {
        if (g is String && g.trim().isNotEmpty) {
          final clean = g.trim();
          genres.add(clean.length > 48 ? clean.substring(0, 48) : clean);
        }
      }
    }

    int? listenedSeconds;
    final rawSeconds = json['listenedSeconds'];
    if (rawSeconds != null) {
      if (rawSeconds is! num || rawSeconds < 0 || rawSeconds > 86400) {
        throw const BadRequestException(
          'listenedSeconds must be between 0 and 86400.',
          code: 'invalid_listened_seconds',
        );
      }
      listenedSeconds = rawSeconds.round();
    }

    DateTime? occurredAt;
    final rawTime = json['occurredAt'];
    if (rawTime is String && rawTime.trim().isNotEmpty) {
      occurredAt = DateTime.tryParse(rawTime.trim())?.toUtc();
    }

    return RecordListeningEventItemDto(
      eventType: eventType,
      trackId: _cleanOptional(json['trackId'], maxLength: 120),
      trackTitle: _cleanOptional(json['trackTitle'], maxLength: 160),
      artistId: _cleanOptional(json['artistId'], maxLength: 120),
      artistName: _cleanOptional(json['artistName'], maxLength: 160),
      genres: List<String>.unmodifiable(genres),
      category: _cleanOptional(json['category'], maxLength: 64),
      searchQuery: _cleanOptional(json['searchQuery'], maxLength: 120),
      listenedSeconds: listenedSeconds,
      occurredAt: occurredAt,
    );
  }

  static String? _cleanOptional(Object? raw, {required int maxLength}) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return trimmed.length > maxLength
        ? trimmed.substring(0, maxLength)
        : trimmed;
  }
}

/// Validated request DTO for `POST /api/v1/assistant/personalization/events`.
/// Supports either a single event object or a batched `events` array (max 25).
class RecordListeningEventsDto {
  const RecordListeningEventsDto({required this.events});

  static const int maxBatchSize = 25;

  final List<RecordListeningEventItemDto> events;

  factory RecordListeningEventsDto.fromJson(Map<String, dynamic> json) {
    final rawBatch = json['events'];
    if (rawBatch != null) {
      if (rawBatch is! List || rawBatch.isEmpty) {
        throw const BadRequestException(
          '"events" must be a non-empty list.',
          code: 'empty_events_batch',
        );
      }
      if (rawBatch.length > maxBatchSize) {
        throw const BadRequestException(
          'At most $maxBatchSize events may be submitted per batch.',
          code: 'batch_too_large',
        );
      }
      final items = <RecordListeningEventItemDto>[];
      for (final entry in rawBatch) {
        if (entry is! Map) {
          throw const BadRequestException(
            'Each item in "events" must be a JSON object.',
            code: 'invalid_event_item',
          );
        }
        items.add(
          RecordListeningEventItemDto.fromJson(
            Map<String, dynamic>.from(entry),
          ),
        );
      }
      return RecordListeningEventsDto(
        events: List<RecordListeningEventItemDto>.unmodifiable(items),
      );
    }

    return RecordListeningEventsDto(
      events: <RecordListeningEventItemDto>[
        RecordListeningEventItemDto.fromJson(json),
      ],
    );
  }
}
