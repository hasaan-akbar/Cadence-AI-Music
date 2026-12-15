/// Allowed aggregation time windows for `GET /api/v1/insights`.
abstract final class InsightsPeriodValues {
  static const String week = 'week';
  static const String month = 'month';
  static const String all = 'all';

  static const Set<String> allValues = <String>{week, month, all};
}

/// Raw playback event read strictly for one authenticated user from
/// `listening_history`.
class ListeningEventRecord {
  const ListeningEventRecord({
    required this.userId,
    required this.trackId,
    required this.listenedSeconds,
    required this.playedAt,
    this.source = 'player',
  });

  final String userId;
  final String trackId;
  final int listenedSeconds;
  final DateTime playedAt;
  final String source;

  factory ListeningEventRecord.fromDocument(Map<String, dynamic> doc) {
    final rawPlayedAt = doc['playedAt'];
    DateTime playedAt;
    if (rawPlayedAt is DateTime) {
      playedAt = rawPlayedAt.toUtc();
    } else if (rawPlayedAt is String) {
      playedAt =
          DateTime.tryParse(rawPlayedAt)?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    } else {
      playedAt = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }

    return ListeningEventRecord(
      userId: (doc['userId'] as String?) ?? '',
      trackId: (doc['trackId'] as String?) ?? '',
      listenedSeconds: ((doc['listenedSeconds'] as num?)?.toInt() ?? 0).clamp(
        0,
        86400,
      ),
      playedAt: playedAt,
      source: (doc['source'] as String?) ?? 'player',
    );
  }
}

/// Minimal track metadata joined from canonical `tracks` for aggregation.
class InsightsTrackMetadata {
  const InsightsTrackMetadata({
    required this.trackId,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumTitle,
    this.artworkUrl,
    this.audioUrl = '',
    this.durationSeconds = 0,
    this.genres = const <String>[],
    this.bpm,
  });

  final String trackId;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumTitle;
  final String? artworkUrl;
  final String audioUrl;
  final int durationSeconds;
  final List<String> genres;
  final int? bpm;

  factory InsightsTrackMetadata.fromDocument(Map<String, dynamic> doc) {
    final rawGenres = doc['genres'];
    final genres = rawGenres is List
        ? rawGenres
              .whereType<String>()
              .map((g) => g.trim())
              .where((g) => g.isNotEmpty)
              .toList(growable: false)
        : const <String>[];

    return InsightsTrackMetadata(
      trackId: (doc['trackId'] as String?) ?? '',
      title: (doc['title'] as String?) ?? '',
      artistId: (doc['artistId'] as String?) ?? '',
      artistName: (doc['artistName'] as String?) ?? '',
      albumTitle: doc['albumTitle'] as String?,
      artworkUrl: doc['artworkUrl'] as String?,
      audioUrl: (doc['audioUrl'] as String?) ?? '',
      durationSeconds: (doc['durationSeconds'] as num?)?.toInt() ?? 0,
      genres: genres,
      bpm: (doc['bpm'] as num?)?.toInt(),
    );
  }
}

/// Minimal artist metadata joined from canonical `artists` for artwork display.
class InsightsArtistMetadata {
  const InsightsArtistMetadata({
    required this.artistId,
    required this.name,
    this.imageUrl,
  });

  final String artistId;
  final String name;
  final String? imageUrl;

  factory InsightsArtistMetadata.fromDocument(Map<String, dynamic> doc) {
    return InsightsArtistMetadata(
      artistId: (doc['artistId'] as String?) ?? '',
      name: (doc['name'] as String?) ?? '',
      imageUrl: (doc['imageUrl'] as String?) ?? (doc['avatarUrl'] as String?),
    );
  }
}

/// User-scoped prompt record extracted from `ai_tasks` for prompt memory stats.
class InsightsPromptRecord {
  const InsightsPromptRecord({required this.prompt, required this.createdAt});

  final String prompt;
  final DateTime createdAt;

  factory InsightsPromptRecord.fromDocument(Map<String, dynamic> doc) {
    String prompt = '';
    final params = doc['parameters'];
    if (params is Map<String, dynamic> && params['prompt'] is String) {
      prompt = (params['prompt'] as String).trim();
    } else if (doc['prompt'] is String) {
      prompt = (doc['prompt'] as String).trim();
    }
    final rawCreated = doc['createdAt'];
    final createdAt = rawCreated is DateTime
        ? rawCreated.toUtc()
        : (rawCreated is String
              ? DateTime.tryParse(rawCreated)?.toUtc() ??
                    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
              : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));
    return InsightsPromptRecord(prompt: prompt, createdAt: createdAt);
  }
}

class HourlyListeningBucket {
  const HourlyListeningBucket({
    required this.hour,
    required this.minutes,
    required this.playCount,
    this.averageBpm,
    this.topGenre,
  });

  final int hour;
  final int minutes;
  final int playCount;
  final int? averageBpm;
  final String? topGenre;

  Map<String, Object?> toJson() => <String, Object?>{
    'hour': hour,
    'minutes': minutes,
    'playCount': playCount,
    'averageBpm': averageBpm,
    'topGenre': topGenre,
  };
}

class DailyListeningBucket {
  const DailyListeningBucket({
    required this.date,
    required this.label,
    required this.minutes,
    required this.playCount,
  });

  final String date;
  final String label;
  final int minutes;
  final int playCount;

  Map<String, Object?> toJson() => <String, Object?>{
    'date': date,
    'label': label,
    'minutes': minutes,
    'playCount': playCount,
  };
}

class GenreBreakdownEntry {
  const GenreBreakdownEntry({
    required this.genre,
    required this.minutes,
    required this.playCount,
    required this.percentage,
  });

  final String genre;
  final int minutes;
  final int playCount;
  final int percentage;

  Map<String, Object?> toJson() => <String, Object?>{
    'genre': genre,
    'minutes': minutes,
    'playCount': playCount,
    'percentage': percentage,
  };
}

class TopArtistSummary {
  const TopArtistSummary({
    required this.artistId,
    required this.name,
    this.artworkUrl,
    required this.minutes,
    required this.playCount,
    required this.sharePercent,
  });

  final String artistId;
  final String name;
  final String? artworkUrl;
  final int minutes;
  final int playCount;
  final int sharePercent;

  Map<String, Object?> toJson() => <String, Object?>{
    'artistId': artistId,
    'name': name,
    'artworkUrl': artworkUrl,
    'minutes': minutes,
    'playCount': playCount,
    'sharePercent': sharePercent,
  };
}

class TopTrackSummary {
  const TopTrackSummary({
    required this.trackId,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumTitle,
    this.artworkUrl,
    required this.audioUrl,
    required this.durationSeconds,
    required this.playCount,
    required this.minutes,
  });

  final String trackId;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumTitle;
  final String? artworkUrl;
  final String audioUrl;
  final int durationSeconds;
  final int playCount;
  final int minutes;

  Map<String, Object?> toJson() => <String, Object?>{
    'trackId': trackId,
    'title': title,
    'artistId': artistId,
    'artistName': artistName,
    'albumTitle': albumTitle,
    'artworkUrl': artworkUrl,
    'audioUrl': audioUrl,
    'durationSeconds': durationSeconds,
    'playCount': playCount,
    'minutes': minutes,
  };
}

class PromptHighlightEntry {
  const PromptHighlightEntry({required this.label, required this.count});

  final String label;
  final int count;

  Map<String, Object?> toJson() => <String, Object?>{
    'label': label,
    'count': count,
  };
}

/// Complete aggregated Listening Insights payload for a single authenticated
/// user and timeframe (SRS Screen 22, FR-AN-01; strictly non-medical).
class ListeningInsightsSnapshot {
  const ListeningInsightsSnapshot({
    required this.userId,
    required this.period,
    required this.generatedAt,
    required this.totalSeconds,
    required this.totalMinutesListened,
    required this.totalPlays,
    required this.uniqueTracksCount,
    required this.uniqueArtistsCount,
    required this.sessionsCount,
    required this.activeDaysCount,
    required this.likedTracksCount,
    this.averageBpm,
    required this.discoveryDiversityPercent,
    this.peakHour,
    required this.hourlyActivity,
    required this.dailyActivity,
    required this.topGenres,
    required this.genreBreakdown,
    required this.topArtistIds,
    required this.topArtists,
    required this.topTracks,
    required this.promptHighlights,
  });

  final String userId;
  final String period;
  final DateTime generatedAt;
  final int totalSeconds;
  final int totalMinutesListened;
  final int totalPlays;
  final int uniqueTracksCount;
  final int uniqueArtistsCount;
  final int sessionsCount;
  final int activeDaysCount;
  final int likedTracksCount;
  final int? averageBpm;
  final int discoveryDiversityPercent;
  final int? peakHour;
  final List<HourlyListeningBucket> hourlyActivity;
  final List<DailyListeningBucket> dailyActivity;
  final List<String> topGenres;
  final List<GenreBreakdownEntry> genreBreakdown;
  final List<String> topArtistIds;
  final List<TopArtistSummary> topArtists;
  final List<TopTrackSummary> topTracks;
  final List<PromptHighlightEntry> promptHighlights;

  Map<String, Object?> toApiJson() {
    return <String, Object?>{
      'userId': userId,
      'period': period,
      'generatedAt': generatedAt.toUtc().toIso8601String(),
      'totalSeconds': totalSeconds,
      'totalMinutesListened': totalMinutesListened,
      'totalPlays': totalPlays,
      'uniqueTracksCount': uniqueTracksCount,
      'uniqueArtistsCount': uniqueArtistsCount,
      'sessionsCount': sessionsCount,
      'activeDaysCount': activeDaysCount,
      'likedTracksCount': likedTracksCount,
      'averageBpm': averageBpm,
      'discoveryDiversityPercent': discoveryDiversityPercent,
      'peakHour': peakHour,
      'hourlyActivity': hourlyActivity.map((b) => b.toJson()).toList(),
      'dailyActivity': dailyActivity.map((d) => d.toJson()).toList(),
      'topGenres': topGenres,
      'genreBreakdown': genreBreakdown.map((g) => g.toJson()).toList(),
      'topArtistIds': topArtistIds,
      'topArtists': topArtists.map((a) => a.toJson()).toList(),
      'topTracks': topTracks.map((t) => t.toJson()).toList(),
      'promptHighlights': promptHighlights.map((p) => p.toJson()).toList(),
    };
  }

  Map<String, dynamic> toCacheDocument() {
    return <String, dynamic>{...toApiJson(), 'updatedAt': generatedAt.toUtc()};
  }
}
