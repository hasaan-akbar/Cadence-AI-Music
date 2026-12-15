import '../models/insights_models.dart';
import '../repositories/insights_repository.dart';

/// Aggregates strictly owner-scoped listening history, catalog metadata, and
/// user AI prompt history into real listening insights (SRS Screen 22,
/// FR-AN-01). Never infers health or biometric attributes.
class InsightsService {
  InsightsService(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  final InsightsRepository _repository;
  final DateTime Function() _clock;

  static const Duration _sessionGap = Duration(minutes: 30);
  static const List<String> _weekdayLabels = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  Future<ListeningInsightsSnapshot> getInsightsForUser({
    required String userId,
    required String period,
  }) async {
    final now = _clock().toUtc();
    final sinceUtc = _resolveWindowStart(now, period);

    final events = await _repository.fetchUserListeningEvents(
      userId: userId,
      sinceUtc: sinceUtc,
    );
    final trackIds = events
        .map((e) => e.trackId)
        .where((id) => id.isNotEmpty)
        .toSet();
    final tracksById = await _repository.fetchTracksByIds(trackIds);

    final artistIds = tracksById.values
        .map((t) => t.artistId)
        .where((id) => id.isNotEmpty)
        .toSet();
    final artistsById = await _repository.fetchArtistsByIds(artistIds);
    final likedCount = await _repository.countUserLikedTracks(userId);
    final promptRecords = await _repository.fetchUserAiPrompts(
      userId: userId,
      sinceUtc: sinceUtc,
    );

    final snapshot = _aggregate(
      userId: userId,
      period: period,
      now: now,
      events: events,
      tracksById: tracksById,
      artistsById: artistsById,
      likedCount: likedCount,
      promptRecords: promptRecords,
    );

    await _repository.saveInsightsSnapshot(snapshot);
    return snapshot;
  }

  Future<Map<String, Object?>> exportInsightsForUser({
    required String userId,
    required String period,
  }) async {
    final snapshot = await getInsightsForUser(userId: userId, period: period);
    return <String, Object?>{
      'exportVersion': '1.0',
      'exportedAt': _clock().toUtc().toIso8601String(),
      'userId': userId,
      'period': period,
      'insights': snapshot.toApiJson(),
    };
  }

  DateTime? _resolveWindowStart(DateTime now, String period) {
    switch (period) {
      case InsightsPeriodValues.week:
        return now.subtract(const Duration(days: 7));
      case InsightsPeriodValues.month:
        return now.subtract(const Duration(days: 30));
      case InsightsPeriodValues.all:
      default:
        return null;
    }
  }

  ListeningInsightsSnapshot _aggregate({
    required String userId,
    required String period,
    required DateTime now,
    required List<ListeningEventRecord> events,
    required Map<String, InsightsTrackMetadata> tracksById,
    required Map<String, InsightsArtistMetadata> artistsById,
    required int likedCount,
    required List<InsightsPromptRecord> promptRecords,
  }) {
    var totalSeconds = 0;
    final uniqueTrackIds = <String>{};
    final uniqueArtistIds = <String>{};
    final activeDayKeys = <String>{};

    // Hourly accumulators (0..23)
    final hourSeconds = List<int>.filled(24, 0);
    final hourPlays = List<int>.filled(24, 0);
    final hourBpmSums = List<int>.filled(24, 0);
    final hourBpmCounts = List<int>.filled(24, 0);
    final hourGenreCounts = List<Map<String, int>>.generate(
      24,
      (_) => <String, int>{},
    );

    // Daily accumulators (YYYY-MM-DD -> seconds/plays)
    final daySeconds = <String, int>{};
    final dayPlays = <String, int>{};

    // Genre, Artist, Track accumulators
    final genreSeconds = <String, int>{};
    final genrePlays = <String, int>{};
    final artistSeconds = <String, int>{};
    final artistPlays = <String, int>{};
    final artistNames = <String, String>{};
    final trackSeconds = <String, int>{};
    final trackPlays = <String, int>{};

    var globalBpmSum = 0;
    var globalBpmCount = 0;
    var sessionsCount = 0;
    DateTime? previousEventTime;

    for (final event in events) {
      final track = tracksById[event.trackId];
      final seconds = event.listenedSeconds > 0
          ? event.listenedSeconds
          : (track?.durationSeconds ?? 0);
      totalSeconds += seconds;

      if (event.trackId.isNotEmpty) {
        uniqueTrackIds.add(event.trackId);
        trackSeconds[event.trackId] =
            (trackSeconds[event.trackId] ?? 0) + seconds;
        trackPlays[event.trackId] = (trackPlays[event.trackId] ?? 0) + 1;
      }

      final playedUtc = event.playedAt.toUtc();
      if (previousEventTime == null ||
          playedUtc.difference(previousEventTime).abs() > _sessionGap) {
        sessionsCount++;
      }
      previousEventTime = playedUtc;

      final dayKey = _dayKey(playedUtc);
      activeDayKeys.add(dayKey);
      daySeconds[dayKey] = (daySeconds[dayKey] ?? 0) + seconds;
      dayPlays[dayKey] = (dayPlays[dayKey] ?? 0) + 1;

      final hour = playedUtc.hour.clamp(0, 23);
      hourSeconds[hour] += seconds;
      hourPlays[hour] += 1;

      if (track != null) {
        if (track.bpm != null && track.bpm! > 0) {
          globalBpmSum += track.bpm!;
          globalBpmCount++;
          hourBpmSums[hour] += track.bpm!;
          hourBpmCounts[hour] += 1;
        }

        if (track.artistId.isNotEmpty) {
          uniqueArtistIds.add(track.artistId);
          artistSeconds[track.artistId] =
              (artistSeconds[track.artistId] ?? 0) + seconds;
          artistPlays[track.artistId] = (artistPlays[track.artistId] ?? 0) + 1;
          artistNames[track.artistId] = track.artistName;
        }

        final genres = track.genres.isNotEmpty
            ? track.genres
            : const <String>['Uncategorized'];
        for (final genre in genres) {
          genreSeconds[genre] = (genreSeconds[genre] ?? 0) + seconds;
          genrePlays[genre] = (genrePlays[genre] ?? 0) + 1;
          hourGenreCounts[hour][genre] =
              (hourGenreCounts[hour][genre] ?? 0) + 1;
        }
      }
    }

    final totalMinutes = totalSeconds <= 0 ? 0 : (totalSeconds / 60).round();
    final totalPlays = events.length;
    final averageBpm = globalBpmCount > 0
        ? (globalBpmSum / globalBpmCount).round()
        : null;
    final diversityPercent = totalPlays > 0
        ? ((uniqueTrackIds.length / totalPlays) * 100).round().clamp(0, 100)
        : 0;

    // Peak hour & 24-hour buckets
    int? peakHour;
    var bestHourScore = 0;
    final hourlyBuckets = <HourlyListeningBucket>[];
    for (var h = 0; h < 24; h++) {
      final secs = hourSeconds[h];
      final plays = hourPlays[h];
      if (secs > bestHourScore ||
          (secs == bestHourScore && plays > 0 && bestHourScore == 0)) {
        bestHourScore = secs > 0 ? secs : plays;
        peakHour = h;
      }
      final avgHourBpm = hourBpmCounts[h] > 0
          ? (hourBpmSums[h] / hourBpmCounts[h]).round()
          : null;
      String? topHourGenre;
      var bestGenreCount = 0;
      hourGenreCounts[h].forEach((genre, count) {
        if (count > bestGenreCount) {
          bestGenreCount = count;
          topHourGenre = genre;
        }
      });
      hourlyBuckets.add(
        HourlyListeningBucket(
          hour: h,
          minutes: secs <= 0 ? 0 : (secs / 60).round(),
          playCount: plays,
          averageBpm: avgHourBpm,
          topGenre: topHourGenre,
        ),
      );
    }

    // Daily buckets (7 days for week, 14 days for month/all recent activity)
    final bucketDays = period == InsightsPeriodValues.week ? 7 : 14;
    final dailyBuckets = <DailyListeningBucket>[];
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    for (var i = bucketDays - 1; i >= 0; i--) {
      final date = todayUtc.subtract(Duration(days: i));
      final key = _dayKey(date);
      final secs = daySeconds[key] ?? 0;
      dailyBuckets.add(
        DailyListeningBucket(
          date: key,
          label: period == InsightsPeriodValues.week
              ? _weekdayLabels[date.weekday - 1]
              : '${date.month}/${date.day}',
          minutes: secs <= 0 ? 0 : (secs / 60).round(),
          playCount: dayPlays[key] ?? 0,
        ),
      );
    }

    // Genre breakdown sorted by seconds descending
    final totalGenreWeight = genreSeconds.values.fold<int>(0, (a, b) => a + b);
    final sortedGenres = genreSeconds.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final genreBreakdown = sortedGenres
        .take(6)
        .map((entry) {
          final pct = totalGenreWeight > 0
              ? ((entry.value / totalGenreWeight) * 100).round().clamp(1, 100)
              : 0;
          return GenreBreakdownEntry(
            genre: entry.key,
            minutes: entry.value <= 0 ? 0 : (entry.value / 60).round(),
            playCount: genrePlays[entry.key] ?? 0,
            percentage: pct,
          );
        })
        .toList(growable: false);

    // Top artists sorted by seconds descending
    final sortedArtists = artistSeconds.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topArtists = sortedArtists
        .take(5)
        .map((entry) {
          final artistMeta = artistsById[entry.key];
          final share = totalSeconds > 0
              ? ((entry.value / totalSeconds) * 100).round().clamp(1, 100)
              : 0;
          return TopArtistSummary(
            artistId: entry.key,
            name: artistMeta?.name.isNotEmpty == true
                ? artistMeta!.name
                : (artistNames[entry.key] ?? 'Unknown Artist'),
            artworkUrl: artistMeta?.imageUrl,
            minutes: entry.value <= 0 ? 0 : (entry.value / 60).round(),
            playCount: artistPlays[entry.key] ?? 0,
            sharePercent: share,
          );
        })
        .toList(growable: false);

    // Top tracks sorted by play count then seconds descending
    final sortedTracks = trackPlays.entries.toList()
      ..sort((a, b) {
        final byPlays = b.value.compareTo(a.value);
        if (byPlays != 0) return byPlays;
        return (trackSeconds[b.key] ?? 0).compareTo(trackSeconds[a.key] ?? 0);
      });
    final topTracks = <TopTrackSummary>[];
    for (final entry in sortedTracks.take(5)) {
      final meta = tracksById[entry.key];
      if (meta == null) continue;
      final secs = trackSeconds[entry.key] ?? 0;
      topTracks.add(
        TopTrackSummary(
          trackId: meta.trackId,
          title: meta.title,
          artistId: meta.artistId,
          artistName: meta.artistName,
          albumTitle: meta.albumTitle,
          artworkUrl: meta.artworkUrl,
          audioUrl: meta.audioUrl,
          durationSeconds: meta.durationSeconds,
          playCount: entry.value,
          minutes: secs <= 0 ? 0 : (secs / 60).round(),
        ),
      );
    }

    // Prompt highlights strictly from this user's ai_tasks
    final promptCounts = <String, int>{};
    for (final record in promptRecords) {
      final normalized = _truncatePromptTag(record.prompt);
      if (normalized.isEmpty) continue;
      promptCounts[normalized] = (promptCounts[normalized] ?? 0) + 1;
    }
    final sortedPrompts = promptCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final promptHighlights = sortedPrompts
        .take(6)
        .map((e) => PromptHighlightEntry(label: e.key, count: e.value))
        .toList(growable: false);

    return ListeningInsightsSnapshot(
      userId: userId,
      period: period,
      generatedAt: now,
      totalSeconds: totalSeconds,
      totalMinutesListened: totalMinutes,
      totalPlays: totalPlays,
      uniqueTracksCount: uniqueTrackIds.length,
      uniqueArtistsCount: uniqueArtistIds.length,
      sessionsCount: sessionsCount,
      activeDaysCount: activeDayKeys.length,
      likedTracksCount: likedCount,
      averageBpm: averageBpm,
      discoveryDiversityPercent: diversityPercent,
      peakHour: peakHour,
      hourlyActivity: hourlyBuckets,
      dailyActivity: dailyBuckets,
      topGenres: genreBreakdown.map((g) => g.genre).toList(growable: false),
      genreBreakdown: genreBreakdown,
      topArtistIds: topArtists.map((a) => a.artistId).toList(growable: false),
      topArtists: topArtists,
      topTracks: topTracks,
      promptHighlights: promptHighlights,
    );
  }

  static String _dayKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _truncatePromptTag(String raw) {
    final collapsed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (collapsed.isEmpty) return '';
    if (collapsed.length <= 36) return collapsed;
    return '${collapsed.substring(0, 33)}...';
  }
}
