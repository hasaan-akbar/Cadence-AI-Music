import '../../music_player/models/track_model.dart';

/// Timeframe windows supported by `/api/v1/insights` (SRS Screen 22).
enum InsightsPeriod {
  week(apiValue: 'week', label: 'This Week'),
  month(apiValue: 'month', label: 'This Month'),
  all(apiValue: 'all', label: 'All Time');

  const InsightsPeriod({required this.apiValue, required this.label});

  final String apiValue;
  final String label;

  static InsightsPeriod fromRaw(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'month':
        return InsightsPeriod.month;
      case 'all':
        return InsightsPeriod.all;
      case 'week':
      default:
        return InsightsPeriod.week;
    }
  }
}

class HourlyActivityPoint {
  const HourlyActivityPoint({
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

  String get timeLabel {
    final hh = hour.toString().padLeft(2, '0');
    final periodOfDay = hour < 5
        ? 'Night'
        : (hour < 12
              ? 'Morning'
              : (hour < 17 ? 'Afternoon' : (hour < 21 ? 'Evening' : 'Night')));
    return '$hh:00 $periodOfDay';
  }

  factory HourlyActivityPoint.fromMap(Map<String, dynamic> map) {
    return HourlyActivityPoint(
      hour: (map['hour'] as num?)?.toInt() ?? 0,
      minutes: (map['minutes'] as num?)?.toInt() ?? 0,
      playCount: (map['playCount'] as num?)?.toInt() ?? 0,
      averageBpm: (map['averageBpm'] as num?)?.toInt(),
      topGenre: map['topGenre'] as String?,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'hour': hour,
    'minutes': minutes,
    'playCount': playCount,
    'averageBpm': averageBpm,
    'topGenre': topGenre,
  };
}

class DailyActivityPoint {
  const DailyActivityPoint({
    required this.date,
    required this.label,
    required this.minutes,
    required this.playCount,
  });

  final String date;
  final String label;
  final int minutes;
  final int playCount;

  factory DailyActivityPoint.fromMap(Map<String, dynamic> map) {
    return DailyActivityPoint(
      date: (map['date'] as String?) ?? '',
      label: (map['label'] as String?) ?? '',
      minutes: (map['minutes'] as num?)?.toInt() ?? 0,
      playCount: (map['playCount'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'date': date,
    'label': label,
    'minutes': minutes,
    'playCount': playCount,
  };
}

class GenreInsightItem {
  const GenreInsightItem({
    required this.genre,
    required this.minutes,
    required this.playCount,
    required this.percentage,
  });

  final String genre;
  final int minutes;
  final int playCount;
  final int percentage;

  factory GenreInsightItem.fromMap(Map<String, dynamic> map) {
    return GenreInsightItem(
      genre: (map['genre'] as String?) ?? '',
      minutes: (map['minutes'] as num?)?.toInt() ?? 0,
      playCount: (map['playCount'] as num?)?.toInt() ?? 0,
      percentage: (map['percentage'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'genre': genre,
    'minutes': minutes,
    'playCount': playCount,
    'percentage': percentage,
  };
}

class TopArtistInsight {
  const TopArtistInsight({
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

  String get formattedDuration {
    if (minutes >= 60) {
      final hours = minutes / 60.0;
      return '${hours.toStringAsFixed(1)} hrs streamed';
    }
    return '$minutes min streamed';
  }

  factory TopArtistInsight.fromMap(Map<String, dynamic> map) {
    return TopArtistInsight(
      artistId: (map['artistId'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      artworkUrl: map['artworkUrl'] as String?,
      minutes: (map['minutes'] as num?)?.toInt() ?? 0,
      playCount: (map['playCount'] as num?)?.toInt() ?? 0,
      sharePercent: (map['sharePercent'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'artistId': artistId,
    'name': name,
    'artworkUrl': artworkUrl,
    'minutes': minutes,
    'playCount': playCount,
    'sharePercent': sharePercent,
  };
}

class TopTrackInsight {
  const TopTrackInsight({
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

  TrackModel toTrackModel() {
    return TrackModel(
      id: trackId,
      title: title,
      artistId: artistId,
      artistName: artistName,
      albumTitle: albumTitle,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
    );
  }

  factory TopTrackInsight.fromMap(Map<String, dynamic> map) {
    return TopTrackInsight(
      trackId: (map['trackId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      artistId: (map['artistId'] as String?) ?? '',
      artistName: (map['artistName'] as String?) ?? '',
      albumTitle: map['albumTitle'] as String?,
      artworkUrl: map['artworkUrl'] as String?,
      audioUrl: (map['audioUrl'] as String?) ?? '',
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      playCount: (map['playCount'] as num?)?.toInt() ?? 0,
      minutes: (map['minutes'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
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

class PromptInsightTag {
  const PromptInsightTag({required this.label, required this.count});

  final String label;
  final int count;

  factory PromptInsightTag.fromMap(Map<String, dynamic> map) {
    return PromptInsightTag(
      label: (map['label'] as String?) ?? '',
      count: (map['count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'label': label,
    'count': count,
  };
}

/// Aggregated user-specific listening statistics and historical summaries
/// returned by `GET /api/v1/insights` (SRS Screen 22, FR-AN-01).
class ListeningInsightsModel {
  const ListeningInsightsModel({
    required this.userId,
    this.period = InsightsPeriod.week,
    this.generatedAt,
    this.totalSeconds = 0,
    this.totalMinutesListened = 0,
    this.totalPlays = 0,
    this.uniqueTracksCount = 0,
    this.uniqueArtistsCount = 0,
    this.sessionsCount = 0,
    this.activeDaysCount = 0,
    this.likedTracksCount = 0,
    this.averageBpm,
    this.discoveryDiversityPercent = 0,
    this.peakHour,
    this.hourlyActivity = const <HourlyActivityPoint>[],
    this.dailyActivity = const <DailyActivityPoint>[],
    this.topGenres = const <String>[],
    this.genreBreakdown = const <GenreInsightItem>[],
    this.topArtistIds = const <String>[],
    this.topArtists = const <TopArtistInsight>[],
    this.topTracks = const <TopTrackInsight>[],
    this.promptHighlights = const <PromptInsightTag>[],
  });

  final String userId;
  final InsightsPeriod period;
  final DateTime? generatedAt;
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
  final List<HourlyActivityPoint> hourlyActivity;
  final List<DailyActivityPoint> dailyActivity;
  final List<String> topGenres;
  final List<GenreInsightItem> genreBreakdown;
  final List<String> topArtistIds;
  final List<TopArtistInsight> topArtists;
  final List<TopTrackInsight> topTracks;
  final List<PromptInsightTag> promptHighlights;

  bool get hasListeningData => totalPlays > 0;

  String get formattedTotalDuration {
    if (totalMinutesListened <= 0) return '0m';
    final hours = totalMinutesListened ~/ 60;
    final mins = totalMinutesListened % 60;
    if (hours > 0) return '${hours}h ${mins}m';
    return '${mins}m';
  }

  String get peakWindowLabel {
    if (peakHour == null) return 'No activity yet';
    final start = peakHour!.toString().padLeft(2, '0');
    final end = ((peakHour! + 1) % 24).toString().padLeft(2, '0');
    return '$start:00 – $end:00';
  }

  factory ListeningInsightsModel.fromMap(Map<String, dynamic> map) {
    final rawHourly = map['hourlyActivity'];
    final hourly = rawHourly is List
        ? rawHourly
              .whereType<Map<String, dynamic>>()
              .map(HourlyActivityPoint.fromMap)
              .toList(growable: false)
        : const <HourlyActivityPoint>[];

    final rawDaily = map['dailyActivity'];
    final daily = rawDaily is List
        ? rawDaily
              .whereType<Map<String, dynamic>>()
              .map(DailyActivityPoint.fromMap)
              .toList(growable: false)
        : const <DailyActivityPoint>[];

    final rawGenres = map['genreBreakdown'];
    final genreBreakdown = rawGenres is List
        ? rawGenres
              .whereType<Map<String, dynamic>>()
              .map(GenreInsightItem.fromMap)
              .toList(growable: false)
        : const <GenreInsightItem>[];

    final rawArtists = map['topArtists'];
    final topArtists = rawArtists is List
        ? rawArtists
              .whereType<Map<String, dynamic>>()
              .map(TopArtistInsight.fromMap)
              .toList(growable: false)
        : const <TopArtistInsight>[];

    final rawTracks = map['topTracks'];
    final topTracks = rawTracks is List
        ? rawTracks
              .whereType<Map<String, dynamic>>()
              .map(TopTrackInsight.fromMap)
              .toList(growable: false)
        : const <TopTrackInsight>[];

    final rawPrompts = map['promptHighlights'];
    final promptHighlights = rawPrompts is List
        ? rawPrompts
              .whereType<Map<String, dynamic>>()
              .map(PromptInsightTag.fromMap)
              .toList(growable: false)
        : const <PromptInsightTag>[];

    return ListeningInsightsModel(
      userId: (map['userId'] as String?) ?? '',
      period: InsightsPeriod.fromRaw(map['period'] as String?),
      generatedAt: map['generatedAt'] is String
          ? DateTime.tryParse(map['generatedAt'] as String)
          : null,
      totalSeconds: (map['totalSeconds'] as num?)?.toInt() ?? 0,
      totalMinutesListened: (map['totalMinutesListened'] as num?)?.toInt() ?? 0,
      totalPlays: (map['totalPlays'] as num?)?.toInt() ?? 0,
      uniqueTracksCount: (map['uniqueTracksCount'] as num?)?.toInt() ?? 0,
      uniqueArtistsCount: (map['uniqueArtistsCount'] as num?)?.toInt() ?? 0,
      sessionsCount: (map['sessionsCount'] as num?)?.toInt() ?? 0,
      activeDaysCount: (map['activeDaysCount'] as num?)?.toInt() ?? 0,
      likedTracksCount: (map['likedTracksCount'] as num?)?.toInt() ?? 0,
      averageBpm: (map['averageBpm'] as num?)?.toInt(),
      discoveryDiversityPercent:
          (map['discoveryDiversityPercent'] as num?)?.toInt() ?? 0,
      peakHour: (map['peakHour'] as num?)?.toInt(),
      hourlyActivity: hourly,
      dailyActivity: daily,
      topGenres: List<String>.from(
        map['topGenres'] as Iterable? ?? const <String>[],
      ),
      genreBreakdown: genreBreakdown,
      topArtistIds: List<String>.from(
        map['topArtistIds'] as Iterable? ?? const <String>[],
      ),
      topArtists: topArtists,
      topTracks: topTracks,
      promptHighlights: promptHighlights,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'userId': userId,
      'period': period.apiValue,
      'generatedAt': generatedAt?.toUtc().toIso8601String(),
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
      'hourlyActivity': hourlyActivity.map((h) => h.toMap()).toList(),
      'dailyActivity': dailyActivity.map((d) => d.toMap()).toList(),
      'topGenres': topGenres,
      'genreBreakdown': genreBreakdown.map((g) => g.toMap()).toList(),
      'topArtistIds': topArtistIds,
      'topArtists': topArtists.map((a) => a.toMap()).toList(),
      'topTracks': topTracks.map((t) => t.toMap()).toList(),
      'promptHighlights': promptHighlights.map((p) => p.toMap()).toList(),
    };
  }
}
